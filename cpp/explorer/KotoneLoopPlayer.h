#pragma once

#include <QElapsedTimer>
#include <QImage>
#include <QMutex>
#include <QQuickItem>
#include <QRectF>
#include <QString>
#include <QTimer>
#include <QWaitCondition>
#include <atomic>
#include <deque>
#include <memory>
#include <thread>

struct KotoneClipMeta {
    QString name;
    QString dirPath;
    QString pattern;
    QString group;
    QString mode;
    double fps = 60.0;
    int frameCount = 0;
    int width = 0;
    int height = 0;
    QRectF cropBox;
    QSizeF sourceRes;
    bool valid = false;
};

class KotoneLoopPlayer : public QQuickItem {
    Q_OBJECT
    Q_PROPERTY(QString clipName READ clipName WRITE setClipName NOTIFY clipNameChanged)
    Q_PROPERTY(QString nextClipName READ nextClipName WRITE setNextClipName NOTIFY nextClipNameChanged)
    Q_PROPERTY(bool playing READ playing WRITE setPlaying NOTIFY playingChanged)
    Q_PROPERTY(qreal playbackRate READ playbackRate WRITE setPlaybackRate NOTIFY playbackRateChanged)
    Q_PROPERTY(int fillMode READ fillMode WRITE setFillMode NOTIFY fillModeChanged)
    Q_PROPERTY(int frameWidth READ frameWidth NOTIFY clipMetaChanged)
    Q_PROPERTY(int frameHeight READ frameHeight NOTIFY clipMetaChanged)
    Q_PROPERTY(qreal clipFps READ clipFps NOTIFY clipMetaChanged)
    Q_PROPERTY(int frameCount READ frameCount NOTIFY clipMetaChanged)
    Q_PROPERTY(int currentFrame READ currentFrame NOTIFY currentFrameChanged)
    Q_PROPERTY(bool hasFrames READ hasFrames NOTIFY clipMetaChanged)

public:
    enum FillMode {
        PreserveAspectFit = 0,
        PreserveAspectCrop = 1,
        AlignBottomFit = 2,
        AlignTopFit = 3,
        AlignLeftFit = 4,
        AlignRightBottomFit = 5
    };
    Q_ENUM(FillMode)

    explicit KotoneLoopPlayer(QQuickItem *parent = nullptr);
    ~KotoneLoopPlayer() override;

    QString clipName() const { return m_clipName; }
    void setClipName(const QString &name);

    QString nextClipName() const { return m_nextClipName; }
    void setNextClipName(const QString &name);

    bool playing() const { return m_playing; }
    void setPlaying(bool play);

    qreal playbackRate() const { return m_playbackRate; }
    void setPlaybackRate(qreal rate);

    int fillMode() const { return m_fillMode; }
    void setFillMode(int mode);

    int frameWidth() const { return m_activeMeta.width; }
    int frameHeight() const { return m_activeMeta.height; }
    qreal clipFps() const { return m_activeMeta.fps; }
    int frameCount() const { return m_activeMeta.frameCount; }
    int currentFrame() const { return m_currentFrame; }
    bool hasFrames() const { return m_activeMeta.valid && m_activeMeta.frameCount > 0; }

    Q_INVOKABLE void playSequence(const QString &introClip, const QString &loopClip);
    Q_INVOKABLE void triggerOneshot(const QString &oneshotClip, const QString &returnLoopClip);
    Q_INVOKABLE void restart();
    Q_INVOKABLE void reloadManifest();

signals:
    void clipNameChanged();
    void nextClipNameChanged();
    void playingChanged();
    void playbackRateChanged();
    void fillModeChanged();
    void clipMetaChanged();
    void currentFrameChanged();
    void oneshotFinished(const QString &clipName);

protected:
    QSGNode *updatePaintNode(QSGNode *oldNode, UpdatePaintNodeData *data) override;
    void itemChange(ItemChange change, const ItemChangeData &value) override;

private slots:
    void onTick();
    void updatePumpState();

private:
    struct DecodedFrame {
        QString clipName;
        int index = -1;
        QImage image;
    };

    void startWorker();
    void stopWorker();
    void workerLoop();
    void activateClip(const QString &name, const QString &handoffClip);
    bool isEffectivelyActive() const;

    QString m_clipName;
    QString m_nextClipName;
    KotoneClipMeta m_activeMeta;
    bool m_playing = true;
    qreal m_playbackRate = 1.0;
    int m_fillMode = PreserveAspectFit;
    int m_currentFrame = 0;
    int m_uploadedFrame = -1;
    QString m_uploadedClip;

    QTimer m_pumpTimer;
    QElapsedTimer m_clock;
    double m_elapsedOffsetSec = 0.0;

    // Async pre-decode ring buffer
    QMutex m_mtx;
    QWaitCondition m_cv;
    std::thread m_worker;
    std::atomic<bool> m_stopWorker{false};
    QString m_workerClip;
    QString m_workerNextClip;
    int m_workerTargetFrame = 0;
    uint64_t m_workerGeneration = 0;
    std::deque<DecodedFrame> m_ring;
    QImage m_pendingImage;
    bool m_hasPendingImage = false;
};
