#include "UniversalSearch.h"
#include "AppScanner.h"
#include "SettingsStore.h"

#include <QClipboard>
#include <QDateTime>
#include <QDesktopServices>
#include <QDir>
#include <QDirIterator>
#include <QFile>
#include <QFileInfo>
#include <QGuiApplication>
#include <QJSEngine>
#include <QJsonArray>
#include <QJsonDocument>
#include <QJsonObject>
#include <QProcess>
#include <QRegularExpression>
#include <QStandardPaths>
#include <QUrl>
#include <algorithm>
#include <cmath>
#include <thread>
#include <windows.h>
#include <shellapi.h>

UniversalSearch::UniversalSearch(AppScanner *scanner, WindowsIconProvider *icons, QObject *parent)
    : QObject(parent), m_scanner(scanner), m_icons(icons) {
    loadPins();
    loadUsage();
}

static QString evalSimpleMath(const QString &expr) {
    static const QRegularExpression re(QStringLiteral(R"(^[\d\s\+\-\*\/\%\(\)\.]+$)"));
    const QString s = expr.trimmed();
    if (s.isEmpty() || !re.match(s).hasMatch()) return {};
    if (!s.contains('+') && !s.contains('-') && !s.contains('*') && !s.contains('/') && !s.contains('%')) return {};
    QJSEngine js;
    const QJSValue v = js.evaluate(s);
    if (!v.isNumber()) return {};
    const double d = v.toNumber();
    if (!std::isfinite(d)) return {};
    if (std::abs(d - std::round(d)) < 1e-9) return QString::number(static_cast<qint64>(std::llround(d)));
    return QString::number(d, 'g', 10);
}

void UniversalSearch::loadPins() {
    m_pins.clear();
    QFile f(QDir(SettingsStore::rootDir()).filePath(QStringLiteral("pins.json")));
    if (!f.open(QIODevice::ReadOnly)) return;
    const QJsonDocument doc = QJsonDocument::fromJson(f.readAll());
    if (!doc.isArray()) return;
    for (const QJsonValue &v : doc.array()) {
        if (!v.isObject()) continue;
        QVariantMap m = v.toObject().toVariantMap();
        if (!m.value(QStringLiteral("id")).toString().isEmpty()) {
            m.insert(QStringLiteral("pinned"), true);
            m_pins.push_back(m);
        }
    }
}

void UniversalSearch::savePins() const {
    QJsonArray arr;
    for (const QVariant &v : m_pins) {
        arr.append(QJsonObject::fromVariantMap(v.toMap()));
    }
    QFile f(QDir(SettingsStore::rootDir()).filePath(QStringLiteral("pins.json")));
    if (f.open(QIODevice::WriteOnly | QIODevice::Truncate)) {
        f.write(QJsonDocument(arr).toJson(QJsonDocument::Indented));
    }
}

void UniversalSearch::loadUsage() {
    m_usage.clear();
    QFile f(QDir(SettingsStore::rootDir()).filePath(QStringLiteral("usage.json")));
    if (!f.open(QIODevice::ReadOnly)) return;
    const QJsonDocument doc = QJsonDocument::fromJson(f.readAll());
    if (!doc.isObject()) return;
    const QJsonObject obj = doc.object();
    for (auto it = obj.constBegin(); it != obj.constEnd(); ++it) {
        if (it.value().isObject()) {
            m_usage.insert(it.key(), it.value().toObject().toVariantMap());
        }
    }
}

void UniversalSearch::saveUsage() const {
    QJsonObject root;
    for (auto it = m_usage.constBegin(); it != m_usage.constEnd(); ++it) {
        root.insert(it.key(), QJsonObject::fromVariantMap(it.value()));
    }
    QFile f(QDir(SettingsStore::rootDir()).filePath(QStringLiteral("usage.json")));
    if (f.open(QIODevice::WriteOnly | QIODevice::Truncate)) {
        f.write(QJsonDocument(root).toJson(QJsonDocument::Indented));
    }
}

