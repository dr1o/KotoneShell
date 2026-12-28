#include "AudioDisplay.h"

#include <QDebug>
#include <QProcess>
#include <QSet>
#include <cmath>
#include <thread>
#include <windows.h>
#include <mmdeviceapi.h>
#include <endpointvolume.h>
#include <audiopolicy.h>
#include <functiondiscoverykeys_devpkey.h>
#include <powrprof.h>
#include <wbemidl.h>
#include <comdef.h>
#include <psapi.h>

// Undocumented IPolicyConfig for switching Windows default audio endpoints cleanly
struct __declspec(uuid("f8679f50-850a-41cf-9c72-430f290290c8")) IPolicyConfig : public IUnknown {
    virtual HRESULT STDMETHODCALLTYPE GetMixFormat(PCWSTR, WAVEFORMATEX **) = 0;
    virtual HRESULT STDMETHODCALLTYPE GetDeviceFormat(PCWSTR, INT, WAVEFORMATEX **) = 0;
    virtual HRESULT STDMETHODCALLTYPE ResetDeviceFormat(PCWSTR) = 0;
    virtual HRESULT STDMETHODCALLTYPE SetDeviceFormat(PCWSTR, WAVEFORMATEX *, WAVEFORMATEX *) = 0;
    virtual HRESULT STDMETHODCALLTYPE GetProcessingPeriod(PCWSTR, INT, PINT64, PINT64) = 0;
    virtual HRESULT STDMETHODCALLTYPE SetProcessingPeriod(PCWSTR, PINT64) = 0;
    virtual HRESULT STDMETHODCALLTYPE GetShareMode(PCWSTR, void *) = 0;
    virtual HRESULT STDMETHODCALLTYPE SetShareMode(PCWSTR, void *) = 0;
    virtual HRESULT STDMETHODCALLTYPE GetPropertyValue(PCWSTR, const PROPERTYKEY &, PROPVARIANT *) = 0;
    virtual HRESULT STDMETHODCALLTYPE SetPropertyValue(PCWSTR, const PROPERTYKEY &, PROPVARIANT *) = 0;
    virtual HRESULT STDMETHODCALLTYPE SetDefaultEndpoint(PCWSTR wszDeviceId, ERole eRole) = 0;
    virtual HRESULT STDMETHODCALLTYPE SetEndpointVisibility(PCWSTR, INT) = 0;
};
static const CLSID CLSID_CPolicyConfigClient = {0x870af99c, 0x171d, 0x4f9e, {0xaf, 0x0d, 0xe6, 0x3d, 0xf4, 0x0c, 0x2b, 0xc9}};
static const IID IID_IPolicyConfig = {0xf8679f50, 0x850a, 0x41cf, {0x9c, 0x72, 0x43, 0x0f, 0x29, 0x02, 0x90, 0xc8}};

AudioDisplayBackend::AudioDisplayBackend(QObject *parent)
    : QObject(parent), m_myPid(GetCurrentProcessId()) {}

void AudioDisplayBackend::requestSnapshot() {
    if (m_hasSnap) emit snapshotReady(m_lastSnap);
    std::thread(&AudioDisplayBackend::snapshotWorker, this).detach();
}

static QString deviceFriendlyName(IMMDevice *dev) {
    IPropertyStore *store = nullptr;
    QString out;
    if (SUCCEEDED(dev->OpenPropertyStore(STGM_READ, &store)) && store) {
        PROPVARIANT pv;
        PropVariantInit(&pv);
        if (SUCCEEDED(store->GetValue(PKEY_Device_FriendlyName, &pv)) && pv.vt == VT_LPWSTR && pv.pwszVal) {
            out = QString::fromWCharArray(pv.pwszVal).trimmed();
        }
        PropVariantClear(&pv);
        store->Release();
    }
    return out;
}

static QString deviceIdStr(IMMDevice *dev) {
    LPWSTR wid = nullptr;
    QString out;
    if (SUCCEEDED(dev->GetId(&wid)) && wid) {
        out = QString::fromWCharArray(wid);
        CoTaskMemFree(wid);
    }
    return out;
}

