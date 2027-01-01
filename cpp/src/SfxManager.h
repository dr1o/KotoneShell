#pragma once

#include <QByteArray>
#include <QElapsedTimer>
#include <QHash>
#include <QObject>
#include <QString>
#include <QStringList>

class SfxManager : public QObject {
    Q_OBJECT
public:
    explicit SfxManager(bool enabled = true, QObject *parent = nullptr);
    ~SfxManager() override;

    void setEnabled(bool enabled);
    Q_INVOKABLE void play(const QString &key);
    Q_INVOKABLE void playVoiceBucket(const QString &bucket);
    Q_INVOKABLE void playVoiceId(const QString &id);
    Q_INVOKABLE bool hasVoiceClips(const QString &bucket) const;
    Q_INVOKABLE void reloadVoiceClips();
    QString voiceManifestPrompt() const;

private:
    void loadAll();
    void playVoicePath(const QString &path);
    static QByteArray scaleWavVolume(QByteArray wav, float volume);

    bool m_enabled = true;
    QHash<QString, QByteArray> m_clips;
    QHash<QString, qint64> m_lastPlayMs;
    QHash<QString, QStringList> m_voicePaths;
    QHash<QString, QString> m_voiceIdPaths;
    QString m_voiceManifestPrompt;
    QHash<QString, QByteArray> m_voiceCache;
    QHash<QString, int> m_lastVoiceIndex;
    QByteArray m_activeVoiceBuf;
    qint64 m_lastVoicePlayMs = -2000;
    QElapsedTimer m_clock;
};