void UniversalSearch::recordUsage(const QString &itemId, const QVariantMap &meta) {
    if (itemId.isEmpty() || itemId.startsWith(QLatin1String("calc:")) || itemId.startsWith(QLatin1String("web:"))) {
        return;
    }
    QVariantMap entry = m_usage.value(itemId);
    const int count = entry.value(QStringLiteral("count"), 0).toInt() + 1;
    entry.insert(QStringLiteral("id"), itemId);
    entry.insert(QStringLiteral("count"), count);
    entry.insert(QStringLiteral("lastUsed"), QDateTime::currentSecsSinceEpoch());
    for (auto it = meta.constBegin(); it != meta.constEnd(); ++it) {
        if (!it.value().toString().isEmpty() || it.key() == QLatin1String("hasIcon")) {
            entry.insert(it.key(), it.value());
        }
    }
    m_usage.insert(itemId, entry);
    saveUsage();
    emit usageChanged();
}

bool UniversalSearch::isPinned(const QString &itemId) const {
    for (const QVariant &v : m_pins) {
        if (v.toMap().value(QStringLiteral("id")).toString() == itemId) return true;
    }
    return false;
}

int UniversalSearch::launchCount(const QString &itemId) const {
    return m_usage.value(itemId).value(QStringLiteral("count"), 0).toInt();
}

bool UniversalSearch::togglePin(const QVariantMap &item) {
    const QString id = item.value(QStringLiteral("id")).toString();
    if (id.isEmpty()) return false;
    for (int i = 0; i < m_pins.size(); ++i) {
        if (m_pins[i].toMap().value(QStringLiteral("id")).toString() == id) {
            m_pins.removeAt(i);
            savePins();
            emit pinsChanged();
            return false;
        }
    }
    QVariantMap copy = item;
    copy.insert(QStringLiteral("pinned"), true);
    m_pins.prepend(copy);
    savePins();
    emit pinsChanged();
    return true;
}

QVariantList UniversalSearch::settingsCatalog(const QString &query) const {
    struct SettingDef { const char *title; const char *desc; const char *target; const char *kw; };
    static constexpr SettingDef kSettings[] = {
        {"Display Settings", "Resolution, scale, refresh rate", "ms-settings:display", "display screen monitor hz"},
        {"Sound Settings", "Output, input, volume mixer", "ms-settings:sound", "sound audio speaker mic volume"},
        {"Bluetooth & Devices", "Pair headphones, mouse, controller", "ms-settings:bluetooth", "bluetooth devices mouse"},
        {"Wi-Fi & Network", "Wireless networks, ethernet, VPN", "ms-settings:network-wifi", "wifi network internet"},
        {"Windows Update", "Check for Windows 11 updates", "ms-settings:windowsupdate", "windows update patch"},
        {"Apps & Installed Apps", "Manage installed applications", "ms-settings:appsfeatures", "apps uninstall software"},
        {"Storage & Disk", "Disk usage & Storage Sense", "ms-settings:storagesense", "storage disk cleanup"},
        {"Power & Battery", "Sleep, battery saver, power mode", "ms-settings:powersleep", "power battery sleep"},
        {"Personalization", "Wallpapers, colors, themes", "ms-settings:personalization", "theme wallpaper colors"},
        {"System About & Specs", "PC specs & Windows build", "ms-settings:about", "about specs system"},
        {"Task Manager", "Windows Task Manager", "cmd:taskmgr.exe", "task manager processes"},
        {"Device Manager", "Hardware drivers & USB", "cmd:devmgmt.msc", "device manager drivers"},
        {"Registry Editor", "Windows Registry Editor", "cmd:regedit.exe", "registry regedit"},
        {"Services", "Windows background services", "cmd:services.msc", "services"},
        {"Control Panel", "Classic Windows Control Panel", "cmd:control.exe", "control panel"},
        {"File Explorer", "Open Windows File Explorer", "cmd:explorer.exe", "explorer files"},
    };
    QVariantList out;
    const QString q = query.trimmed();
    for (const auto &s : kSettings) {
        const QString t = QString::fromLatin1(s.title);
        const QString d = QString::fromLatin1(s.desc);
        if (q.isEmpty() || fuzzyScore(q, t, QString::fromLatin1(s.kw)) > 0) {
            const QString id = QStringLiteral("setting:") + QString::fromLatin1(s.target);
            const int cnt = launchCount(id);
            out.push_back(QVariantMap{
                {QStringLiteral("id"), id},
                {QStringLiteral("name"), t},
                {QStringLiteral("subtitle"), QStringLiteral("Windows Settings  ·  ") + d},
                {QStringLiteral("category"), QStringLiteral("SYS")},
                {QStringLiteral("badge"), cnt > 0 ? QStringLiteral("× %1").arg(cnt) : QStringLiteral("SYS")},
                {QStringLiteral("pinned"), isPinned(id)},
                {QStringLiteral("hasIcon"), QString()},
                {QStringLiteral("glyph"), QStringLiteral("\ue713")},
            });
        }
    }
    return out;
}

