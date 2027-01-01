#include "KotoneLoopPlayer.h"
#include "../src/SettingsStore.h"

#include <QDebug>
#include <QDir>
#include <QFile>
#include <QHash>
#include <QJsonArray>
#include <QJsonDocument>
#include <QJsonObject>
#include <QMutexLocker>
#include <QQuickWindow>
#include <QSGSimpleTextureNode>
#include <QSGTexture>
#include <QVector>
#include <algorithm>

namespace {

constexpr int kRingAheadCount = 8;

class KotoneManifestStore {
public:
    static KotoneManifestStore &instance() {
        static KotoneManifestStore s;
        return s;
    }

    void ensureLoaded() {
        QMutexLocker lk(&m_mtx);
        if (m_loaded) return;
        loadLocked();
    }

    void reload() {
        QMutexLocker lk(&m_mtx);
        m_clips.clear();
        m_rawCache.clear();
        m_loaded = false;
        loadLocked();
    }

    KotoneClipMeta clipMeta(const QString &name) {
        QMutexLocker lk(&m_mtx);
        if (!m_loaded) loadLocked();
        return m_clips.value(name);
    }

    // Lazily loads all compressed PNG frames of a clip into RAM once (~1-12 MB compressed).
    // Thread-safe; called strictly from background decode worker so UI thread never touches disk.
    std::shared_ptr<QVector<QByteArray>> getClipRawBytes(const QString &name) {
        KotoneClipMeta meta;
        {
            QMutexLocker lk(&m_mtx);
            if (!m_loaded) loadLocked();
            auto it = m_rawCache.constFind(name);
            if (it != m_rawCache.constEnd()) {
                return it.value();
            }
            meta = m_clips.value(name);
        }
        if (!meta.valid || meta.frameCount <= 0) {
            return {};
        }

        auto vec = std::make_shared<QVector<QByteArray>>();
        vec->reserve(meta.frameCount);
        const QDir dir(meta.dirPath);
        const QByteArray patUtf8 = meta.pattern.toUtf8();

        for (int i = 0; i < meta.frameCount; ++i) {
            QString fname;
            if (patUtf8.contains('%')) {
                fname = QString::asprintf(patUtf8.constData(), i);
            } else {
                fname = QStringLiteral("frame_%1.png").arg(i, 4, 10, QLatin1Char('0'));
            }
            QFile f(dir.filePath(fname));
            if (f.open(QIODevice::ReadOnly)) {
                vec->push_back(f.readAll());
            } else {
                vec->push_back(QByteArray());
            }
        }

        {
            QMutexLocker lk(&m_mtx);
            m_rawCache.insert(name, vec);
        }
        return vec;
    }

private:
    void loadLocked() {
        m_loaded = true;
        const QString root = SettingsStore::rootDir();
        const QString manifestPath = QDir(root).filePath(QStringLiteral("assets/kotone_3d/loops/manifest.json"));
        QFile f(manifestPath);
        if (!f.open(QIODevice::ReadOnly)) {
            qWarning() << "KotoneLoopPlayer: manifest not found at" << manifestPath;
            return;
        }
        const auto doc = QJsonDocument::fromJson(f.readAll());
        if (!doc.isObject()) return;

        const QJsonObject clipsObj = doc.object().value(QStringLiteral("clips")).toObject();
        for (auto it = clipsObj.constBegin(); it != clipsObj.constEnd(); ++it) {
            const QJsonObject c = it.value().toObject();
            KotoneClipMeta m;
            m.name = it.key();
            m.dirPath = QDir(root).filePath(c.value(QStringLiteral("path")).toString());
            m.pattern = c.value(QStringLiteral("pattern")).toString(QStringLiteral("frame_%04d.png"));
            m.group = c.value(QStringLiteral("group")).toString();
            m.mode = c.value(QStringLiteral("mode")).toString(QStringLiteral("loop"));
            m.fps = std::max(1.0, c.value(QStringLiteral("fps")).toDouble(60.0));
            m.frameCount = c.value(QStringLiteral("frames")).toInt(0);
            m.width = c.value(QStringLiteral("width")).toInt(0);
            m.height = c.value(QStringLiteral("height")).toInt(0);

            const QJsonArray crop = c.value(QStringLiteral("crop_box_in_source")).toArray();
            if (crop.size() == 4) {
                m.cropBox = QRectF(crop[0].toDouble(), crop[1].toDouble(),
                                   crop[2].toDouble() - crop[0].toDouble(),
                                   crop[3].toDouble() - crop[1].toDouble());
            }
            const QJsonArray res = c.value(QStringLiteral("source_resolution")).toArray();
            if (res.size() == 2) {
                m.sourceRes = QSizeF(res[0].toDouble(), res[1].toDouble());
            }
            m.valid = m.frameCount > 0 && QDir(m.dirPath).exists();
            if (m.valid) {
                m_clips.insert(m.name, m);
            }
        }
        qInfo() << "KotoneManifestStore loaded" << m_clips.size() << "clips from manifest.json";
    }

