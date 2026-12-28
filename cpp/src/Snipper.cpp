#include "Snipper.h"

#include <QClipboard>
#include <QCursor>
#include <QDateTime>
#include <QDebug>
#include <QDir>
#include <QGuiApplication>
#include <QPixmap>
#include <QScreen>
#include <QStandardPaths>
#include <cmath>

SnipImageProvider::SnipImageProvider() : QQuickImageProvider(QQuickImageProvider::Image) {}

void SnipImageProvider::setImage(const QImage &img) { m_image = img; }
void SnipImageProvider::clear() { m_image = QImage(); }

QImage SnipImageProvider::requestImage(const QString &, QSize *size, const QSize &) {
    if (m_image.isNull()) {
        QImage fb(1, 1, QImage::Format_ARGB32);
        fb.fill(0);
        if (size) *size = fb.size();
        return fb;
    }
    if (size) *size = m_image.size();
    return m_image;
}

SnipBackend::SnipBackend(SnipImageProvider *provider, QObject *parent)
    : QObject(parent), m_provider(provider) {}

void SnipBackend::captureScreen() {
    QScreen *scr = QGuiApplication::screenAt(QCursor::pos());
    if (!scr) scr = QGuiApplication::primaryScreen();
    if (!scr || !m_provider) return;

    const QRect geo = scr->geometry();
    m_screenX = geo.x();
    m_screenY = geo.y();
    m_screenW = geo.width();
    m_screenH = geo.height();
    m_dpr = scr->devicePixelRatio() > 0 ? scr->devicePixelRatio() : 1.0;

    QPixmap pm = scr->grabWindow(0);
    m_provider->setImage(pm.toImage());
    ++m_seq;
    emit captureReady();
}

void SnipBackend::commitRegion(int x, int y, int w, int h) {
    if (!m_provider || m_provider->image().isNull() || w < 4 || h < 4) {
        releaseBuffer();
        return;
    }
    const QImage &img = m_provider->image();
    const int px = qMax(0, static_cast<int>(std::lround(x * m_dpr)));
    const int py = qMax(0, static_cast<int>(std::lround(y * m_dpr)));
    const int pw = qBound(1, static_cast<int>(std::lround(w * m_dpr)), img.width() - px);
    const int ph = qBound(1, static_cast<int>(std::lround(h * m_dpr)), img.height() - py);
    finalizeImage(img.copy(px, py, pw, ph));
}

void SnipBackend::commitFullScreen() {
    if (!m_provider || m_provider->image().isNull()) {
        releaseBuffer();
        return;
    }
    finalizeImage(m_provider->image().copy());
}

void SnipBackend::finalizeImage(const QImage &cropped) {
    if (QClipboard *cb = QGuiApplication::clipboard()) {
        cb->setImage(cropped);
    }
    QString pics = QStandardPaths::writableLocation(QStandardPaths::PicturesLocation);
    if (pics.isEmpty()) pics = QDir::homePath() + QStringLiteral("/Pictures");
    QDir outDir(pics + QStringLiteral("/Screenshots"));
    outDir.mkpath(QStringLiteral("."));
    const QString fname = QDateTime::currentDateTime().toString(QStringLiteral("'KotoneSnip_'yyyyMMdd_HHmmss'.png'"));
    const QString fullPath = outDir.filePath(fname);
    cropped.save(fullPath, "PNG");
    qInfo() << "P3R Snip copied & saved ->" << fullPath;
    releaseBuffer();
    emit snipSaved(fullPath);
}

void SnipBackend::releaseBuffer() {
    if (m_provider) m_provider->clear();
}
