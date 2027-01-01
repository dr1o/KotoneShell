#include "ShellThumbProvider.h"

#include <QColor>
#include <QFileInfo>
#include <QImageReader>
#include <QMetaObject>
#include <QMutexLocker>
#include <QPainter>
#include <QPointer>
#include <QUrl>
#include <algorithm>
#include <windows.h>
#include <objbase.h>
#include <shobjidl.h>

class ShellThumbResponse : public QQuickImageResponse {
    Q_OBJECT
public:
    ShellThumbResponse() = default;

    QQuickTextureFactory *textureFactory() const override {
        return m_image.isNull() ? nullptr : QQuickTextureFactory::textureFactoryForImage(m_image);
    }

    QString errorString() const override { return m_error; }

    void deliver(QImage img, const QString &err = QString()) {
        m_image = std::move(img);
        m_error = err;
        emit finished();
    }

    void cancel() override {
        m_cancelled.store(true);
    }

    bool isCancelled() const { return m_cancelled.load(); }

private:
    QImage m_image;
    QString m_error;
    std::atomic<bool> m_cancelled{false};
};

namespace {

bool isDirectQtImageExt(const QString &ext) {
    return ext == QLatin1String("png") || ext == QLatin1String("jpg") ||
           ext == QLatin1String("jpeg") || ext == QLatin1String("bmp") ||
           ext == QLatin1String("gif") || ext == QLatin1String("ico");
}

QImage hbitmapToQImage(HBITMAP hbmp) {
    if (!hbmp) return {};
    BITMAP bm{};
    if (!GetObjectW(hbmp, sizeof(bm), &bm) || bm.bmWidth <= 0 || bm.bmHeight <= 0) {
        return {};
    }

    BITMAPINFO bmi{};
    bmi.bmiHeader.biSize = sizeof(BITMAPINFOHEADER);
    bmi.bmiHeader.biWidth = bm.bmWidth;
    bmi.bmiHeader.biHeight = -bm.bmHeight; // Top-down DIB
    bmi.bmiHeader.biPlanes = 1;
    bmi.bmiHeader.biBitCount = 32;
    bmi.bmiHeader.biCompression = BI_RGB;

    QImage img(bm.bmWidth, bm.bmHeight, QImage::Format_ARGB32);
    HDC hdc = GetDC(nullptr);
    const int got = GetDIBits(hdc, hbmp, 0, bm.bmHeight, img.bits(), &bmi, DIB_RGB_COLORS);
    ReleaseDC(nullptr, hdc);
    if (got == 0) return {};

    // Check if alpha channel is all zero (legacy Win32 icons/thumbnails sometimes omit alpha)
    bool anyAlpha = false;
    const auto *px = reinterpret_cast<const QRgb *>(img.constBits());
    const int total = img.width() * img.height();
    for (int i = 0; i < total; ++i) {
        if (qAlpha(px[i]) != 0) {
            anyAlpha = true;
            break;
        }
    }
    if (!anyAlpha) {
        auto *out = reinterpret_cast<QRgb *>(img.bits());
        for (int i = 0; i < total; ++i) {
            out[i] |= 0xFF000000u;
        }
    }
    return img;
}

QImage extractWinShellImage(const QString &filePath, int edgeSize, bool iconOnly) {
    IShellItemImageFactory *factory = nullptr;
    HRESULT hr = SHCreateItemFromParsingName(
        reinterpret_cast<const wchar_t *>(filePath.utf16()),
        nullptr,
        IID_PPV_ARGS(&factory));
    if (FAILED(hr) || !factory) {
        return {};
    }

    SIZE sz{edgeSize, edgeSize};
    HBITMAP hbmp = nullptr;
    const int flags = iconOnly
        ? (SIIGBF_ICONONLY | SIIGBF_BIGGERSIZEOK)
        : (SIIGBF_RESIZETOFIT | SIIGBF_BIGGERSIZEOK);

    hr = factory->GetImage(sz, flags, &hbmp);
    if ((FAILED(hr) || !hbmp) && !iconOnly) {
        // Fallback to icon-only if no thumbnail handler exists for this extension
        hr = factory->GetImage(sz, SIIGBF_ICONONLY | SIIGBF_BIGGERSIZEOK, &hbmp);
    }
    factory->Release();

    if (FAILED(hr) || !hbmp) return {};
    QImage img = hbitmapToQImage(hbmp);
    DeleteObject(hbmp);
    return img;
}

QImage makeFallbackGlyph(const QString &filePath, int edgeSize) {
    const int s = std::clamp(edgeSize, 32, 128);
    QImage img(s, s, QImage::Format_ARGB32_Premultiplied);
    img.fill(Qt::transparent);
    QPainter p(&img);
    p.setRenderHint(QPainter::Antialiasing, true);
    p.setPen(Qt::NoPen);
    const QFileInfo fi(filePath);
    p.setBrush(fi.isDir() ? QColor(QStringLiteral("#FF4D88")) : QColor(QStringLiteral("#3A1A2E")));
    p.drawRect(s / 6, s / 6, (s * 2) / 3, (s * 2) / 3);
    p.end();
    return img;
}

} // namespace

ShellThumbProvider::ShellThumbProvider(int workerThreads) {
    // 48 MB RAM cap (cost measured in KB)
    m_cache.setMaxCost(48 * 1024);

    const int n = std::clamp(workerThreads, 1, 6);
    m_workers.reserve(n);
    for (int i = 0; i < n; ++i) {
        m_workers.emplace_back(&ShellThumbProvider::workerLoop, this);
    }
}

