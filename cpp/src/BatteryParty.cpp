#include "BatteryParty.h"
#include "WalkmanDevice.h"

#include <QJsonArray>
#include <QJsonDocument>
#include <QJsonObject>
#include <QProcess>
#include <QSet>
#include <cmath>
#include <thread>
#include <windows.h>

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
    const QString ps = QStringLiteral(
        "$out = @(); "
        "Get-PnpDevice -Status OK -ErrorAction SilentlyContinue | Where-Object { "
        "  $_.InstanceId -like 'BTHENUM*' -or $_.InstanceId -like 'BTHLE*' -or $_.FriendlyName -match 'Helios|Mouse|Headset|Controller|Buds|AirPods' "
        "} | ForEach-Object { "
        "  $p = Get-PnpDeviceProperty -InstanceId $_.InstanceId -KeyName '{104EA319-6EE2-4701-BD47-8DDBF425BBE5} 2' -ErrorAction SilentlyContinue; "
        "  if ($p -and $null -ne $p.Data) { $out += [PSCustomObject]@{ name = $_.FriendlyName; pct = [int]$p.Data } } "
        "}; $out | ConvertTo-Json -Compress");

    QProcess p;
    p.start(QStringLiteral("powershell"), {QStringLiteral("-NoProfile"), QStringLiteral("-WindowStyle"), QStringLiteral("Hidden"), QStringLiteral("-Command"), ps});
    QVariantList btItems;
    if (p.waitForFinished(3500)) {
        const QByteArray raw = p.readAllStandardOutput().trimmed();
        if (!raw.isEmpty()) {
            const auto doc = QJsonDocument::fromJson(raw);
            QJsonArray arr = doc.isArray() ? doc.array() : (doc.isObject() ? QJsonArray{doc.object()} : QJsonArray{});
            QSet<QString> seen;
            for (const auto &v : arr) {
                const QJsonObject o = v.toObject();
                const QString nm = o.value(QStringLiteral("name")).toString().trimmed();
                const int pct = o.value(QStringLiteral("pct")).toInt(-1);
                if (nm.isEmpty() || pct < 0 || pct > 100 || seen.contains(nm.toLower())) continue;
                seen.insert(nm.toLower());
                btItems.push_back(QVariantMap{
                    {QStringLiteral("id"), QStringLiteral("bt_%1").arg(btItems.size())},
                    {QStringLiteral("isLaptop"), false},
                    {QStringLiteral("name"), nm.toUpper().left(14)},
                    {QStringLiteral("sub"), QStringLiteral("BT")},
                    {QStringLiteral("percent"), pct},
                    {QStringLiteral("charging"), false},
                    {QStringLiteral("avatar"), QStringLiteral("aigis")},
                });
                if (btItems.size() >= 3) break;
            }
        }
    } else if (p.state() != QProcess::NotRunning) {
        p.kill();
        p.waitForFinished(500);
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
