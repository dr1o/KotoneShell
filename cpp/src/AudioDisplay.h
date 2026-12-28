#pragma once

#include <QObject>
#include <QString>
#include <QVariantMap>
#include <atomic>
#include <mutex>

class AudioDisplayBackend : public QObject {
    Q_OBJECT
public:
    explicit AudioDisplayBackend(QObject *parent = nullptr);

    Q_INVOKABLE void requestSnapshot();
    Q_INVOKABLE void setVolume(int pct);
    Q_INVOKABLE void toggleMute();
    Q_INVOKABLE void setAppVolume(qint64 pid, int pct);
    Q_INVOKABLE void toggleAppMute(qint64 pid);
    Q_INVOKABLE void setBrightness(int pct);
    Q_INVOKABLE void setDefaultAudioDevice(const QString &deviceId);
    Q_INVOKABLE void powerAction(const QString &action);

signals:
    void snapshotReady(const QVariantMap &snap);

private:
    void snapshotWorker();
    void brightnessWorker();

    QVariantMap m_lastSnap;
    bool m_hasSnap = false;
    std::mutex m_brightMtx;
    int m_pendingBright = -1;
    bool m_brightBusy = false;
    unsigned long m_myPid = 0;
};