void AudioDisplayBackend::snapshotWorker() {
    CoInitializeEx(nullptr, COINIT_MULTITHREADED);

    QVariantMap snap{
        {QStringLiteral("volume"), 50},
        {QStringLiteral("muted"), false},
        {QStringLiteral("brightness"), 100},
        {QStringLiteral("hasBrightness"), false},
        {QStringLiteral("outputs"), QVariantList{}},
        {QStringLiteral("inputs"), QVariantList{}},
        {QStringLiteral("appSessions"), QVariantList{}},
    };

    IMMDeviceEnumerator *enm = nullptr;
    if (SUCCEEDED(CoCreateInstance(__uuidof(MMDeviceEnumerator), nullptr, CLSCTX_ALL,
                                   __uuidof(IMMDeviceEnumerator), reinterpret_cast<void **>(&enm))) && enm) {
        QString defOutId, defInId;

        IMMDevice *defOut = nullptr;
        if (SUCCEEDED(enm->GetDefaultAudioEndpoint(eRender, eMultimedia, &defOut)) && defOut) {
            defOutId = deviceIdStr(defOut);
            IAudioEndpointVolume *epv = nullptr;
            if (SUCCEEDED(defOut->Activate(__uuidof(IAudioEndpointVolume), CLSCTX_ALL, nullptr, reinterpret_cast<void **>(&epv))) && epv) {
                float scalar = 0.5f;
                BOOL muted = FALSE;
                if (SUCCEEDED(epv->GetMasterVolumeLevelScalar(&scalar))) snap.insert(QStringLiteral("volume"), static_cast<int>(std::lround(scalar * 100.0f)));
                if (SUCCEEDED(epv->GetMute(&muted))) snap.insert(QStringLiteral("muted"), muted != FALSE);
                epv->Release();
            }

            // Per-App Audio Sessions
            IAudioSessionManager2 *sm2 = nullptr;
            if (SUCCEEDED(defOut->Activate(__uuidof(IAudioSessionManager2), CLSCTX_ALL, nullptr, reinterpret_cast<void **>(&sm2))) && sm2) {
                IAudioSessionEnumerator *se = nullptr;
                if (SUCCEEDED(sm2->GetSessionEnumerator(&se)) && se) {
                    int cnt = 0;
                    se->GetCount(&cnt);
                    QVariantList apps;
                    QSet<QString> seen;
                    for (int i = 0; i < cnt && apps.size() < 10; ++i) {
                        IAudioSessionControl *sc = nullptr;
                        if (FAILED(se->GetSession(i, &sc)) || !sc) continue;
                        IAudioSessionControl2 *sc2 = nullptr;
                        if (SUCCEEDED(sc->QueryInterface(__uuidof(IAudioSessionControl2), reinterpret_cast<void **>(&sc2))) && sc2) {
                            DWORD pid = 0;
                            sc2->GetProcessId(&pid);
                            if (pid > 4 && pid != m_myPid) {
                                QString procName;
                                if (HANDLE hp = OpenProcess(PROCESS_QUERY_LIMITED_INFORMATION, FALSE, pid)) {
                                    wchar_t buf[MAX_PATH]{};
                                    DWORD sz = MAX_PATH;
                                    if (QueryFullProcessImageNameW(hp, 0, buf, &sz)) {
                                        procName = QString::fromWCharArray(buf, static_cast<int>(sz)).section('\\', -1);
                                    }
                                    CloseHandle(hp);
                                }
                                const QString low = procName.toLower();
                                if (!procName.isEmpty() && low != QLatin1String("audiodg.exe") &&
                                    low != QLatin1String("wallpaper64.exe") && low != QLatin1String("wallpaper32.exe")) {
                                    QString clean = low.endsWith(QLatin1String(".exe")) ? procName.left(procName.size() - 4) : procName;
                                    if (!seen.contains(clean.toLower())) {
                                        seen.insert(clean.toLower());
                                        ISimpleAudioVolume *sav = nullptr;
                                        if (SUCCEEDED(sc->QueryInterface(__uuidof(ISimpleAudioVolume), reinterpret_cast<void **>(&sav))) && sav) {
                                            float v = 1.0f;
                                            BOOL m = FALSE;
                                            sav->GetMasterVolume(&v);
                                            sav->GetMute(&m);
                                            apps.push_back(QVariantMap{
                                                {QStringLiteral("pid"), static_cast<qint64>(pid)},
                                                {QStringLiteral("name"), clean.left(22)},
                                                {QStringLiteral("volume"), static_cast<int>(std::lround(v * 100.0f))},
                                                {QStringLiteral("muted"), m != FALSE},
                                            });
                                            sav->Release();
                                        }
                                    }
                                }
                            }
                            sc2->Release();
                        }
                        sc->Release();
                    }
                    snap.insert(QStringLiteral("appSessions"), apps);
                    se->Release();
                }
                sm2->Release();
            }
            defOut->Release();
        }

        IMMDevice *defIn = nullptr;
        if (SUCCEEDED(enm->GetDefaultAudioEndpoint(eCapture, eMultimedia, &defIn)) && defIn) {
            defInId = deviceIdStr(defIn);
            defIn->Release();
        }

        auto collectEndpoints = [&](EDataFlow flow, const QString &defId) -> QVariantList {
            QVariantList list;
            IMMDeviceCollection *col = nullptr;
            if (SUCCEEDED(enm->EnumAudioEndpoints(flow, DEVICE_STATE_ACTIVE, &col)) && col) {
                UINT n = 0;
                col->GetCount(&n);
                for (UINT i = 0; i < n; ++i) {
                    IMMDevice *d = nullptr;
                    if (SUCCEEDED(col->Item(i, &d)) && d) {
                        const QString id = deviceIdStr(d);
                        const QString nm = deviceFriendlyName(d);
                        if (!id.isEmpty() && !nm.isEmpty()) {
                            list.push_back(QVariantMap{
                                {QStringLiteral("id"), id},
                                {QStringLiteral("name"), nm},
                                {QStringLiteral("active"), id == defId},
                            });
                        }
                        d->Release();
                    }
                }
                col->Release();
            }
            return list;
        };

        snap.insert(QStringLiteral("outputs"), collectEndpoints(eRender, defOutId));
        snap.insert(QStringLiteral("inputs"), collectEndpoints(eCapture, defInId));
        enm->Release();
    }

    // Laptop WMI Brightness (quick native WMI query)
    IWbemLocator *loc = nullptr;
    if (SUCCEEDED(CoCreateInstance(CLSID_WbemLocator, nullptr, CLSCTX_INPROC_SERVER, IID_IWbemLocator, reinterpret_cast<void **>(&loc))) && loc) {
        IWbemServices *svc = nullptr;
        if (SUCCEEDED(loc->ConnectServer(_bstr_t(L"ROOT\\WMI"), nullptr, nullptr, nullptr, 0, nullptr, nullptr, &svc)) && svc) {
            CoSetProxyBlanket(svc, RPC_C_AUTHN_WINNT, RPC_C_AUTHZ_NONE, nullptr, RPC_C_AUTHN_LEVEL_CALL, RPC_C_IMP_LEVEL_IMPERSONATE, nullptr, EOAC_NONE);
            IEnumWbemClassObject *en = nullptr;
            if (SUCCEEDED(svc->ExecQuery(_bstr_t(L"WQL"), _bstr_t(L"SELECT CurrentBrightness FROM WmiMonitorBrightness"),
                                         WBEM_FLAG_FORWARD_ONLY | WBEM_FLAG_RETURN_IMMEDIATELY, nullptr, &en)) && en) {
                IWbemClassObject *obj = nullptr;
                ULONG ret = 0;
                if (SUCCEEDED(en->Next(1500, 1, &obj, &ret)) && ret > 0 && obj) {
                    VARIANT v;
                    VariantInit(&v);
                    if (SUCCEEDED(obj->Get(L"CurrentBrightness", 0, &v, nullptr, nullptr))) {
                        snap.insert(QStringLiteral("brightness"), static_cast<int>(v.bVal));
                        snap.insert(QStringLiteral("hasBrightness"), true);
                    }
                    VariantClear(&v);
                    obj->Release();
                }
                en->Release();
            }
            svc->Release();
        }
        loc->Release();
    }

    CoUninitialize();

    QMetaObject::invokeMethod(this, [this, snap]() {
        m_lastSnap = snap;
        m_hasSnap = true;
        emit snapshotReady(snap);
    }, Qt::QueuedConnection);
}

