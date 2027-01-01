#pragma once

#include <QImage>
#include <QObject>
#include <QQuickImageProvider>
#include <QString>

class SnipImageProvider : public QQuickImageProvider {
public:
    SnipImageProvider();
    void setImage(const QImage &img);
    void clear();
    const QImage &image() const { return m_image; }
    QImage requestImage(const QString &id, QSize *size, const QSize &requestedSize) override;

private:
    QImage m_image;
};

class SnipBackend : public QObject {
    Q_OBJECT
    Q_PROPERTY(int captureSeq READ captureSeq NOTIFY captureReady)
    Q_PROPERTY(int screenX READ screenX NOTIFY captureReady)
    Q_PROPERTY(int screenY READ screenY NOTIFY captureReady)
    Q_PROPERTY(int screenW READ screenW NOTIFY captureReady)
    Q_PROPERTY(int screenH READ screenH NOTIFY captureReady)
public:
    explicit SnipBackend(SnipImageProvider *provider, QObject *parent = nullptr);

    int captureSeq() const { return m_seq; }
    int screenX() const { return m_screenX; }
    int screenY() const { return m_screenY; }
    int screenW() const { return m_screenW; }
    int screenH() const { return m_screenH; }

    Q_INVOKABLE void captureScreen();
    Q_INVOKABLE void commitRegion(int x, int y, int w, int h);
    Q_INVOKABLE void commitFullScreen();
    Q_INVOKABLE QString captureRegionBase64(int x, int y, int w, int h);
    Q_INVOKABLE QString captureFullScreenBase64();
    Q_INVOKABLE void releaseBuffer();

signals:
    void captureReady();
    void snipSaved(const QString &path);

private:
    void finalizeImage(const QImage &cropped);
    QString encodeBase64Png(const QImage &src) const;

    SnipImageProvider *m_provider = nullptr;
    int m_seq = 0;
    qreal m_dpr = 1.0;
    int m_screenX = 0;
    int m_screenY = 0;
    int m_screenW = 1920;
    int m_screenH = 1080;
};
