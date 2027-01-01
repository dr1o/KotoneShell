#pragma once

#include <QObject>
#include <QString>
#include <atomic>
#include <thread>

class OsdMonitor : public QObject {
    Q_OBJECT
    Q_PROPERTY(int volume READ volume NOTIFY volumeChanged)
    Q_PROPERTY(bool muted READ muted NOTIFY volumeChanged)
    Q_PROPERTY(int brightness READ brightness NOTIFY brightnessChanged)
public:
    explicit OsdMonitor(QObject *parent = nullptr);
    ~OsdMonitor() override;

    int volume() const { return m_volume; }
    bool muted() const { return m_muted; }
    int brightness() const { return m_brightness; }

    void start();
    void stop();

    Q_INVOKABLE void triggerPreview(const QString &kind, int value, bool muted);
    Q_INVOKABLE void adjustVolume(int deltaPercent, bool toggleMute);

signals:
    void volumeChanged();
    void brightnessChanged();
    void osdTriggered(const QString &kind, int value, bool muted);

private:
    void audioThread();

    int m_volume = 50;
    bool m_muted = false;
    int m_brightness = 100;
    std::atomic<bool> m_running{false};
    std::thread m_audioThread;
};