    QMutex m_mtx;
    bool m_loaded = false;
    QHash<QString, KotoneClipMeta> m_clips;
    QHash<QString, std::shared_ptr<QVector<QByteArray>>> m_rawCache;
};

} // namespace

KotoneLoopPlayer::KotoneLoopPlayer(QQuickItem *parent)
    : QQuickItem(parent) {
    setFlag(ItemHasContents, true);
    KotoneManifestStore::instance().ensureLoaded();

    m_pumpTimer.setTimerType(Qt::PreciseTimer);
    m_pumpTimer.setInterval(4); // 250 Hz clock check -> cleanly drives both 60 FPS & 144 FPS clips
    connect(&m_pumpTimer, &QTimer::timeout, this, &KotoneLoopPlayer::onTick);

    startWorker();
}

KotoneLoopPlayer::~KotoneLoopPlayer() {
    m_pumpTimer.stop();
    stopWorker();
}

void KotoneLoopPlayer::startWorker() {
    m_stopWorker.store(false);
    m_worker = std::thread(&KotoneLoopPlayer::workerLoop, this);
}

void KotoneLoopPlayer::stopWorker() {
    m_stopWorker.store(true);
    {
        QMutexLocker lk(&m_mtx);
        m_cv.wakeAll();
    }
    if (m_worker.joinable()) {
        m_worker.join();
    }
}

void KotoneLoopPlayer::setClipName(const QString &name) {
    if (m_clipName == name) return;
    activateClip(name, m_nextClipName);
}

void KotoneLoopPlayer::setNextClipName(const QString &name) {
    if (m_nextClipName == name) return;
    m_nextClipName = name;
    {
        QMutexLocker lk(&m_mtx);
        m_workerNextClip = name;
        m_cv.wakeAll();
    }
    emit nextClipNameChanged();
}

void KotoneLoopPlayer::setPlaying(bool play) {
    if (m_playing == play) return;
    m_playing = play;
    if (m_playing) {
        m_clock.restart();
    } else if (m_clock.isValid()) {
        m_elapsedOffsetSec += m_clock.nsecsElapsed() * 1e-9;
    }
    updatePumpState();
    emit playingChanged();
}

void KotoneLoopPlayer::setPlaybackRate(qreal rate) {
    const qreal clamped = std::clamp(rate, 0.1, 4.0);
    if (qFuzzyCompare(m_playbackRate, clamped)) return;
    if (m_playing && m_clock.isValid()) {
        m_elapsedOffsetSec += (m_clock.nsecsElapsed() * 1e-9) * (m_playbackRate / clamped);
        m_clock.restart();
    }
    m_playbackRate = clamped;
    emit playbackRateChanged();
}

void KotoneLoopPlayer::setFillMode(int mode) {
    if (m_fillMode == mode) return;
    m_fillMode = mode;
    update();
    emit fillModeChanged();
}

void KotoneLoopPlayer::playSequence(const QString &introClip, const QString &loopClip) {
    const KotoneClipMeta introMeta = KotoneManifestStore::instance().clipMeta(introClip);
    if (introMeta.valid) {
        activateClip(introClip, loopClip);
    } else {
        activateClip(loopClip, QString());
    }
}

void KotoneLoopPlayer::triggerOneshot(const QString &oneshotClip, const QString &returnLoopClip) {
    const KotoneClipMeta meta = KotoneManifestStore::instance().clipMeta(oneshotClip);
    if (meta.valid) {
        activateClip(oneshotClip, returnLoopClip);
    } else if (!returnLoopClip.isEmpty()) {
        activateClip(returnLoopClip, QString());
    }
}

void KotoneLoopPlayer::restart() {
    if (!m_activeMeta.valid) return;
    m_currentFrame = 0;
    m_elapsedOffsetSec = 0.0;
    m_clock.restart();
    {
        QMutexLocker lk(&m_mtx);
        m_workerTargetFrame = 0;
        ++m_workerGeneration;
        m_ring.clear();
        m_cv.wakeAll();
    }
    updatePumpState();
    emit currentFrameChanged();
}

