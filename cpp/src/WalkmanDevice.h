#pragma once

#include <QObject>
#include <QString>
#include <atomic>

class WalkmanDevice : public QObject {
    Q_OBJECT
    Q_PROPERTY(bool connected READ connected NOTIFY deviceChanged)
    Q_PROPERTY(QString deviceName READ deviceName NOTIFY deviceChanged)
    Q_PROPERTY(int batteryPercent READ batteryPercent NOTIFY deviceChanged)
    Q_PROPERTY(QString storageSummary READ storageSummary NOTIFY deviceChanged)
    Q_PROPERTY(QString statusText READ statusText NOTIFY statusChanged)
public:
    explicit WalkmanDevice(QObject *parent = nullptr);

    bool connected() const { return m_connected; }
    QString deviceName() const { return m_deviceName; }
    int batteryPercent() const { return m_batteryPercent; }
    QString storageSummary() const { return m_storageSummary; }
    QString statusText() const { return m_statusText; }

    Q_INVOKABLE void refresh();
    Q_INVOKABLE void openMusicFolder();
    Q_INVOKABLE void transferMusic();

signals:
    void deviceChanged();
    void statusChanged();

private:
    bool m_connected = false;
    QString m_deviceName = QStringLiteral("WALKMAN NWZ-B173F");
    int m_batteryPercent = -1;
    QString m_storageSummary;
    QString m_statusText;
    std::atomic<bool> m_busy{false};
};
