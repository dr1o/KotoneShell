#include "HardwareControl.h"
#include "SettingsStore.h"

#include <QDebug>
#include <QTimer>
#include <algorithm>
#include <set>
#include <windows.h>

extern "C" {
typedef DWORD(WINAPI *PFN_PowerGetEffectiveOverlayScheme)(GUID *EffectiveOverlayGuid);
typedef DWORD(WINAPI *PFN_PowerSetActiveOverlayScheme)(const GUID *OverlaySchemeGuid);
}

static const GUID GUID_SAVER       = {0x961cc777, 0x2547, 0x4f9d, {0x81, 0x74, 0x7d, 0x86, 0x18, 0x1b, 0x8a, 0x7a}};
static const GUID GUID_BALANCED    = {0x00000000, 0x0000, 0x0000, {0x00, 0x00, 0x00, 0x00, 0x00, 0x00, 0x00, 0x00}};
static const GUID GUID_PERFORMANCE = {0xded574b5, 0x45a0, 0x4f42, {0x87, 0x37, 0x46, 0x34, 0x5c, 0x09, 0xc2, 0x38}};

static bool guidEq(const GUID &a, const GUID &b) {
    return memcmp(&a, &b, sizeof(GUID)) == 0;
}

HardwareControl::HardwareControl(QCoreApplication *app, QObject *parent)
    : QObject(parent), m_app(app), m_myPid(GetCurrentProcessId()) {
    const auto cfg = SettingsStore::load();
    m_autoHz = cfg.autoHzOnBattery;
    m_availableRates = queryAvailableRates();
    m_refreshRate = queryCurrentRate();
    m_powerMode = queryPowerMode();
    m_lastPlugged = queryPluggedState();

    if (m_app) m_app->installNativeEventFilter(this);
    if (m_autoHz) applyAutoHzForPower();
}

HardwareControl::~HardwareControl() {
    stop();
}

void HardwareControl::stop() {
    if (m_app) {
        m_app->removeNativeEventFilter(this);
        m_app = nullptr;
    }
}

QVariantList HardwareControl::availableRates() const {
    QVariantList out;
    for (int r : m_availableRates) out.push_back(r);
    return out;
}

int HardwareControl::queryCurrentRate() const {
    DEVMODEW dm{};
    dm.dmSize = sizeof(dm);
    if (EnumDisplaySettingsW(nullptr, ENUM_CURRENT_SETTINGS, &dm)) {
        return static_cast<int>(dm.dmDisplayFrequency);
    }
    return 60;
}

QVector<int> HardwareControl::queryAvailableRates() const {
    DEVMODEW cur{};
    cur.dmSize = sizeof(cur);
    if (!EnumDisplaySettingsW(nullptr, ENUM_CURRENT_SETTINGS, &cur)) return {60};

    std::set<int> rates;
    DEVMODEW dm{};
    dm.dmSize = sizeof(dm);
    for (DWORD i = 0; EnumDisplaySettingsW(nullptr, i, &dm); ++i) {
        if (dm.dmPelsWidth == cur.dmPelsWidth &&
            dm.dmPelsHeight == cur.dmPelsHeight &&
            dm.dmBitsPerPel == cur.dmBitsPerPel &&
            dm.dmDisplayFrequency >= 48) {
            rates.insert(static_cast<int>(dm.dmDisplayFrequency));
        }
    }
    QVector<int> out;
    for (int r : rates) out.push_back(r);
    if (out.isEmpty()) out.push_back(static_cast<int>(cur.dmDisplayFrequency));
    return out;
}

QString HardwareControl::queryPowerMode() const {
    if (HMODULE mod = LoadLibraryW(L"powrprof.dll")) {
        auto fn = reinterpret_cast<PFN_PowerGetEffectiveOverlayScheme>(
            GetProcAddress(mod, "PowerGetEffectiveOverlayScheme"));
        if (fn) {
            GUID g{};
            if (fn(&g) == ERROR_SUCCESS) {
                FreeLibrary(mod);
                if (guidEq(g, GUID_SAVER)) return QStringLiteral("saver");
                if (guidEq(g, GUID_PERFORMANCE)) return QStringLiteral("performance");
                return QStringLiteral("balanced");
            }
        }
        FreeLibrary(mod);
    }
    return QStringLiteral("balanced");
}

int HardwareControl::queryPluggedState() const {
    SYSTEM_POWER_STATUS sps{};
    if (!GetSystemPowerStatus(&sps)) return -1;
    if (sps.ACLineStatus == 1) return 1;
    if (sps.ACLineStatus == 0) return 0;
    return -1;
}

void HardwareControl::refresh() {
    const int hz = queryCurrentRate();
    if (hz != m_refreshRate) {
        m_refreshRate = hz;
        emit refreshRateChanged();
    }
    const QString pm = queryPowerMode();
    if (pm != m_powerMode) {
        m_powerMode = pm;
        emit powerModeChanged();
    }
}