void KotoneLoopPlayer::reloadManifest() {
    KotoneManifestStore::instance().reload();
    const QString cur = m_clipName;
    const QString nxt = m_nextClipName;
    m_clipName.clear();
    activateClip(cur, nxt);
}

void KotoneLoopPlayer::activateClip(const QString &name, const QString &handoffClip) {
    const bool nameChanged = (m_clipName != name);
    const bool nextChanged = (m_nextClipName != handoffClip);

    m_clipName = name;
    m_nextClipName = handoffClip;
    m_activeMeta = KotoneManifestStore::instance().clipMeta(name);
    m_currentFrame = 0;
    m_elapsedOffsetSec = 0.0;
    m_clock.restart();

    {
        QMutexLocker lk(&m_mtx);
        m_workerClip = name;
        m_workerNextClip = handoffClip;
        m_workerTargetFrame = 0;
        ++m_workerGeneration;
        // Preserve already-prefetched frames if they already match the new clip (0ms seamless handoff!)
        while (!m_ring.empty() && m_ring.front().clipName != name) {
            m_ring.pop_front();
        }
        m_cv.wakeAll();
    }

    updatePumpState();
    if (nameChanged) emit clipNameChanged();
    if (nextChanged) emit nextClipNameChanged();
    emit clipMetaChanged();
    emit currentFrameChanged();
    update();
}

bool KotoneLoopPlayer::isEffectivelyActive() const {
    if (!m_playing || !m_activeMeta.valid || !isVisible()) return false;
    if (auto *w = window()) {
        if (!w->isVisible() || w->visibility() == QWindow::Minimized) {
            return false;
        }
    }
    return true;
}

void KotoneLoopPlayer::updatePumpState() {
    if (isEffectivelyActive()) {
        if (!m_clock.isValid()) m_clock.start();
        if (!m_pumpTimer.isActive()) m_pumpTimer.start();
    } else {
        if (m_pumpTimer.isActive()) m_pumpTimer.stop();
    }
}

void KotoneLoopPlayer::itemChange(ItemChange change, const ItemChangeData &value) {
    QQuickItem::itemChange(change, value);
    if (change == ItemVisibleHasChanged || change == ItemSceneChange) {
        if (change == ItemSceneChange && value.window) {
            connect(value.window, &QWindow::visibilityChanged,
                    this, &KotoneLoopPlayer::updatePumpState, Qt::UniqueConnection);
        }
        if (isEffectivelyActive()) {
            m_clock.restart();
        }
        updatePumpState();
    }
}

