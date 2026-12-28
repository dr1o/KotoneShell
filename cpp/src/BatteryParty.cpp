#include "BatteryParty.h"
#include "WalkmanDevice.h"

#include <QSet>
#include <cmath>
#include <thread>
#include <windows.h>
#include <setupapi.h>
#include <devpropdef.h>

// DEVPKEY_Bluetooth_Battery: {104EA319-6EE2-4701-BD47-8DDBF425BBE5}, pid 2
static constexpr DEVPROPKEY kDevPkeyBtBattery = {
    {0x104EA319, 0x6EE2, 0x4701, {0xBD, 0x47, 0x8D, 0xDB, 0xF4, 0x25, 0xBB, 0xE5}}, 2
};

static quint64 ft64(const FILETIME &ft) {
    return (static_cast<quint64>(ft.dwHighDateTime) << 32) | ft.dwLowDateTime;
}

BatteryPartyBackend::BatteryPartyBackend(WalkmanDevice *walkman, QObject *parent)
    : QObject(parent), m_walkman(walkman) {
    m_timer.setInterval(1200);
    connect(&m_timer, &QTimer::timeout, this, &BatteryPartyBackend::sampleVitals);
    FILETIME id{}, kr{}, us{};
    if (GetSystemTimes(&id, &kr, &us)) {
        m_prevIdle = ft64(id); m_prevKernel = ft64(kr); m_prevUser = ft64(us);
    }
    sampleVitals();
    refreshFast();
    if (m_walkman) {
        connect(m_walkman, &WalkmanDevice::deviceChanged, this, &BatteryPartyBackend::refreshFast);
    }
}

void BatteryPartyBackend::setLivePolling(bool active) {
    if (active) {
        sampleVitals();
        if (!m_timer.isActive()) m_timer.start();
    } else {
        if (m_timer.isActive()) m_timer.stop();
    }
}

void BatteryPartyBackend::sampleVitals() {
    int cpu = m_cpuPct;
    FILETIME id{}, kr{}, us{};
    if (GetSystemTimes(&id, &kr, &us)) {
        const quint64 idle = ft64(id), kern = ft64(kr), user = ft64(us);
        const quint64 dIdle = idle - m_prevIdle;
        const quint64 dTot = (kern - m_prevKernel) + (user - m_prevUser);
        if (dTot > 0) cpu = qBound(0, static_cast<int>(std::lround(100.0 * (1.0 - double(dIdle) / double(dTot)))), 100);
        m_prevIdle = idle; m_prevKernel = kern; m_prevUser = user;
    }
    MEMORYSTATUSEX ms{};
    ms.dwLength = sizeof(ms);
    int ram = m_ramPct;
    if (GlobalMemoryStatusEx(&ms)) ram = static_cast<int>(ms.dwMemoryLoad);

    if (cpu != m_cpuPct || ram != m_ramPct) {
        m_cpuPct = cpu;
        m_ramPct = ram;
        emit vitalsChanged();
    }
}

QVariantMap BatteryPartyBackend::buildLaptopEntry() const {
    int pct = 100;
    bool plugged = true;
    QString sub = QStringLiteral("MAX");
    SYSTEM_POWER_STATUS sps{};
    if (GetSystemPowerStatus(&sps) && sps.BatteryLifePercent <= 100) {
        pct = static_cast<int>(sps.BatteryLifePercent);
        plugged = (sps.ACLineStatus == 1);
        if (plugged) {
            sub = pct >= 99 ? QStringLiteral("MAX") : QStringLiteral("CHG");
        } else if (sps.BatteryLifeTime != 0xFFFFFFFF && sps.BatteryLifeTime > 0 && sps.BatteryLifeTime < 86400 * 3) {
            const DWORD hrs = sps.BatteryLifeTime / 3600;
            const DWORD mins = (sps.BatteryLifeTime % 3600) / 60;
            sub = hrs > 0 ? QStringLiteral("%1h%2m").arg(hrs).arg(mins, 2, 10, QChar('0'))
                          : QStringLiteral("%1m").arg(mins);
        } else {
            sub = QStringLiteral("BAT");
        }
    }
    return {
        {QStringLiteral("id"), QStringLiteral("laptop")},
        {QStringLiteral("isLaptop"), true},
        {QStringLiteral("name"), QStringLiteral("KOTONE")},
        {QStringLiteral("sub"), sub},
        {QStringLiteral("percent"), pct},
        {QStringLiteral("charging"), plugged},
        {QStringLiteral("avatar"), QStringLiteral("kotone")},
    };
}