void HardwareControl::setRefreshRate(int targetHz) {
    if (!m_availableRates.contains(targetHz)) return;
    DEVMODEW dm{};
    dm.dmSize = sizeof(dm);
    if (!EnumDisplaySettingsW(nullptr, ENUM_CURRENT_SETTINGS, &dm)) return;
    if (static_cast<int>(dm.dmDisplayFrequency) == targetHz) {
        if (m_refreshRate != targetHz) {
            m_refreshRate = targetHz;
            emit refreshRateChanged();
        }
        return;
    }
    dm.dmDisplayFrequency = static_cast<DWORD>(targetHz);
    dm.dmFields = DM_DISPLAYFREQUENCY;
    if (ChangeDisplaySettingsW(&dm, 0) == DISP_CHANGE_SUCCESSFUL) {
        m_refreshRate = targetHz;
        emit refreshRateChanged();
        qInfo() << "Display refresh rate switched ->" << targetHz << "Hz";
    }
}

void HardwareControl::cycleRefreshRate(int delta) {
    if (m_availableRates.size() <= 1) return;
    int idx = m_availableRates.indexOf(m_refreshRate);
    if (idx < 0) idx = 0;
    const int n = m_availableRates.size();
    setRefreshRate(m_availableRates[((idx + delta) % n + n) % n]);
}

void HardwareControl::setAutoHzOnBattery(bool enabled) {
    if (m_autoHz == enabled) return;
    m_autoHz = enabled;
    auto cfg = SettingsStore::load();
    cfg.autoHzOnBattery = m_autoHz;
    SettingsStore::save(cfg);
    emit autoHzChanged();
    if (m_autoHz) applyAutoHzForPower();
}

void HardwareControl::setPowerMode(const QString &mode) {
    const QString m = mode.trimmed().toLower();
    const GUID *target = nullptr;
    if (m == QLatin1String("saver")) target = &GUID_SAVER;
    else if (m == QLatin1String("balanced")) target = &GUID_BALANCED;
    else if (m == QLatin1String("performance")) target = &GUID_PERFORMANCE;
    if (!target) return;

    if (HMODULE mod = LoadLibraryW(L"powrprof.dll")) {
        auto fn = reinterpret_cast<PFN_PowerSetActiveOverlayScheme>(
            GetProcAddress(mod, "PowerSetActiveOverlayScheme"));
        if (fn && fn(target) == ERROR_SUCCESS) {
            m_powerMode = m;
            emit powerModeChanged();
            qInfo() << "Windows Power Mode switched ->" << m;
        }
        FreeLibrary(mod);
    }
}

void HardwareControl::cyclePowerMode(int delta) {
    static const QStringList order = {QStringLiteral("saver"), QStringLiteral("balanced"), QStringLiteral("performance")};
    int idx = order.indexOf(m_powerMode);
    if (idx < 0) idx = 1;
    setPowerMode(order[((idx + delta) % 3 + 3) % 3]);
}

void HardwareControl::applyAutoHzForPower() {
    if (m_availableRates.size() <= 1) return;
    const int plugged = queryPluggedState();
    if (plugged < 0) return;
    const int target = (plugged == 1) ? m_availableRates.back() : m_availableRates.front();
    if (target != m_refreshRate) setRefreshRate(target);
}

void HardwareControl::onPowerStatusChanged() {
    const int plugged = queryPluggedState();
    if (plugged < 0 || plugged == m_lastPlugged) return;
    m_lastPlugged = plugged;
    if (m_autoHz) applyAutoHzForPower();
    if (plugged == 1) {
        const QString msg = m_autoHz
            ? QStringLiteral("Power link restored! Switching back to %1 Hz!").arg(m_refreshRate)
            : QStringLiteral("Power link restored! AC power is active.");
        emit powerEventNotice(QStringLiteral("FUUKA · POWER"), msg, QStringLiteral("normal"));
    } else {
        const QString msg = m_autoHz
            ? QStringLiteral("Running on battery — dropping to %1 Hz to save power!").arg(m_refreshRate)
            : QStringLiteral("Switched to battery power! I'll keep an eye on your charge.");
        emit powerEventNotice(QStringLiteral("FUUKA · BATTERY"), msg, QStringLiteral("normal"));
    }
}

bool HardwareControl::isFullscreenGameActive() const {
    HWND fg = GetForegroundWindow();
    if (!fg) return false;
    DWORD pid = 0;
    GetWindowThreadProcessId(fg, &pid);
    if (pid == m_myPid) return false;

    wchar_t cls[128]{};
    GetClassNameW(fg, cls, 128);
    const QString c = QString::fromWCharArray(cls);
    if (c == QLatin1String("Progman") || c == QLatin1String("WorkerW") ||
        c == QLatin1String("Shell_TrayWnd") || c == QLatin1String("Shell_SecondaryTrayWnd")) {
        return false;
    }

    const LONG_PTR style = GetWindowLongPtrW(fg, GWL_STYLE);
    if ((style & WS_CAPTION) == WS_CAPTION) return false;

    RECT r{};
    if (!GetWindowRect(fg, &r)) return false;
    const int sw = GetSystemMetrics(SM_CXSCREEN);
    const int sh = GetSystemMetrics(SM_CYSCREEN);
    return (r.right - r.left) >= sw && (r.bottom - r.top) >= sh && r.left <= 2 && r.top <= 2;
}

bool HardwareControl::nativeEventFilter(const QByteArray &eventType, void *message, qintptr *) {
    if (eventType == "windows_generic_MSG" || eventType == "windows_dispatcher_MSG") {
        auto *msg = static_cast<MSG *>(message);
        if (msg && msg->message == WM_POWERBROADCAST && msg->wParam == PBT_APMPOWERSTATUSCHANGE) {
            QTimer::singleShot(150, this, &HardwareControl::onPowerStatusChanged);
        }
    }
    return false;
}