void AudioDisplayBackend::setVolume(int pct) {
    const float scalar = qBound(0, pct, 100) / 100.0f;
    std::thread([scalar]() {
        CoInitializeEx(nullptr, COINIT_MULTITHREADED);
        IMMDeviceEnumerator *enm = nullptr;
        if (SUCCEEDED(CoCreateInstance(__uuidof(MMDeviceEnumerator), nullptr, CLSCTX_ALL,
                                       __uuidof(IMMDeviceEnumerator), reinterpret_cast<void **>(&enm))) && enm) {
            IMMDevice *dev = nullptr;
            if (SUCCEEDED(enm->GetDefaultAudioEndpoint(eRender, eMultimedia, &dev)) && dev) {
                IAudioEndpointVolume *epv = nullptr;
                if (SUCCEEDED(dev->Activate(__uuidof(IAudioEndpointVolume), CLSCTX_ALL, nullptr, reinterpret_cast<void **>(&epv))) && epv) {
                    epv->SetMasterVolumeLevelScalar(scalar, nullptr);
                    BOOL m = FALSE;
                    if (scalar > 0.0f && SUCCEEDED(epv->GetMute(&m)) && m) epv->SetMute(FALSE, nullptr);
                    epv->Release();
                }
                dev->Release();
            }
            enm->Release();
        }
        CoUninitialize();
    }).detach();
}

