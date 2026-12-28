#include "UniversalSearch.h"
#include "AppScanner.h"

#include <QClipboard>
#include <QDesktopServices>
#include <QDir>
#include <QFileInfo>
#include <QGuiApplication>
#include <QJSEngine>
#include <QProcess>
#include <QRegularExpression>
#include <QUrl>
#include <algorithm>
#include <windows.h>
#include <shellapi.h>

UniversalSearch::UniversalSearch(AppScanner *scanner, WindowsIconProvider *icons, QObject *parent)
    : QObject(parent), m_scanner(scanner), m_icons(icons) {}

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
                {QStringLiteral("hasIcon"), QString()},
                {QStringLiteral("glyph"), QStringLiteral("\ue756")},
            });
            results.push_back(QVariantMap{
                {QStringLiteral("id"), QStringLiteral("run:") + cmd},
                {QStringLiteral("name"), QStringLiteral("Run Directly: ") + cmd},
                {QStringLiteral("subtitle"), QStringLiteral("Execute directly like Windows Run (Win+R)")},
                {QStringLiteral("category"), QStringLiteral("RUN")},
                {QStringLiteral("hasIcon"), QString()},
                {QStringLiteral("glyph"), QStringLiteral("\ue768")},
            });
        } else {
            results.push_back(QVariantMap{
                {QStringLiteral("id"), QStringLiteral("term:")},
                {QStringLiteral("name"), QStringLiteral("Open Windows Terminal")},
                {QStringLiteral("subtitle"), QStringLiteral("Type any command after > (e.g. > ipconfig, > regedit)")},
                {QStringLiteral("category"), QStringLiteral("CMD")},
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
            {QStringLiteral("hasIcon"), QString()},
            {QStringLiteral("glyph"), QStringLiteral("\ue774")},
        });
    }

    // 3. Installed Apps
    if (m_scanner) {
        const QVariantList hits = m_scanner->filterApps(q);
        const int lim = q.isEmpty() ? 60 : 16;
        for (int i = 0; i < hits.size() && i < lim; ++i) {
            const auto a = hits[i].toMap();
            results.push_back(QVariantMap{
                {QStringLiteral("id"), QStringLiteral("app:") + a.value(QStringLiteral("id")).toString()},
                {QStringLiteral("name"), a.value(QStringLiteral("name"))},
                {QStringLiteral("subtitle"), a.value(QStringLiteral("subtitle"))},
                {QStringLiteral("category"), QStringLiteral("APP")},
                {QStringLiteral("hasIcon"), a.value(QStringLiteral("hasIcon"))},
                {QStringLiteral("iconId"), a.value(QStringLiteral("id"))},
                {QStringLiteral("glyph"), QString()},
            });
        }
    }

    // 4. Native Windows Settings & Utilities
    if (!q.isEmpty()) {
        struct SettingDef { const char *title; const char *desc; const char *target; const char *kw; };
        static constexpr SettingDef kSettings[] = {
            {"Display Settings", "Resolution, scale, refresh rate", "ms-settings:display", "display screen monitor hz"},
            {"Sound Settings", "Output, input, volume mixer", "ms-settings:sound", "sound audio speaker mic volume"},
            {"Bluetooth & Devices", "Pair headphones, mouse, controller", "ms-settings:bluetooth", "bluetooth devices mouse"},
            {"Wi-Fi & Network", "Wireless networks, ethernet, VPN", "ms-settings:network-wifi", "wifi network internet"},
            {"Windows Update", "Check for Windows 11 updates", "ms-settings:windowsupdate", "windows update patch"},
            {"Apps & Installed Apps", "Manage installed applications", "ms-settings:appsfeatures", "apps uninstall software"},
            {"Storage & Disk", "Disk usage & Storage Sense", "ms-settings:storagesense", "storage disk cleanup"},
            {"System About & Specs", "PC specs & Windows build", "ms-settings:about", "about specs system"},
            {"Task Manager", "Windows Task Manager", "cmd:taskmgr.exe", "task manager processes"},
            {"Device Manager", "Hardware drivers & USB", "cmd:devmgmt.msc", "device manager drivers"},
            {"Registry Editor", "Windows Registry Editor", "cmd:regedit.exe", "registry regedit"},
            {"Services", "Windows background services", "cmd:services.msc", "services"},
            {"File Explorer", "Open Windows File Explorer", "cmd:explorer.exe", "explorer files"},
        };
        for (const auto &s : kSettings) {
            const QString t = QString::fromLatin1(s.title);
            const QString d = QString::fromLatin1(s.desc);
            if (fuzzyScore(q, t, QString::fromLatin1(s.kw)) > 0) {
                results.push_back(QVariantMap{
                    {QStringLiteral("id"), QStringLiteral("setting:") + QString::fromLatin1(s.target)},
                    {QStringLiteral("name"), t},
                    {QStringLiteral("subtitle"), QStringLiteral("Windows Settings  •  ") + d},
                    {QStringLiteral("category"), QStringLiteral("SYS")},
                    {QStringLiteral("hasIcon"), QString()},
                    {QStringLiteral("glyph"), QStringLiteral("\ue713")},
                });
            }
        }

        // 5. Web fallback
        results.push_back(QVariantMap{
            {QStringLiteral("id"), QStringLiteral("web:") + q},
            {QStringLiteral("name"), QStringLiteral("Search the web for \"%1\"").arg(q)},
            {QStringLiteral("subtitle"), QStringLiteral("Open internet search in your default browser")},
            {QStringLiteral("category"), QStringLiteral("WEB")},
            {QStringLiteral("hasIcon"), QString()},
            {QStringLiteral("glyph"), QStringLiteral("\ue774")},
        });
    }
    return results;
}

void UniversalSearch::searchFilesAsync(const QString &query) {
    // Emit empty for short queries (full SYSTEMINDEX OLEDB query can be expanded cleanly in Phase B)
    emit fileResultsReady(query.trimmed(), {});
}

bool UniversalSearch::execute(const QString &itemId, bool revealFolder) {
    const int sep = itemId.indexOf(':');
    if (sep <= 0) return false;
    const QString kind = itemId.left(sep);
    const QString payload = itemId.mid(sep + 1);

    if (kind == QLatin1String("app")) return m_scanner ? m_scanner->launch(payload) : false;
    if (kind == QLatin1String("calc")) {
        if (QClipboard *cb = QGuiApplication::clipboard()) cb->setText(payload);
        return true;
    }
    if (kind == QLatin1String("term")) {
        if (payload.isEmpty()) QProcess::startDetached(QStringLiteral("wt.exe"), {});
        else QProcess::startDetached(QStringLiteral("wt.exe"), {QStringLiteral("powershell"), QStringLiteral("-NoExit"), QStringLiteral("-Command"), payload});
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
        return true;
    }
    if (kind == QLatin1String("url")) return QDesktopServices::openUrl(QUrl(payload));
    if (kind == QLatin1String("web")) {
        return QDesktopServices::openUrl(QUrl(QStringLiteral("https://www.google.com/search?q=") + QString::fromUtf8(QUrl::toPercentEncoding(payload))));
    }
    if (kind == QLatin1String("file")) {
        const QString p = m_filePaths.value(payload);
        if (p.isEmpty() || !QFileInfo::exists(p)) return false;
        if (revealFolder) QProcess::startDetached(QStringLiteral("explorer.exe"), {QStringLiteral("/select,%1").arg(p)});
        else ShellExecuteW(nullptr, L"open", QDir::toNativeSeparators(p).toStdWString().c_str(), nullptr, nullptr, SW_SHOWNORMAL);
        return true;
    }
    return false;
}