QVariantList UniversalSearch::recentFilesCatalog() {
    QVariantList out;
    struct Candidate { QFileInfo fi; qint64 mtime; };
    QVector<Candidate> files;

    const QStringList dirs = {
        QStandardPaths::writableLocation(QStandardPaths::DesktopLocation),
        QStandardPaths::writableLocation(QStandardPaths::DownloadLocation),
        QStandardPaths::writableLocation(QStandardPaths::DocumentsLocation),
    };

    for (const QString &dirPath : dirs) {
        if (dirPath.isEmpty()) continue;
        QDir d(dirPath);
        const QFileInfoList entries = d.entryInfoList(QDir::Files | QDir::Dirs | QDir::NoDotAndDotDot, QDir::Time);
        int taken = 0;
        for (const QFileInfo &fi : entries) {
            if (fi.fileName().startsWith('.')) continue;
            files.push_back({fi, fi.lastModified().toSecsSinceEpoch()});
            if (++taken >= 18) break;
        }
    }

    std::sort(files.begin(), files.end(), [](const Candidate &a, const Candidate &b) {
        return a.mtime > b.mtime;
    });

    const int lim = std::min<int>(static_cast<int>(files.size()), 42);
    for (int i = 0; i < lim; ++i) {
        const QFileInfo &fi = files[i].fi;
        const QString path = fi.absoluteFilePath();
        const QString key = QString::number(qHash(path), 16);
        m_filePaths.insert(key, path);
        const QString id = QStringLiteral("file:") + key;
        const bool isDir = fi.isDir();
        const QString ext = isDir ? QStringLiteral("DIR") : fi.suffix().toUpper().left(4);
        out.push_back(QVariantMap{
            {QStringLiteral("id"), id},
            {QStringLiteral("name"), fi.fileName()},
            {QStringLiteral("subtitle"), QDir::toNativeSeparators(fi.absolutePath())},
            {QStringLiteral("category"), isDir ? QStringLiteral("DIR") : QStringLiteral("FILE")},
            {QStringLiteral("badge"), ext.isEmpty() ? QStringLiteral("FILE") : ext},
            {QStringLiteral("pinned"), isPinned(id)},
            {QStringLiteral("hasIcon"), QString()},
            {QStringLiteral("glyph"), isDir ? QStringLiteral("\ue8b7") : QStringLiteral("\ue8a5")},
        });
    }
    return out;
}

