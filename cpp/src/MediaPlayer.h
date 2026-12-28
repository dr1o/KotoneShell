#pragma once

#include <QObject>
#include <QString>
#include <atomic>

class MediaPlayerBackend : public QObject {
    Q_OBJECT
    Q_PROPERTY(bool hasMedia READ hasMedia NOTIFY mediaChanged)
    Q_PROPERTY(bool isPlaying READ isPlaying NOTIFY mediaChanged)
    Q_PROPERTY(bool playing READ isPlaying NOTIFY mediaChanged)
    Q_PROPERTY(QString title READ title NOTIFY mediaChanged)
    Q_PROPERTY(QString artist READ artist NOTIFY mediaChanged)
    Q_PROPERTY(QString album READ album NOTIFY mediaChanged)
    Q_PROPERTY(QString thumbnailUrl READ thumbnailUrl NOTIFY mediaChanged)
    Q_PROPERTY(QString coverUrl READ thumbnailUrl NOTIFY mediaChanged)
public:
    explicit MediaPlayerBackend(QObject *parent = nullptr);
    ~MediaPlayerBackend() override;

    bool hasMedia() const { return m_hasMedia; }
    bool isPlaying() const { return m_isPlaying; }
    QString title() const { return m_title; }
    QString artist() const { return m_artist; }
    QString album() const { return m_album; }
    QString thumbnailUrl() const { return m_thumbUrl; }

    Q_INVOKABLE void playPause();
    Q_INVOKABLE void nextTrack();
    Q_INVOKABLE void prevTrack();
    Q_INVOKABLE void refresh();

signals:
    void mediaChanged();

private:
    bool m_hasMedia = false;
    bool m_isPlaying = false;
    QString m_title = QStringLiteral("No Media Playing");
    QString m_artist;
    QString m_album;
    QString m_thumbUrl;
    QString m_lastTrackKey;
    int m_coverRev = 0;
    std::atomic<bool> m_busy{false};
    std::atomic<bool> m_alive{true};
};