ShellThumbProvider::~ShellThumbProvider() {
    m_stop.store(true);
    {
        QMutexLocker lk(&m_queueMtx);
        m_queue.clear();
        m_queueCv.wakeAll();
    }
    for (auto &t : m_workers) {
        if (t.joinable()) t.join();
    }
}

void ShellThumbProvider::clearCache() {
    QMutexLocker lk(&m_cacheMtx);
    m_cache.clear();
}

QQuickImageResponse *ShellThumbProvider::requestImageResponse(const QString &id, const QSize &requestedSize) {
    auto *resp = new ShellThumbResponse();

    // Format: "<mode>/<percent-encoded-path>" (optional ?t=... cache buster stripped)
    QString cleanId = id;
    const int qIdx = cleanId.indexOf(QLatin1Char('?'));
    if (qIdx >= 0) cleanId = cleanId.left(qIdx);

    const int slash = cleanId.indexOf(QLatin1Char('/'));
    if (slash <= 0 || slash + 1 >= cleanId.size()) {
        QMetaObject::invokeMethod(resp, [resp]() {
            resp->deliver(QImage(), QStringLiteral("Invalid thumb id"));
        }, Qt::QueuedConnection);
        return resp;
    }

    const QString mode = cleanId.left(slash);
    const QString encodedPath = cleanId.mid(slash + 1);
    const QString filePath = QUrl::fromPercentEncoding(encodedPath.toUtf8());

    int edge = 128;
    if (mode == QLatin1String("icon")) edge = 36;
    else if (mode == QLatin1String("grid")) edge = 200;
    else if (mode == QLatin1String("preview")) edge = 640;

    if (requestedSize.isValid() && (requestedSize.width() > 0 || requestedSize.height() > 0)) {
        edge = std::clamp(std::max(requestedSize.width(), requestedSize.height()), 24, 960);
    }

    const QString cacheKey = QStringLiteral("%1|%2|%3").arg(mode).arg(edge).arg(filePath.toLower());
    {
        QMutexLocker lk(&m_cacheMtx);
        if (const QImage *cached = m_cache.object(cacheKey)) {
            QImage hit = *cached;
            QMetaObject::invokeMethod(resp, [resp, hit = std::move(hit)]() mutable {
                resp->deliver(std::move(hit));
            }, Qt::QueuedConnection);
            return resp;
        }
    }

    {
        QMutexLocker lk(&m_queueMtx);
        // Keep queue snappy during rapid scrolling (drop oldest stale jobs if > 160 pending)
        while (m_queue.size() > 160) {
            auto old = std::move(m_queue.front());
            m_queue.pop_front();
            if (old.response) {
                QMetaObject::invokeMethod(old.response, [r = old.response]() {
                    if (r) r->deliver(QImage());
                }, Qt::QueuedConnection);
            }
        }
        // Preview jobs jump straight to the front so the right tilted frame updates instantaneously!
        Job job{cacheKey, mode, filePath, QSize(edge, edge), resp};
        if (mode == QLatin1String("preview")) {
            m_queue.push_front(std::move(job));
        } else {
            m_queue.push_back(std::move(job));
        }
        m_queueCv.wakeOne();
    }

    return resp;
}

void ShellThumbProvider::workerLoop() {
    CoInitializeEx(nullptr, COINIT_APARTMENTTHREADED | COINIT_DISABLE_OLE1DDE);

    while (!m_stop.load()) {
        Job job;
        {
            QMutexLocker lk(&m_queueMtx);
            while (!m_stop.load() && m_queue.empty()) {
                m_queueCv.wait(&m_queueMtx, 80);
            }
            if (m_stop.load()) break;
            job = std::move(m_queue.front());
            m_queue.pop_front();
        }

        if (!job.response || job.response->isCancelled()) {
            continue;
        }

        QImage img = loadThumbnail(job.mode, job.filePath, job.targetSize);
        if (img.isNull()) {
            img = makeFallbackGlyph(job.filePath, job.targetSize.width());
        }

        if (!img.isNull()) {
            const int costKb = std::max(1, static_cast<int>(img.sizeInBytes() / 1024));
            QMutexLocker lk(&m_cacheMtx);
            m_cache.insert(job.cacheKey, new QImage(img), costKb);
        }

        if (job.response && !job.response->isCancelled()) {
            QMetaObject::invokeMethod(job.response, [r = job.response, img = std::move(img)]() mutable {
                if (r) r->deliver(std::move(img));
            }, Qt::QueuedConnection);
        }
    }

    CoUninitialize();
}

QImage ShellThumbProvider::loadThumbnail(const QString &mode, const QString &filePath, const QSize &targetSize) {
    const int edge = std::max(32, targetSize.width());
    const bool iconOnly = (mode == QLatin1String("icon"));

    if (!iconOnly) {
        const int dot = filePath.lastIndexOf(QLatin1Char('.'));
        const QString ext = (dot > 0) ? filePath.mid(dot + 1).toLower() : QString();
        if (isDirectQtImageExt(ext)) {
            QImageReader reader(filePath);
            reader.setAutoTransform(true);
            const QSize orig = reader.size();
            if (orig.isValid() && orig.width() > 0 && orig.height() > 0) {
                if (orig.width() > edge || orig.height() > edge) {
                    reader.setScaledSize(orig.scaled(edge, edge, Qt::KeepAspectRatio));
                }
            }
            QImage img = reader.read();
            if (!img.isNull()) {
                return img;
            }
        }
    }

    return extractWinShellImage(filePath, edge, iconOnly);
}

#include "ShellThumbProvider.moc"
