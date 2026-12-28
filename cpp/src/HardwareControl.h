#pragma once

#include <QAbstractNativeEventFilter>
#include <QCoreApplication>
#include <QObject>
#include <QString>
#include <QVariantList>
#include <QVector>

class HardwareControl : public QObject, public QAbstractNativeEventFilter {
    Q_OBJECT
    Q_PROPERTY(int refreshRate READ refreshRate NOTIFY refreshRateChanged)
    Q_PROPERTY(QVariantList availableRates READ availableRates NOTIFY refreshRateChanged)
    Q_PROPERTY(bool autoHzOnBattery READ autoHzOnBattery NOTIFY autoHzChanged)
    Q_PROPERTY(QString powerMode READ powerMode NOTIFY powerModeChanged)
public:
    explicit HardwareControl(QCoreApplication *app, QObject *parent = nullptr);
    ~HardwareControl() override;

    void stop();

    int refreshRate() const { return m_refreshRate; }
    QVariantList availableRates() const;
    bool autoHzOnBattery() const { return m_autoHz; }
    QString powerMode() const { return m_powerMode; }

    Q_INVOKABLE void refresh();
    Q_INVOKABLE void setRefreshRate(int targetHz);
    Q_INVOKABLE void cycleRefreshRate(int delta = 1);
    Q_INVOKABLE void setAutoHzOnBattery(bool enabled);
    Q_INVOKABLE void setPowerMode(const QString &mode);
    Q_INVOKABLE void cyclePowerMode(int delta = 1);
    Q_INVOKABLE bool isFullscreenGameActive() const;

    bool nativeEventFilter(const QByteArray &eventType, void *message, qintptr *result) override;

signals:
    void refreshRateChanged();
    void autoHzChanged();
    void powerModeChanged();
    void powerEventNotice(const QString &title, const QString &message, const QString &level);

private:
    int queryCurrentRate() const;
    QVector<int> queryAvailableRates() const;
    QString queryPowerMode() const;
    int queryPluggedState() const; // 1=AC, 0=Battery, -1=Unknown
    void onPowerStatusChanged();
    void applyAutoHzForPower();

    QCoreApplication *m_app = nullptr;
    unsigned long m_myPid = 0;
    QVector<int> m_availableRates;
    int m_refreshRate = 60;
    bool m_autoHz = true;
    QString m_powerMode = QStringLiteral("balanced");
    int m_lastPlugged = -1;
};