QVariantMap BatteryPartyBackend::buildWalkmanEntry(bool &ok) const {
    ok = false;
    if (!m_walkman || !m_walkman->connected()) return {};
    ok = true;
    const int pct = m_walkman->batteryPercent();
    return {
        {QStringLiteral("id"), QStringLiteral("walkman")},
        {QStringLiteral("isLaptop"), false},
        {QStringLiteral("name"), m_walkman->deviceName().toUpper().left(14)},
        {QStringLiteral("sub"), QStringLiteral("USB")},
        {QStringLiteral("percent"), pct >= 0 ? qBound(0, pct, 100) : 100},
        {QStringLiteral("charging"), true},
        {QStringLiteral("avatar"), QStringLiteral("fuuka")},
    };
}

void BatteryPartyBackend::refreshFast() {
    QVariantList items;
    items.push_back(buildLaptopEntry());
    bool hasWm = false;
    const QVariantMap wm = buildWalkmanEntry(hasWm);
    if (hasWm) items.push_back(wm);
    for (const QVariant &v : m_devices) {
        if (v.toMap().value(QStringLiteral("id")).toString().startsWith(QLatin1String("bt_"))) {
            items.push_back(v);
        }
    }
    m_devices = items;
    emit devicesChanged();
}

void BatteryPartyBackend::refresh() {
    sampleVitals();
    refreshFast();
    if (m_busy.exchange(true)) return;
    std::thread(&BatteryPartyBackend::scanPeripheralsWorker, this).detach();
}

void BatteryPartyBackend::scanPeripheralsWorker() {
    QVariantList btItems;
    QSet<QString> seen;

    // Pure native Win32 SetupAPI scan for Bluetooth / HID peripheral battery levels (<2ms, 0 PowerShell)
    HDEVINFO hDevInfo = SetupDiGetClassDevsW(nullptr, nullptr, nullptr, DIGCF_ALLCLASSES | DIGCF_PRESENT);
    if (hDevInfo != INVALID_HANDLE_VALUE) {
        SP_DEVINFO_DATA devData{};
        devData.cbSize = sizeof(devData);
        for (DWORD i = 0; SetupDiEnumDeviceInfo(hDevInfo, i, &devData); ++i) {
            DEVPROPTYPE propType = 0;
            BYTE batVal = 0;
            DWORD reqSize = 0;
            if (!SetupDiGetDevicePropertyW(hDevInfo, &devData, &kDevPkeyBtBattery, &propType,
                                           &batVal, sizeof(batVal), &reqSize, 0)) {
                continue;
            }
            if (propType != DEVPROP_TYPE_BYTE || batVal > 100) continue;

            wchar_t nameBuf[512]{};
            QString nm;
            if (SetupDiGetDeviceRegistryPropertyW(hDevInfo, &devData, SPDRP_FRIENDLYNAME, nullptr,
                                                  reinterpret_cast<PBYTE>(nameBuf), sizeof(nameBuf), &reqSize) ||
                SetupDiGetDeviceRegistryPropertyW(hDevInfo, &devData, SPDRP_DEVICEDESC, nullptr,
                                                  reinterpret_cast<PBYTE>(nameBuf), sizeof(nameBuf), &reqSize)) {
                nm = QString::fromWCharArray(nameBuf).trimmed();
            }
            if (nm.isEmpty() || seen.contains(nm.toLower())) continue;
            seen.insert(nm.toLower());

            btItems.push_back(QVariantMap{
                {QStringLiteral("id"), QStringLiteral("bt_%1").arg(btItems.size())},
                {QStringLiteral("isLaptop"), false},
                {QStringLiteral("name"), nm.toUpper().left(14)},
                {QStringLiteral("sub"), QStringLiteral("BT")},
                {QStringLiteral("percent"), static_cast<int>(batVal)},
                {QStringLiteral("charging"), false},
                {QStringLiteral("avatar"), QStringLiteral("aigis")},
            });
            if (btItems.size() >= 3) break;
        }
        SetupDiDestroyDeviceInfoList(hDevInfo);
    }

    QMetaObject::invokeMethod(this, [this, btItems]() {
        QVariantList items;
        items.push_back(buildLaptopEntry());
        bool hasWm = false;
        const QVariantMap wm = buildWalkmanEntry(hasWm);
        if (hasWm) items.push_back(wm);
        items.append(btItems);
        m_devices = items;
        m_busy.store(false);
        emit devicesChanged();
    }, Qt::QueuedConnection);
}