QVariantList UniversalSearch::itemsForTab(int tabIndex) {
    // 0 = Pinned, 1 = Apps, 2 = Frequent, 3 = Files, 4 = Settings
    if (tabIndex == 0) {
        QVariantList out;
        for (const QVariant &v : m_pins) {
            QVariantMap m = v.toMap();
            const QString id = m.value(QStringLiteral("id")).toString();
            const int cnt = launchCount(id);
            m.insert(QStringLiteral("pinned"), true);
            m.insert(QStringLiteral("badge"), cnt > 0 ? QStringLiteral("× %1").arg(cnt) : QStringLiteral("PIN"));
            out.push_back(m);
        }
        return out;
    }

    if (tabIndex == 1) {
        QVariantList out;
        if (m_scanner) {
            const QVariantList hits = m_scanner->filterApps(QString());
            for (const QVariant &v : hits) {
                const QVariantMap a = v.toMap();
                const QString id = QStringLiteral("app:") + a.value(QStringLiteral("id")).toString();
                const int cnt = launchCount(id);
                out.push_back(QVariantMap{
                    {QStringLiteral("id"), id},
                    {QStringLiteral("name"), a.value(QStringLiteral("name"))},
                    {QStringLiteral("subtitle"), a.value(QStringLiteral("subtitle"))},
                    {QStringLiteral("category"), QStringLiteral("APP")},
                    {QStringLiteral("badge"), cnt > 0 ? QStringLiteral("× %1").arg(cnt) : QStringLiteral("APP")},
                    {QStringLiteral("pinned"), isPinned(id)},
                    {QStringLiteral("hasIcon"), a.value(QStringLiteral("hasIcon"))},
                    {QStringLiteral("iconId"), a.value(QStringLiteral("id"))},
                    {QStringLiteral("glyph"), QString()},
                });
            }
        }
        return out;
    }

    if (tabIndex == 2) {
        // Frequent: sort tracked items by launch count desc, then lastUsed desc
        QVector<QVariantMap> ranked;
        // Build lookup of current scanner apps so icons & names stay fresh
        QHash<QString, QVariantMap> appLookup;
        if (m_scanner) {
            for (const QVariant &v : m_scanner->filterApps(QString())) {
                const QVariantMap a = v.toMap();
                appLookup.insert(QStringLiteral("app:") + a.value(QStringLiteral("id")).toString(), a);
            }
        }
        for (auto it = m_usage.constBegin(); it != m_usage.constEnd(); ++it) {
            QVariantMap m = it.value();
            const QString id = it.key();
            if (appLookup.contains(id)) {
                const QVariantMap &a = appLookup[id];
                m.insert(QStringLiteral("name"), a.value(QStringLiteral("name")));
                m.insert(QStringLiteral("subtitle"), a.value(QStringLiteral("subtitle")));
                m.insert(QStringLiteral("hasIcon"), a.value(QStringLiteral("hasIcon")));
                m.insert(QStringLiteral("iconId"), a.value(QStringLiteral("id")));
                m.insert(QStringLiteral("category"), QStringLiteral("APP"));
            }
            if (m.value(QStringLiteral("name")).toString().isEmpty()) continue;
            const int cnt = m.value(QStringLiteral("count"), 1).toInt();
            m.insert(QStringLiteral("id"), id);
            m.insert(QStringLiteral("badge"), QStringLiteral("× %1").arg(cnt));
            m.insert(QStringLiteral("pinned"), isPinned(id));
            ranked.push_back(m);
        }
        std::sort(ranked.begin(), ranked.end(), [](const QVariantMap &a, const QVariantMap &b) {
            const int ca = a.value(QStringLiteral("count")).toInt();
            const int cb = b.value(QStringLiteral("count")).toInt();
            if (ca != cb) return ca > cb;
            return a.value(QStringLiteral("lastUsed")).toLongLong() > b.value(QStringLiteral("lastUsed")).toLongLong();
        });
        QVariantList out;
        for (const QVariantMap &m : ranked) out.push_back(m);
        return out;
    }

    if (tabIndex == 3) {
        return recentFilesCatalog();
    }

    return settingsCatalog(QString());
}