void KotoneLoopPlayer::onTick() {
    if (!isEffectivelyActive()) {
        m_pumpTimer.stop();
        return;
    }

    const double elapsedSec = m_elapsedOffsetSec + m_clock.nsecsElapsed() * 1e-9;
    const int rawFrame = static_cast<int>(elapsedSec * m_activeMeta.fps * m_playbackRate);
    int targetFrame = 0;

    if (m_activeMeta.mode == QLatin1String("oneshot")) {
        if (rawFrame >= m_activeMeta.frameCount) {
            const QString finished = m_clipName;
            if (!m_nextClipName.isEmpty()) {
                const QString next = m_nextClipName;
                m_nextClipName.clear();
                emit nextClipNameChanged();
                emit oneshotFinished(finished);
                activateClip(next, QString());
                return;
            }
            targetFrame = m_activeMeta.frameCount - 1;
            emit oneshotFinished(finished);
            setPlaying(false);
        } else {
            targetFrame = std::max(0, rawFrame);
        }
    } else {
        targetFrame = (m_activeMeta.frameCount > 0) ? (rawFrame % m_activeMeta.frameCount) : 0;
    }

    if (targetFrame == m_uploadedFrame && m_clipName == m_uploadedClip) {
        return;
    }

    bool grabbed = false;
    {
        QMutexLocker lk(&m_mtx);
        m_workerTargetFrame = targetFrame;

        // Scan ring buffer for targetFrame (or recover smoothly if clock jumped ahead of decode)
        auto bestIt = m_ring.end();
        for (auto it = m_ring.begin(); it != m_ring.end(); ++it) {
            if (it->clipName == m_clipName && it->index == targetFrame) {
                bestIt = it;
                break;
            }
        }

        if (bestIt != m_ring.end()) {
            m_pendingImage = std::move(bestIt->image);
            m_hasPendingImage = true;
            m_uploadedFrame = targetFrame;
            m_uploadedClip = m_clipName;
            m_ring.erase(m_ring.begin(), std::next(bestIt));
            grabbed = true;
        } else if (!m_ring.empty()) {
            // On very first frame of a newly activated clip, snap clock cleanly so intro never skips frames
            if (m_uploadedClip != m_clipName && m_ring.front().clipName == m_clipName && m_ring.front().index == 0) {
                m_pendingImage = std::move(m_ring.front().image);
                m_ring.pop_front();
                m_hasPendingImage = true;
                targetFrame = 0;
                m_uploadedFrame = 0;
                m_uploadedClip = m_clipName;
                m_elapsedOffsetSec = 0.0;
                m_clock.restart();
                grabbed = true;
            } else if (m_ring.back().clipName == m_clipName) {
                // If decode ring fell behind wall-clock (e.g. during window drag), grab latest & resync cleanly
                const int backIdx = m_ring.back().index;
                const bool behind = (backIdx < targetFrame) && ((targetFrame - backIdx) < (m_activeMeta.frameCount / 2));
                const bool wrappedBehind = (backIdx > targetFrame) && ((backIdx - targetFrame) > (m_activeMeta.frameCount / 2));
                if (behind || wrappedBehind) {
                    m_pendingImage = std::move(m_ring.back().image);
                    m_ring.clear();
                    m_hasPendingImage = true;
                    targetFrame = backIdx;
                    m_uploadedFrame = targetFrame;
                    m_uploadedClip = m_clipName;
                    m_workerTargetFrame = (m_activeMeta.frameCount > 0) ? ((targetFrame + 1) % m_activeMeta.frameCount) : 0;
                    grabbed = true;
                }
            } else if (static_cast<int>(m_ring.size()) >= kRingAheadCount) {
                // Flush unrelated stale frames so worker is never starved
                m_ring.clear();
            }
        }
        m_cv.wakeAll();
    }

    if (grabbed) {
        if (m_currentFrame != targetFrame) {
            m_currentFrame = targetFrame;
            emit currentFrameChanged();
        }
        update();
    }
}

void KotoneLoopPlayer::workerLoop() {
    while (!m_stopWorker.load()) {
        QString clipName;
        QString nextClip;
        int targetFrame = 0;
        uint64_t gen = 0;
        int queuedCount = 0;
        int lastQueuedIdx = -1;
        QString lastQueuedClip;

        {
            QMutexLocker lk(&m_mtx);
            while (!m_stopWorker.load()) {
                if (m_workerClip.isEmpty() || static_cast<int>(m_ring.size()) >= kRingAheadCount) {
                    m_cv.wait(&m_mtx, 30);
                } else {
                    break;
                }
            }
            if (m_stopWorker.load()) break;

            clipName = m_workerClip;
            nextClip = m_workerNextClip;
            targetFrame = m_workerTargetFrame;
            gen = m_workerGeneration;
            queuedCount = static_cast<int>(m_ring.size());
            if (!m_ring.empty()) {
                lastQueuedClip = m_ring.back().clipName;
                lastQueuedIdx = m_ring.back().index;
            }
        }

        const KotoneClipMeta meta = KotoneManifestStore::instance().clipMeta(clipName);
        if (!meta.valid || meta.frameCount <= 0) {
            QMutexLocker lk(&m_mtx);
            m_cv.wait(&m_mtx, 40);
            continue;
        }

        // Determine the exact next frame (and clip if crossing a oneshot handoff boundary!)
        QString decodeClip = clipName;
        int decodeIdx = targetFrame;

        if (queuedCount > 0) {
            if (lastQueuedClip == clipName) {
                if (meta.mode == QLatin1String("oneshot")) {
                    if (lastQueuedIdx + 1 < meta.frameCount) {
                        decodeIdx = lastQueuedIdx + 1;
                    } else if (!nextClip.isEmpty()) {
                        decodeClip = nextClip;
                        decodeIdx = 0;
                    } else {
                        // Oneshot tail already decoded; wait briefly
                        QMutexLocker lk(&m_mtx);
                        m_cv.wait(&m_mtx, 20);
                        continue;
                    }
                } else {
                    decodeIdx = (lastQueuedIdx + 1) % meta.frameCount;
                }
            } else if (!nextClip.isEmpty() && lastQueuedClip == nextClip) {
                const KotoneClipMeta nextMeta = KotoneManifestStore::instance().clipMeta(nextClip);
                if (!nextMeta.valid || nextMeta.frameCount <= 0) {
                    QMutexLocker lk(&m_mtx);
                    m_cv.wait(&m_mtx, 20);
                    continue;
                }
                decodeClip = nextClip;
                decodeIdx = (lastQueuedIdx + 1) % nextMeta.frameCount;
            }
        }

        auto rawVec = KotoneManifestStore::instance().getClipRawBytes(decodeClip);
        if (!rawVec || decodeIdx < 0 || decodeIdx >= rawVec->size()) {
            QMutexLocker lk(&m_mtx);
            m_cv.wait(&m_mtx, 25);
            continue;
        }

        const QByteArray &pngData = rawVec->at(decodeIdx);
        QImage img;
        if (!pngData.isEmpty()) {
            img.loadFromData(reinterpret_cast<const uchar *>(pngData.constData()), pngData.size(), "PNG");
            if (!img.isNull() && img.format() != QImage::Format_RGBA8888_Premultiplied) {
                img = img.convertToFormat(QImage::Format_RGBA8888_Premultiplied);
            }
        }

        if (img.isNull()) {
            QMutexLocker lk(&m_mtx);
            m_cv.wait(&m_mtx, 15);
            continue;
        }

        {
            QMutexLocker lk(&m_mtx);
            if (m_workerGeneration == gen || decodeClip == m_workerClip) {
                m_ring.push_back(DecodedFrame{decodeClip, decodeIdx, std::move(img)});
            }
        }
    }
}

