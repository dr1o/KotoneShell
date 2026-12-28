#include "AppScanner.h"

#include <QCryptographicHash>
#include <QDir>
#include <QDirIterator>
#include <QFileInfo>
#include <QProcess>
#include <QSet>
#include <QStandardPaths>
#include <algorithm>
#include <thread>
#include <windows.h>
#include <objbase.h>
#include <shellapi.h>

WindowsIconProvider::WindowsIconProvider() : QQuickImageProvider(QQuickImageProvider::Image) {}

void WindowsIconProvider::registerPath(const QString &id, const QString &filePath) {
    QMutexLocker lk(&m_mtx);
    m_paths.insert(id, filePath);
}

void WindowsIconProvider::registerImage(const QString &id, const QImage &img) {
    QMutexLocker lk(&m_mtx);
    m_cache.insert(id, img);
}

void WindowsIconProvider::trimCache(int maxItems) {
    QMutexLocker lk(&m_mtx);
    if (m_cache.size() > maxItems) m_cache.clear();
}

QImage WindowsIconProvider::extractShellIcon(const QString &path) const {
    const HRESULT coHr = CoInitializeEx(nullptr, COINIT_APARTMENTTHREADED);
    SHFILEINFOW sfi{};
    const std::wstring wp = QDir::toNativeSeparators(path).toStdWString();
    QImage out;
    if (SHGetFileInfoW(wp.c_str(), 0, &sfi, sizeof(sfi), SHGFI_ICON | SHGFI_LARGEICON) && sfi.hIcon) {
        out = QImage::fromHICON(sfi.hIcon);
        DestroyIcon(sfi.hIcon);
    }
    if (SUCCEEDED(coHr)) CoUninitialize();
    return out;
}

QImage WindowsIconProvider::requestImage(const QString &id, QSize *size, const QSize &) {
    const QString key = id.section('?', 0, 0);
    QString path;
    {
        QMutexLocker lk(&m_mtx);
        if (m_cache.contains(key)) {
            const QImage &img = m_cache[key];
            if (size) *size = img.size();
            return img;
        }
        path = m_paths.value(key);
    }
    QImage img = path.isEmpty() ? QImage() : extractShellIcon(path);
    if (img.isNull()) {
        img = QImage(32, 32, QImage::Format_ARGB32);
        img.fill(0);
    } else {
        QMutexLocker lk(&m_mtx);
        m_cache.insert(key, img);
    }
    if (size) *size = img.size();
    return img;
}

int fuzzyScore(const QString &query, const QString &name, const QString &subtitle) {
    const QString q = query.trimmed().toLower();
    if (q.isEmpty()) return 1;
    const QString n = name.toLower();
    if (n == q) return 1000;
    if (n.startsWith(q)) return 800 - n.size();
    const int idx = n.indexOf(q);
    if (idx >= 0) return 500 - idx * 3 - n.size();
    const QString s = subtitle.toLower();
    if (!s.isEmpty() && s.contains(q)) return 250;
    // Subsequence match
    int qi = 0;
    for (int i = 0; i < n.size() && qi < q.size(); ++i) {
        if (n[i] == q[qi]) ++qi;
    }
    if (qi == q.size()) return 120 - n.size();
    return 0;
}

AppScanner::AppScanner(WindowsIconProvider *icons, QObject *parent)
    : QObject(parent), m_icons(icons) {
    refresh();
}

void AppScanner::refresh() {
    std::thread(&AppScanner::scanWorker, this).detach();
}

void AppScanner::scanWorker() {
    const QStringList roots = {
        QDir::homePath() + QStringLiteral("/AppData/Roaming/Microsoft/Windows/Start Menu/Programs"),
        QStringLiteral("C:/ProgramData/Microsoft/Windows/Start Menu/Programs"),
    };

    QVariantList found;
    QHash<QString, QString> targets;
    QSet<QString> seenNames;

    for (const QString &root : roots) {
        if (!QDir(root).exists()) continue;
        QDirIterator it(root, {QStringLiteral("*.lnk")}, QDir::Files, QDirIterator::Subdirectories);
        while (it.hasNext()) {
            const QString lnk = it.next();
            const QFileInfo fi(lnk);
            const QString name = fi.completeBaseName().trimmed();
            const QString low = name.toLower();
            if (name.isEmpty() || low.contains(QLatin1String("uninstall")) ||
                low.contains(QLatin1String("readme")) || low.contains(QLatin1String("help")) ||
                seenNames.contains(low)) {
                continue;
            }
            seenNames.insert(low);
            const QString id = QStringLiteral("app_") + QString::fromLatin1(
                QCryptographicHash::hash(lnk.toLower().toUtf8(), QCryptographicHash::Md5).toHex().left(12));
            if (m_icons) m_icons->registerPath(id, lnk);
            targets.insert(id, lnk);
            found.push_back(QVariantMap{
                {QStringLiteral("id"), id},
                {QStringLiteral("name"), name},
                {QStringLiteral("subtitle"), fi.dir().dirName()},
                {QStringLiteral("hasIcon"), QStringLiteral("1")},
            });
        }
    }

    std::sort(found.begin(), found.end(), [](const QVariant &a, const QVariant &b) {
        return a.toMap().value(QStringLiteral("name")).toString().toLower() <
               b.toMap().value(QStringLiteral("name")).toString().toLower();
    });

    QMetaObject::invokeMethod(this, [this, found, targets]() {
        m_apps = found;
        m_targets = targets;
        emit appsChanged();
    }, Qt::QueuedConnection);
}

QVariantList AppScanner::filterApps(const QString &query) const {
    const QString q = query.trimmed();
    if (q.isEmpty()) return m_apps;
    struct Scored { int sc; QVariant item; };
    std::vector<Scored> list;
    for (const QVariant &v : m_apps) {
        const auto m = v.toMap();
        const int sc = fuzzyScore(q, m.value(QStringLiteral("name")).toString(), m.value(QStringLiteral("subtitle")).toString());
        if (sc > 0) list.push_back({sc, v});
    }
    std::sort(list.begin(), list.end(), [](const Scored &a, const Scored &b) { return a.sc > b.sc; });
    QVariantList out;
    for (const auto &s : list) out.push_back(s.item);
    return out;
}

bool AppScanner::launch(const QString &appId) {
    const QString target = m_targets.value(appId);
    if (target.isEmpty()) return false;
    const std::wstring wp = QDir::toNativeSeparators(target).toStdWString();
    HINSTANCE r = ShellExecuteW(nullptr, L"open", wp.c_str(), nullptr, nullptr, SW_SHOWNORMAL);
    return reinterpret_cast<intptr_t>(r) > 32;
}