void AudioDisplayBackend::toggleMute() {
    std::thread([]() {
        CoInitializeEx(nullptr, COINIT_MULTITHREADED);
        IMMDeviceEnumerator *enm = nullptr;
        if (SUCCEEDED(CoCreateInstance(__uuidof(MMDeviceEnumerator), nullptr, CLSCTX_ALL,
                                       __uuidof(IMMDeviceEnumerator), reinterpret_cast<void **>(&enm))) && enm) {
            IMMDevice *dev = nullptr;
            if (SUCCEEDED(enm->GetDefaultAudioEndpoint(eRender, eMultimedia, &dev)) && dev) {
                IAudioEndpointVolume *epv = nullptr;
                if (SUCCEEDED(dev->Activate(__uuidof(IAudioEndpointVolume), CLSCTX_ALL, nullptr, reinterpret_cast<void **>(&epv))) && epv) {
                    BOOL m = FALSE;
                    epv->GetMute(&m);
                    epv->SetMute(m ? FALSE : TRUE, nullptr);
                    epv->Release();
                }
                dev->Release();
            }
            enm->Release();
        }
        CoUninitialize();
    }).detach();
}

void AudioDisplayBackend::setAppVolume(qint64 pid, int pct) {
    const float scalar = qBound(0, pct, 100) / 100.0f;
    std::thread([pid, scalar]() {
        CoInitializeEx(nullptr, COINIT_MULTITHREADED);
        IMMDeviceEnumerator *enm = nullptr;
        if (SUCCEEDED(CoCreateInstance(__uuidof(MMDeviceEnumerator), nullptr, CLSCTX_ALL,
                                       __uuidof(IMMDeviceEnumerator), reinterpret_cast<void **>(&enm))) && enm) {
            IMMDevice *dev = nullptr;
            if (SUCCEEDED(enm->GetDefaultAudioEndpoint(eRender, eMultimedia, &dev)) && dev) {
                IAudioSessionManager2 *sm2 = nullptr;
                if (SUCCEEDED(dev->Activate(__uuidof(IAudioSessionManager2), CLSCTX_ALL, nullptr, reinterpret_cast<void **>(&sm2))) && sm2) {
                    IAudioSessionEnumerator *se = nullptr;
                    if (SUCCEEDED(sm2->GetSessionEnumerator(&se)) && se) {
                        int cnt = 0; se->GetCount(&cnt);
                        for (int i = 0; i < cnt; ++i) {
                            IAudioSessionControl *sc = nullptr;
                            if (FAILED(se->GetSession(i, &sc)) || !sc) continue;
                            IAudioSessionControl2 *sc2 = nullptr;
                            if (SUCCEEDED(sc->QueryInterface(__uuidof(IAudioSessionControl2), reinterpret_cast<void **>(&sc2))) && sc2) {
                                DWORD p = 0; sc2->GetProcessId(&p);
                                if (static_cast<qint64>(p) == pid) {
                                    ISimpleAudioVolume *sav = nullptr;
                                    if (SUCCEEDED(sc->QueryInterface(__uuidof(ISimpleAudioVolume), reinterpret_cast<void **>(&sav))) && sav) {
                                        sav->SetMasterVolume(scalar, nullptr);
                                        BOOL m = FALSE;
                                        if (scalar > 0.0f && SUCCEEDED(sav->GetMute(&m)) && m) sav->SetMute(FALSE, nullptr);
                                        sav->Release();
                                    }
                                }
                                sc2->Release();
                            }
                            sc->Release();
                        }
                        se->Release();
                    }
                    sm2->Release();
                }
                dev->Release();
            }
            enm->Release();
        }
        CoUninitialize();
    }).detach();
}

