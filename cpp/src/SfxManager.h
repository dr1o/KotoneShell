#pragma once

#include <QByteArray>
#include <QElapsedTimer>
#include <QHash>
#include <QObject>
#include <QString>

class SfxManager : public QObject {
    Q_OBJECT
public:
    explicit SfxManager(bool enabled = true, QObject *parent = nullptr);
    ~SfxManager() override;

    void setEnabled(bool enabled);
    Q_INVOKABLE void play(const QString &key);

private:
    void loadAll();
    static QByteArray scaleWavVolume(QByteArray wav, float volume);

    bool m_enabled = true;
    QHash<QString, QByteArray> m_clips;
    QHash<QString, qint64> m_lastPlayMs;
    QElapsedTimer m_clock;
};
