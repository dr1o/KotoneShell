#pragma once

#include <QCache>
#include <QImage>
#include <QMutex>
#include <QPointer>
#include <QQuickAsyncImageProvider>
#include <QSize>
#include <QString>
#include <QWaitCondition>
#include <atomic>
#include <deque>
#include <memory>
#include <thread>
#include <vector>

class ShellThumbResponse;

class ShellThumbProvider : public QQuickAsyncImageProvider {
public:
    explicit ShellThumbProvider(int workerThreads = 3);
    ~ShellThumbProvider() override;

    QQuickImageResponse *requestImageResponse(const QString &id, const QSize &requestedSize) override;
    void clearCache();

private:
    struct Job {
        QString cacheKey;
        QString mode; // "icon" | "grid" | "preview"
        QString filePath;
        QSize targetSize;
        QPointer<ShellThumbResponse> response;
    };

    void workerLoop();
    QImage loadThumbnail(const QString &mode, const QString &filePath, const QSize &targetSize);

    QMutex m_cacheMtx;
    QCache<QString, QImage> m_cache;

    QMutex m_queueMtx;
    QWaitCondition m_queueCv;
    std::deque<Job> m_queue;
    std::atomic<bool> m_stop{false};
    std::vector<std::thread> m_workers;
};
