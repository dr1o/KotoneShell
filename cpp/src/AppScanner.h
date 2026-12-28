#pragma once

#include <QHash>
#include <QImage>
#include <QMutex>
#include <QObject>
#include <QQuickImageProvider>
#include <QString>
#include <QVariantList>

class WindowsIconProvider : public QQuickImageProvider {
public:
    WindowsIconProvider();
    void registerPath(const QString &id, const QString &filePath);
    void registerImage(const QString &id, const QImage &img);
    void trimCache(int maxItems = 48);
    QImage requestImage(const QString &id, QSize *size, const QSize &requestedSize) override;

private:
    QImage extractShellIcon(const QString &path) const;

    mutable QMutex m_mtx;
    QHash<QString, QString> m_paths;
    QHash<QString, QImage> m_cache;
};

int fuzzyScore(const QString &query, const QString &name, const QString &subtitle = QString());

class AppScanner : public QObject {
    Q_OBJECT
    Q_PROPERTY(QVariantList apps READ apps NOTIFY appsChanged)
public:
    explicit AppScanner(WindowsIconProvider *icons, QObject *parent = nullptr);

    QVariantList apps() const { return m_apps; }
    Q_INVOKABLE void refresh();
    Q_INVOKABLE QVariantList filterApps(const QString &query) const;
    Q_INVOKABLE bool launch(const QString &appId);

signals:
    void appsChanged();

private:
    void scanWorker();

    WindowsIconProvider *m_icons = nullptr;
    QVariantList m_apps;
    QHash<QString, QString> m_targets;
};