QVariantList UniversalSearch::searchInstant(const QString &query) {
    const QString q = query.trimmed();
    QVariantList results;

    // 0. Instant Terminal / Run Command (`> ...`)
    if (q.startsWith('>')) {
        const QString cmd = q.mid(1).trimmed();
        if (!cmd.isEmpty()) {
            results.push_back(QVariantMap{
                {QStringLiteral("id"), QStringLiteral("term:") + cmd},
                {QStringLiteral("name"), QStringLiteral("Run in Terminal: ") + cmd},
                {QStringLiteral("subtitle"), QStringLiteral("Execute inside Windows Terminal (PowerShell, stays open)")},
                {QStringLiteral("category"), QStringLiteral("CMD")},
                {QStringLiteral("badge"), QStringLiteral("CMD")},
                {QStringLiteral("pinned"), isPinned(QStringLiteral("term:") + cmd)},
                {QStringLiteral("hasIcon"), QString()},
                {QStringLiteral("glyph"), QStringLiteral("\ue756")},
            });
            results.push_back(QVariantMap{
                {QStringLiteral("id"), QStringLiteral("run:") + cmd},
                {QStringLiteral("name"), QStringLiteral("Run Directly: ") + cmd},
                {QStringLiteral("subtitle"), QStringLiteral("Execute directly like Windows Run (Win+R)")},
                {QStringLiteral("category"), QStringLiteral("RUN")},
                {QStringLiteral("badge"), QStringLiteral("RUN")},
                {QStringLiteral("pinned"), isPinned(QStringLiteral("run:") + cmd)},
                {QStringLiteral("hasIcon"), QString()},
                {QStringLiteral("glyph"), QStringLiteral("\ue768")},
            });
        } else {
            results.push_back(QVariantMap{
                {QStringLiteral("id"), QStringLiteral("term:")},
                {QStringLiteral("name"), QStringLiteral("Open Windows Terminal")},
                {QStringLiteral("subtitle"), QStringLiteral("Type any command after > (e.g. > ipconfig, > regedit)")},
                {QStringLiteral("category"), QStringLiteral("CMD")},
                {QStringLiteral("badge"), QStringLiteral("CMD")},
                {QStringLiteral("pinned"), false},
                {QStringLiteral("hasIcon"), QString()},
                {QStringLiteral("glyph"), QStringLiteral("\ue756")},
            });
        }
        return results;
    }

    // 1. Live Calculator
    const QString calc = evalSimpleMath(q);
    if (!calc.isEmpty()) {
        results.push_back(QVariantMap{
            {QStringLiteral("id"), QStringLiteral("calc:") + calc},
            {QStringLiteral("name"), QStringLiteral("= ") + calc},
            {QStringLiteral("subtitle"), QStringLiteral("Press Enter to copy result to clipboard")},
            {QStringLiteral("category"), QStringLiteral("CALC")},
            {QStringLiteral("badge"), QStringLiteral("CALC")},
            {QStringLiteral("pinned"), false},
            {QStringLiteral("hasIcon"), QString()},
            {QStringLiteral("glyph"), QStringLiteral("\ue8ef")},
        });
    }

    // 2. Direct URL
    static const QRegularExpression urlRe(QStringLiteral(R"(^(https?://\S+|([a-zA-Z0-9-]+\.)+(com|org|net|io|dev|gg|tv|jp|co|edu|gov)(/\S*)?)$)"),
                                          QRegularExpression::CaseInsensitiveOption);
    if (!q.isEmpty() && urlRe.match(q).hasMatch()) {
        const QString url = q.startsWith(QLatin1String("http"), Qt::CaseInsensitive) ? q : (QStringLiteral("https://") + q);
        results.push_back(QVariantMap{
            {QStringLiteral("id"), QStringLiteral("url:") + url},
            {QStringLiteral("name"), QStringLiteral("Open ") + q},
            {QStringLiteral("subtitle"), QStringLiteral("Open directly in default browser")},
            {QStringLiteral("category"), QStringLiteral("WEB")},
            {QStringLiteral("badge"), QStringLiteral("URL")},
            {QStringLiteral("pinned"), isPinned(QStringLiteral("url:") + url)},
            {QStringLiteral("hasIcon"), QString()},
            {QStringLiteral("glyph"), QStringLiteral("\ue774")},
        });
    }

    // 3. Installed Apps
    if (m_scanner) {
        const QVariantList hits = m_scanner->filterApps(q);
        const int lim = q.isEmpty() ? 60 : 18;
        for (int i = 0; i < hits.size() && i < lim; ++i) {
            const auto a = hits[i].toMap();
            const QString id = QStringLiteral("app:") + a.value(QStringLiteral("id")).toString();
            const int cnt = launchCount(id);
            results.push_back(QVariantMap{
                {QStringLiteral("id"), id},
                {QStringLiteral("name"), a.value(QStringLiteral("name"))},
                {QStringLiteral("subtitle"), a.value(QStringLiteral("subtitle"))},
                {QStringLiteral("category"), QStringLiteral("APP")},
                {QStringLiteral("badge"), cnt > 0 ? QStringLiteral("× %1").arg(cnt) : QStringLiteral("APP")},
                {QStringLiteral("pinned"), isPinned(id)},
                {QStringLiteral("hasIcon"), a.value(QStringLiteral("hasIcon"))},
                {QStringLiteral("iconId"), a.value(QStringLiteral("id"))},
                {QStringLiteral("glyph"), QString()},
            });
        }
    }

    // 4. Native Windows Settings & Utilities
    if (!q.isEmpty()) {
        const QVariantList sysHits = settingsCatalog(q);
        for (const QVariant &v : sysHits) results.push_back(v);

        // 5. Web fallback
        results.push_back(QVariantMap{
            {QStringLiteral("id"), QStringLiteral("web:") + q},
            {QStringLiteral("name"), QStringLiteral("Search the web for \"%1\"").arg(q)},
            {QStringLiteral("subtitle"), QStringLiteral("Open internet search in your default browser")},
            {QStringLiteral("category"), QStringLiteral("WEB")},
            {QStringLiteral("badge"), QStringLiteral("WEB")},
            {QStringLiteral("pinned"), false},
            {QStringLiteral("hasIcon"), QString()},
            {QStringLiteral("glyph"), QStringLiteral("\ue774")},
        });
    }
    return results;
}