void AudioDisplayBackend::toggleAppMute(qint64 pid) {
    std::thread([this, pid]() {
        CoInitializeEx(nullptr, COINIT_MULTITHREADED);
        IMMDeviceEnumerator *enm = nullptr;
        if (SUCCEEDED(CoCreateInstance(__uuidof(MMDeviceEnumerator), nullptr, CLSCTX_ALL,
                                       __uuidof(IMMDeviceEnumerator), reinterpret_cast<void **>(&enm))) && enm) {
            IMMDevice *dev = nullptr;
            if (SUCCEEDED(enm->GetDefaultAudioEndpoint(eRender, eMultimedia, &dev)) && dev) {
                IAudioSessionManager2 *sm2 = nullptr;
                if (SUCCEEDED(dev->Activate(__uuidof(IAudioSessionManager2), CLSCTX_ALL, nullptr, reinterpret_cast<void **>(&sm2))) && sm2) {
                    IAudioSessionEnumerator *se = nullptr;
                    if (SUCCEEDED(sm2->GetSessionEnumerator(&se)) && se) {
                        int cnt = 0; se->GetCount(&cnt);
                        for (int i = 0; i < cnt; ++i) {
                            IAudioSessionControl *sc = nullptr;
                            if (FAILED(se->GetSession(i, &sc)) || !sc) continue;
                            IAudioSessionControl2 *sc2 = nullptr;
                            if (SUCCEEDED(sc->QueryInterface(__uuidof(IAudioSessionControl2), reinterpret_cast<void **>(&sc2))) && sc2) {
                                DWORD p = 0; sc2->GetProcessId(&p);
                                if (static_cast<qint64>(p) == pid) {
                                    ISimpleAudioVolume *sav = nullptr;
                                    if (SUCCEEDED(sc->QueryInterface(__uuidof(ISimpleAudioVolume), reinterpret_cast<void **>(&sav))) && sav) {
                                        BOOL m = FALSE; sav->GetMute(&m);
                                        sav->SetMute(m ? FALSE : TRUE, nullptr);
                                        sav->Release();
                                    }
                                }
                                sc2->Release();
                            }
                            sc->Release();
                        }
                        se->Release();
                    }
                    sm2->Release();
                }
                dev->Release();
            }
            enm->Release();
        }
        CoUninitialize();
        QMetaObject::invokeMethod(this, &AudioDisplayBackend::requestSnapshot, Qt::QueuedConnection);
    }).detach();
}

void AudioDisplayBackend::setBrightness(int pct) {
    {
        std::lock_guard<std::mutex> lk(m_brightMtx);
        m_pendingBright = qBound(0, pct, 100);
        if (m_brightBusy) return;
        m_brightBusy = true;
    }
    std::thread(&AudioDisplayBackend::brightnessWorker, this).detach();
}