QSGNode *KotoneLoopPlayer::updatePaintNode(QSGNode *oldNode, UpdatePaintNodeData *) {
    auto *node = static_cast<QSGSimpleTextureNode *>(oldNode);
    QImage uploadImg;
    bool needUpload = false;

    {
        QMutexLocker lk(&m_mtx);
        if (m_hasPendingImage && !m_pendingImage.isNull()) {
            uploadImg = m_pendingImage;
            m_hasPendingImage = false;
            needUpload = true;
        }
    }

    if (!node) {
        if (!needUpload) {
            return nullptr;
        }
        node = new QSGSimpleTextureNode();
        node->setOwnsTexture(true);
        node->setFiltering(QSGTexture::Linear);
    }

    if (needUpload && window()) {
        QSGTexture *tex = window()->createTextureFromImage(uploadImg, QQuickWindow::TextureHasAlphaChannel);
        if (tex) {
            node->setTexture(tex);
        }
    }

    if (!node->texture()) {
        return node;
    }

    const QSize texSize = node->texture()->textureSize();
    const QRectF bounds = boundingRect();
    if (texSize.isEmpty() || bounds.isEmpty()) {
        node->setRect(bounds);
        return node;
    }

    const qreal imgAspect = static_cast<qreal>(texSize.width()) / static_cast<qreal>(texSize.height());
    const qreal boxAspect = bounds.width() / bounds.height();
    QRectF dst = bounds;

    if (m_fillMode == PreserveAspectCrop) {
        if (imgAspect > boxAspect) {
            const qreal w = bounds.height() * imgAspect;
            dst = QRectF((bounds.width() - w) * 0.5, 0.0, w, bounds.height());
        } else {
            const qreal h = bounds.width() / imgAspect;
            dst = QRectF(0.0, (bounds.height() - h) * 0.5, bounds.width(), h);
        }
    } else {
        qreal drawW = bounds.width();
        qreal drawH = bounds.height();
        if (imgAspect > boxAspect) {
            drawH = bounds.width() / imgAspect;
        } else {
            drawW = bounds.height() * imgAspect;
        }

        qreal x = (bounds.width() - drawW) * 0.5;
        qreal y = (bounds.height() - drawH) * 0.5;
        if (m_fillMode == AlignBottomFit) {
            y = bounds.height() - drawH;
        } else if (m_fillMode == AlignTopFit) {
            y = 0.0;
        } else if (m_fillMode == AlignLeftFit) {
            x = 0.0;
            y = 0.0;
        } else if (m_fillMode == AlignRightBottomFit) {
            x = bounds.width() - drawW;
            y = bounds.height() - drawH;
        }
        dst = QRectF(x, y, drawW, drawH);
    }

    node->setRect(dst);
    return node;
}