void UniversalSearch::searchFilesAsync(const QString &query) {
    const QString q = query.trimmed();
    if (q.size() < 2) {
        emit fileResultsReady(q, {});
        return;
    }

    std::thread([this, q]() {
        QVariantList hits;
        QHash<QString, QString> foundPaths;
        const QStringList roots = {
            QStandardPaths::writableLocation(QStandardPaths::DesktopLocation),
            QStandardPaths::writableLocation(QStandardPaths::DownloadLocation),
            QStandardPaths::writableLocation(QStandardPaths::DocumentsLocation),
        };
        for (const QString &r : roots) {
            if (r.isEmpty() || hits.size() >= 14) continue;
            QDirIterator it(r, QDir::Files | QDir::Dirs | QDir::NoDotAndDotDot, QDirIterator::Subdirectories);
            int scanned = 0;
            while (it.hasNext() && hits.size() < 14 && scanned < 1200) {
                ++scanned;
                const QString p = it.next();
                const QFileInfo fi(p);
                const QString name = fi.fileName();
                if (name.contains(q, Qt::CaseInsensitive)) {
                    const QString key = QString::number(qHash(p), 16);
                    foundPaths.insert(key, p);
                    const bool isDir = fi.isDir();
                    const QString ext = isDir ? QStringLiteral("DIR") : fi.suffix().toUpper().left(4);
                    hits.push_back(QVariantMap{
                        {QStringLiteral("id"), QStringLiteral("file:") + key},
                        {QStringLiteral("name"), name},
                        {QStringLiteral("subtitle"), QDir::toNativeSeparators(fi.absolutePath())},
                        {QStringLiteral("category"), isDir ? QStringLiteral("DIR") : QStringLiteral("FILE")},
                        {QStringLiteral("badge"), ext.isEmpty() ? QStringLiteral("FILE") : ext},
                        {QStringLiteral("pinned"), false},
                        {QStringLiteral("hasIcon"), QString()},
                        {QStringLiteral("glyph"), isDir ? QStringLiteral("\ue8b7") : QStringLiteral("\ue8a5")},
                    });
                }
            }
        }

        QMetaObject::invokeMethod(this, [this, q, hits, foundPaths]() {
            for (auto it = foundPaths.constBegin(); it != foundPaths.constEnd(); ++it) {
                m_filePaths.insert(it.key(), it.value());
            }
            emit fileResultsReady(q, hits);
        }, Qt::QueuedConnection);
    }).detach();
}

