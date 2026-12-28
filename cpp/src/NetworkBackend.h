#pragma once

#include <QObject>
#include <QString>
#include <QVariantList>
#include <QVariantMap>
#include <atomic>

class NetworkBackend : public QObject {
    Q_OBJECT
    Q_PROPERTY(QString connectedSsid READ connectedSsid NOTIFY snapshotReady)
    Q_PROPERTY(int signalPct READ signalPct NOTIFY snapshotReady)
    Q_PROPERTY(QString ipAddress READ ipAddress NOTIFY snapshotReady)
    Q_PROPERTY(QString radioType READ radioType NOTIFY snapshotReady)
    Q_PROPERTY(QVariantList networks READ networks NOTIFY snapshotReady)
    Q_PROPERTY(QString statusMsg READ statusMsg NOTIFY statusChanged)
    Q_PROPERTY(bool warpAvailable READ warpAvailable NOTIFY warpChanged)
    Q_PROPERTY(bool warpConnected READ warpConnected NOTIFY warpChanged)
    Q_PROPERTY(QString warpStatus READ warpStatus NOTIFY warpChanged)
    Q_PROPERTY(bool wifiOn READ wifiOn NOTIFY radiosChanged)
    Q_PROPERTY(bool bluetoothOn READ bluetoothOn NOTIFY radiosChanged)
    Q_PROPERTY(bool lanConnected READ lanConnected NOTIFY snapshotReady)
    Q_PROPERTY(QString lanName READ lanName NOTIFY snapshotReady)
    Q_PROPERTY(QString lanSummary READ lanSummary NOTIFY snapshotReady)
    Q_PROPERTY(QVariantMap selectedDetails READ selectedDetails NOTIFY detailsReady)
public:
    explicit NetworkBackend(QObject *parent = nullptr);

    QString connectedSsid() const { return m_connectedSsid; }
    int signalPct() const { return m_signalPct; }
    QString ipAddress() const { return m_ipAddress; }
    QString radioType() const { return m_radioType; }
    QVariantList networks() const { return m_networks; }
    QString statusMsg() const { return m_statusMsg; }
    bool warpAvailable() const { return m_warpAvailable; }
    bool warpConnected() const { return m_warpConnected; }
    QString warpStatus() const { return m_warpStatus; }
    bool wifiOn() const { return m_wifiOn; }
    bool bluetoothOn() const { return m_bluetoothOn; }
    bool lanConnected() const { return m_lanConnected; }
    QString lanName() const { return m_lanName; }
    QString lanSummary() const { return m_lanSummary; }
    QVariantMap selectedDetails() const { return m_selectedDetails; }

    Q_INVOKABLE void requestScan();
    Q_INVOKABLE void requestDetails(const QString &ssid);
    Q_INVOKABLE void connectWifi(const QString &ssid, const QString &password);
    Q_INVOKABLE void disconnectWifi();
    Q_INVOKABLE void forgetWifi(const QString &ssid);
    Q_INVOKABLE void toggleWarp();
    Q_INVOKABLE void toggleWifiRadio();
    Q_INVOKABLE void toggleBluetoothRadio();
    Q_INVOKABLE void openWindowsSettings(const QString &uri);

signals:
    void snapshotReady();
    void detailsReady();
    void statusChanged();
    void warpChanged();
    void radiosChanged();

private:
    void setStatus(const QString &msg);
    void scanWorker();
    void loadDetailsSync(const QString &ssid);
    void queryWarp();
    void queryLan();
    void queryRadios();
    void setRadio(bool isWifi, bool turnOn);

    QString m_connectedSsid;
    int m_signalPct = 0;
    QString m_ipAddress;
    QString m_radioType;
    QVariantList m_networks;
    QString m_statusMsg;
    bool m_warpAvailable = false;
    bool m_warpConnected = false;
    QString m_warpStatus = QStringLiteral("Unavailable");
    bool m_wifiOn = true;
    bool m_bluetoothOn = false;
    bool m_lanConnected = false;
    QString m_lanName = QStringLiteral("Ethernet");
    QString m_lanSummary = QStringLiteral("Cable Unplugged");
    QVariantMap m_selectedDetails;
    std::atomic<bool> m_busy{false};
};
