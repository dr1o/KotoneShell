#include "OsdMonitor.h"

#include <QDebug>
#include <cmath>
#include <windows.h>
#include <mmdeviceapi.h>
#include <endpointvolume.h>

class VolumeCallback final : public IAudioEndpointVolumeCallback {
public:
    explicit VolumeCallback(OsdMonitor *owner, std::function<void(int, bool)> cb)
        : m_owner(owner), m_cb(std::move(cb)) {}

    ULONG STDMETHODCALLTYPE AddRef() override { return ++m_ref; }
    ULONG STDMETHODCALLTYPE Release() override {
        const ULONG r = --m_ref;
        if (r == 0) delete this;
        return r;
    }
    HRESULT STDMETHODCALLTYPE QueryInterface(REFIID riid, void **ppv) override {
        if (!ppv) return E_POINTER;
        if (riid == __uuidof(IUnknown) || riid == __uuidof(IAudioEndpointVolumeCallback)) {
            *ppv = static_cast<IAudioEndpointVolumeCallback *>(this);
            AddRef();
            return S_OK;
        }
        *ppv = nullptr;
        return E_NOINTERFACE;
    }
    HRESULT STDMETHODCALLTYPE OnNotify(PAUDIO_VOLUME_NOTIFICATION_DATA pNotify) override {
        if (pNotify && m_cb) {
            const int v = qBound(0, static_cast<int>(std::lround(pNotify->fMasterVolume * 100.0f)), 100);
            m_cb(v, pNotify->bMuted != FALSE);
        }
        return S_OK;
    }

private:
    std::atomic<ULONG> m_ref{1};
    OsdMonitor *m_owner = nullptr;
    std::function<void(int, bool)> m_cb;
};

OsdMonitor::OsdMonitor(QObject *parent) : QObject(parent) {}

OsdMonitor::~OsdMonitor() {
    stop();
}

void OsdMonitor::start() {
    if (m_running.exchange(true)) return;
    m_audioThread = std::thread(&OsdMonitor::audioThread, this);
}

void OsdMonitor::stop() {
    m_running.store(false);
    if (m_audioThread.joinable()) m_audioThread.join();
}

void OsdMonitor::triggerPreview(const QString &kind, int value, bool muted) {
    emit osdTriggered(kind, value, muted);
}

void OsdMonitor::adjustVolume(int deltaPercent, bool toggleMute) {
    HRESULT hrInit = CoInitializeEx(nullptr, COINIT_APARTMENTTHREADED);
    const bool didInit = SUCCEEDED(hrInit);

    IMMDeviceEnumerator *enm = nullptr;
    IMMDevice *dev = nullptr;
    IAudioEndpointVolume *epv = nullptr;
    int newVol = m_volume;
    bool newMuted = m_muted;

    if (SUCCEEDED(CoCreateInstance(__uuidof(MMDeviceEnumerator), nullptr, CLSCTX_ALL,
                                   __uuidof(IMMDeviceEnumerator), reinterpret_cast<void **>(&enm))) && enm) {
        if (SUCCEEDED(enm->GetDefaultAudioEndpoint(eRender, eMultimedia, &dev)) && dev) {
            if (SUCCEEDED(dev->Activate(__uuidof(IAudioEndpointVolume), CLSCTX_ALL, nullptr,
                                        reinterpret_cast<void **>(&epv))) && epv) {
                float curScalar = 0.5f;
                BOOL curMute = FALSE;
                epv->GetMasterVolumeLevelScalar(&curScalar);
                epv->GetMute(&curMute);

                if (toggleMute) {
                    newMuted = (curMute == FALSE);
                    epv->SetMute(newMuted ? TRUE : FALSE, nullptr);
                    newVol = qBound(0, static_cast<int>(std::lround(curScalar * 100.0f)), 100);
                } else {
                    const int curPct = qBound(0, static_cast<int>(std::lround(curScalar * 100.0f)), 100);
                    newVol = qBound(0, curPct + deltaPercent, 100);
                    if (curMute != FALSE && deltaPercent > 0) {
                        epv->SetMute(FALSE, nullptr);
                        newMuted = false;
                    } else {
                        newMuted = (curMute != FALSE);
                    }
                    epv->SetMasterVolumeLevelScalar(static_cast<float>(newVol) / 100.0f, nullptr);
                }
                epv->Release();
            }
            dev->Release();
        }
        enm->Release();
    }

    if (didInit) CoUninitialize();

    const bool changed = (newVol != m_volume || newMuted != m_muted);
    m_volume = newVol;
    m_muted = newMuted;
    if (changed) emit volumeChanged();
    emit osdTriggered(QStringLiteral("volume"), m_volume, m_muted);
}

void OsdMonitor::audioThread() {
    CoInitializeEx(nullptr, COINIT_MULTITHREADED);
    IMMDeviceEnumerator *enm = nullptr;
    IMMDevice *dev = nullptr;
    IAudioEndpointVolume *epv = nullptr;
    VolumeCallback *cb = nullptr;

    if (SUCCEEDED(CoCreateInstance(__uuidof(MMDeviceEnumerator), nullptr, CLSCTX_ALL,
                                   __uuidof(IMMDeviceEnumerator), reinterpret_cast<void **>(&enm))) && enm) {
        if (SUCCEEDED(enm->GetDefaultAudioEndpoint(eRender, eMultimedia, &dev)) && dev) {
            if (SUCCEEDED(dev->Activate(__uuidof(IAudioEndpointVolume), CLSCTX_ALL, nullptr, reinterpret_cast<void **>(&epv))) && epv) {
                float s = 0.5f; BOOL m = FALSE;
                epv->GetMasterVolumeLevelScalar(&s);
                epv->GetMute(&m);
                const int initV = static_cast<int>(std::lround(s * 100.0f));
                const bool initM = (m != FALSE);
                QMetaObject::invokeMethod(this, [this, initV, initM]() {
                    m_volume = initV; m_muted = initM;
                    emit volumeChanged();
                }, Qt::QueuedConnection);

                cb = new VolumeCallback(this, [this](int v, bool muted) {
                    QMetaObject::invokeMethod(this, [this, v, muted]() {
                        if (v != m_volume || muted != m_muted) {
                            m_volume = v; m_muted = muted;
                            emit volumeChanged();
                            emit osdTriggered(QStringLiteral("volume"), v, muted);
                        }
                    }, Qt::QueuedConnection);
                });
                epv->RegisterControlChangeNotify(cb);
                qInfo() << "Native C++20 Audio OSD watcher attached (vol=" << initV << "%, muted=" << initM << ")";

                while (m_running.load()) {
                    Sleep(150);
                }
                epv->UnregisterControlChangeNotify(cb);
                cb->Release();
                epv->Release();
            }
            dev->Release();
        }
        enm->Release();
    }
    CoUninitialize();
}