void AudioDisplayBackend::brightnessWorker() {
    CoInitializeEx(nullptr, COINIT_MULTITHREADED);
    IWbemLocator *loc = nullptr;
    if (SUCCEEDED(CoCreateInstance(CLSID_WbemLocator, nullptr, CLSCTX_INPROC_SERVER, IID_IWbemLocator, reinterpret_cast<void **>(&loc))) && loc) {
        IWbemServices *svc = nullptr;
        if (SUCCEEDED(loc->ConnectServer(_bstr_t(L"ROOT\\WMI"), nullptr, nullptr, nullptr, 0, nullptr, nullptr, &svc)) && svc) {
            CoSetProxyBlanket(svc, RPC_C_AUTHN_WINNT, RPC_C_AUTHZ_NONE, nullptr, RPC_C_AUTHN_LEVEL_CALL, RPC_C_IMP_LEVEL_IMPERSONATE, nullptr, EOAC_NONE);
            IEnumWbemClassObject *en = nullptr;
            if (SUCCEEDED(svc->CreateInstanceEnum(_bstr_t(L"WmiMonitorBrightnessMethods"), WBEM_FLAG_FORWARD_ONLY, nullptr, &en)) && en) {
                IWbemClassObject *inst = nullptr;
                ULONG ret = 0;
                if (SUCCEEDED(en->Next(1500, 1, &inst, &ret)) && ret > 0 && inst) {
                    VARIANT pathVar; VariantInit(&pathVar);
                    inst->Get(L"__RELPATH", 0, &pathVar, nullptr, nullptr);
                    IWbemClassObject *cls = nullptr;
                    if (SUCCEEDED(svc->GetObject(_bstr_t(L"WmiMonitorBrightnessMethods"), 0, nullptr, &cls, nullptr)) && cls) {
                        IWbemClassObject *inDef = nullptr;
                        if (SUCCEEDED(cls->GetMethod(L"WmiSetBrightness", 0, &inDef, nullptr)) && inDef) {
                            while (true) {
                                int val = -1;
                                {
                                    std::lock_guard<std::mutex> lk(m_brightMtx);
                                    val = m_pendingBright;
                                    m_pendingBright = -1;
                                    if (val < 0) break;
                                }
                                IWbemClassObject *inInst = nullptr;
                                if (SUCCEEDED(inDef->SpawnInstance(0, &inInst)) && inInst) {
                                    VARIANT vtTimeout; VariantInit(&vtTimeout); vtTimeout.vt = VT_I4; vtTimeout.lVal = 0;
                                    VARIANT vtBright; VariantInit(&vtBright); vtBright.vt = VT_UI1; vtBright.bVal = static_cast<BYTE>(val);
                                    inInst->Put(L"Timeout", 0, &vtTimeout, 0);
                                    inInst->Put(L"Brightness", 0, &vtBright, 0);
                                    svc->ExecMethod(pathVar.bstrVal, _bstr_t(L"WmiSetBrightness"), 0, nullptr, inInst, nullptr, nullptr);
                                    inInst->Release();
                                }
                            }
                            inDef->Release();
                        }
                        cls->Release();
                    }
                    VariantClear(&pathVar);
                    inst->Release();
                }
                en->Release();
            }
            svc->Release();
        }
        loc->Release();
    }
    CoUninitialize();
    std::lock_guard<std::mutex> lk(m_brightMtx);
    m_brightBusy = false;
}

void AudioDisplayBackend::setDefaultAudioDevice(const QString &deviceId) {
    if (deviceId.isEmpty()) return;
    std::thread([this, deviceId]() {
        CoInitializeEx(nullptr, COINIT_MULTITHREADED);
        IPolicyConfig *pc = nullptr;
        if (SUCCEEDED(CoCreateInstance(CLSID_CPolicyConfigClient, nullptr, CLSCTX_ALL, IID_IPolicyConfig, reinterpret_cast<void **>(&pc))) && pc) {
            const std::wstring w = deviceId.toStdWString();
            pc->SetDefaultEndpoint(w.c_str(), eConsole);
            pc->SetDefaultEndpoint(w.c_str(), eMultimedia);
            pc->SetDefaultEndpoint(w.c_str(), eCommunications);
            pc->Release();
        }
        CoUninitialize();
        QMetaObject::invokeMethod(this, &AudioDisplayBackend::requestSnapshot, Qt::QueuedConnection);
    }).detach();
}

void AudioDisplayBackend::powerAction(const QString &action) {
    const QString a = action.trimmed().toLower();
    if (a == QLatin1String("lock")) LockWorkStation();
    else if (a == QLatin1String("sleep")) SetSuspendState(FALSE, FALSE, FALSE);
    else if (a == QLatin1String("restart")) QProcess::startDetached(QStringLiteral("shutdown"), {QStringLiteral("/r"), QStringLiteral("/t"), QStringLiteral("0")});
    else if (a == QLatin1String("shutdown")) QProcess::startDetached(QStringLiteral("shutdown"), {QStringLiteral("/s"), QStringLiteral("/t"), QStringLiteral("0")});
    else if (a == QLatin1String("signout")) QProcess::startDetached(QStringLiteral("shutdown"), {QStringLiteral("/l")});
}