bool UniversalSearch::execute(const QString &itemId, bool revealFolder) {
    const int sep = itemId.indexOf(':');
    if (sep <= 0) return false;
    const QString kind = itemId.left(sep);
    const QString payload = itemId.mid(sep + 1);

    if (kind == QLatin1String("app")) {
        const bool ok = m_scanner ? m_scanner->launch(payload) : false;
        if (ok) recordUsage(itemId, {{QStringLiteral("category"), QStringLiteral("APP")}, {QStringLiteral("iconId"), payload}});
        return ok;
    }
    if (kind == QLatin1String("calc")) {
        if (QClipboard *cb = QGuiApplication::clipboard()) cb->setText(payload);
        return true;
    }
    if (kind == QLatin1String("term")) {
        if (payload.isEmpty()) QProcess::startDetached(QStringLiteral("wt.exe"), {});
        else QProcess::startDetached(QStringLiteral("wt.exe"), {QStringLiteral("powershell"), QStringLiteral("-NoExit"), QStringLiteral("-Command"), payload});
        recordUsage(itemId, {{QStringLiteral("name"), QStringLiteral("> ") + payload}, {QStringLiteral("category"), QStringLiteral("CMD")}, {QStringLiteral("glyph"), QStringLiteral("\ue756")}});
        return true;
    }
    if (kind == QLatin1String("run")) {
        QProcess::startDetached(QStringLiteral("cmd.exe"), {QStringLiteral("/c"), QStringLiteral("start"), QString(), payload});
        return true;
    }
    if (kind == QLatin1String("setting")) {
        if (payload.startsWith(QLatin1String("cmd:"))) {
            QProcess::startDetached(QStringLiteral("cmd.exe"), {QStringLiteral("/c"), QStringLiteral("start"), QString(), payload.mid(4)});
        } else {
            const std::wstring w = payload.toStdWString();
            ShellExecuteW(nullptr, L"open", w.c_str(), nullptr, nullptr, SW_SHOWNORMAL);
        }
        recordUsage(itemId, {{QStringLiteral("name"), payload}, {QStringLiteral("category"), QStringLiteral("SYS")}, {QStringLiteral("glyph"), QStringLiteral("\ue713")}});
        return true;
    }
    if (kind == QLatin1String("url")) {
        recordUsage(itemId, {{QStringLiteral("name"), payload}, {QStringLiteral("category"), QStringLiteral("WEB")}, {QStringLiteral("glyph"), QStringLiteral("\ue774")}});
        return QDesktopServices::openUrl(QUrl(payload));
    }
    if (kind == QLatin1String("web")) {
        return QDesktopServices::openUrl(QUrl(QStringLiteral("https://www.google.com/search?q=") + QString::fromUtf8(QUrl::toPercentEncoding(payload))));
    }
    if (kind == QLatin1String("file")) {
        const QString p = m_filePaths.value(payload);
        if (p.isEmpty() || !QFileInfo::exists(p)) return false;
        const QFileInfo fi(p);
        recordUsage(itemId, {
            {QStringLiteral("name"), fi.fileName()},
            {QStringLiteral("subtitle"), QDir::toNativeSeparators(fi.absolutePath())},
            {QStringLiteral("category"), fi.isDir() ? QStringLiteral("DIR") : QStringLiteral("FILE")},
            {QStringLiteral("glyph"), fi.isDir() ? QStringLiteral("\ue8b7") : QStringLiteral("\ue8a5")}
        });
        if (revealFolder) QProcess::startDetached(QStringLiteral("explorer.exe"), {QStringLiteral("/select,%1").arg(p)});
        else ShellExecuteW(nullptr, L"open", QDir::toNativeSeparators(p).toStdWString().c_str(), nullptr, nullptr, SW_SHOWNORMAL);
        return true;
    }
    return false;
}
