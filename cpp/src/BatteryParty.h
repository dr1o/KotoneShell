#pragma once

#include <QObject>
#include <QTimer>
#include <QVariantList>
#include <atomic>

class WalkmanDevice;

class BatteryPartyBackend : public QObject {
    Q_OBJECT
    Q_PROPERTY(QVariantList devices READ devices NOTIFY devicesChanged)
    Q_PROPERTY(int cpuPercent READ cpuPercent NOTIFY vitalsChanged)
    Q_PROPERTY(int ramPercent READ ramPercent NOTIFY vitalsChanged)
public:
    explicit BatteryPartyBackend(WalkmanDevice *walkman = nullptr, QObject *parent = nullptr);

    QVariantList devices() const { return m_devices; }
    int cpuPercent() const { return m_cpuPct; }
    int ramPercent() const { return m_ramPct; }

    Q_INVOKABLE void setLivePolling(bool active);
    Q_INVOKABLE void refresh();

signals:
    void devicesChanged();
    void vitalsChanged();

private:
    void sampleVitals();
    QVariantMap buildLaptopEntry() const;
    QVariantMap buildWalkmanEntry(bool &ok) const;
    void refreshFast();
    void scanPeripheralsWorker();

    WalkmanDevice *m_walkman = nullptr;
    QVariantList m_devices;
    int m_cpuPct = 0;
    int m_ramPct = 0;
    std::atomic<bool> m_busy{false};
    QTimer m_timer;
    quint64 m_prevIdle = 0, m_prevKernel = 0, m_prevUser = 0;
};
