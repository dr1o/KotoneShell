#include "ExplorerController.h"
#include "FastDirModel.h"
#include "../src/SettingsStore.h"
#include "../src/SfxManager.h"

#include <QClipboard>
#include <QCoreApplication>
#include <QDateTime>
#include <QDir>
#include <QFile>
#include <QGuiApplication>
#include <QJsonArray>
#include <QJsonDocument>
#include <QJsonObject>
#include <QProcess>
#include <QStandardPaths>
#include <algorithm>
#include <windows.h>
#include <shellapi.h>

ExplorerController::ExplorerController(SfxManager *sfx, QObject *parent)
    : QObject(parent), m_sfx(sfx) {
    wchar_t userBuf[256]{};
    DWORD userLen = 256;
    if (GetUserNameW(userBuf, &userLen)) {
        m_userName = QString::fromWCharArray(userBuf);
    } else {
        m_userName = QStringLiteral("Kotone");
    }

    wchar_t compBuf[256]{};
    DWORD compLen = 256;
    if (GetComputerNameW(compBuf, &compLen)) {
        m_computerName = QString::fromWCharArray(compBuf);
    } else {
        m_computerName = QStringLiteral("SEES-PC");
    }

    refreshTheme();
    refreshDrives();
    loadPins();

    const QString cfg = SettingsStore::settingsPath();
    if (QFile::exists(cfg)) {
        m_settingsWatcher.addPath(cfg);
    }
    connect(&m_settingsWatcher, &QFileSystemWatcher::fileChanged, this, [this](const QString &path) {
        refreshTheme();
        if (!m_settingsWatcher.files().contains(path) && QFile::exists(path)) {
            m_settingsWatcher.addPath(path);
        }
    });

    // Re-evaluate scheduled Dark Hour once per minute
    m_themeClock.setInterval(60000);
    connect(&m_themeClock, &QTimer::timeout, this, &ExplorerController::refreshTheme);
    m_themeClock.start();
}

QString ExplorerController::rootDir() const {
    return SettingsStore::rootDir();
}

void ExplorerController::setSfxEnabled(bool enabled) {
    if (m_sfxEnabled == enabled) return;
    m_sfxEnabled = enabled;
    if (m_sfx) m_sfx->setEnabled(enabled);
    emit sfxEnabledChanged();
}

void ExplorerController::refreshTheme() {
    const ShellSettings s = SettingsStore::load();
    const int hour = QDateTime::currentDateTime().time().hour();

    bool dh = false;
    if (s.themeMode == QLatin1String("darkhour")) {
        dh = true;
    } else if (s.themeMode == QLatin1String("schedule")) {
        dh = SettingsStore::isHourInRange(hour, s.darkHourStart, s.darkHourEnd);
    }
    const bool mak = (s.protagonist == QLatin1String("makoto"));

    const bool changed = (m_darkHour != dh || m_makoto != mak || m_protagonist != s.protagonist);
    m_darkHour = dh;
    m_makoto = mak;
    m_protagonist = s.protagonist;

    if (m_sfxEnabled != s.sfxEnabled) {
        m_sfxEnabled = s.sfxEnabled;
        if (m_sfx) m_sfx->setEnabled(m_sfxEnabled);
        emit sfxEnabledChanged();
    }
    if (changed) {
        emit themeChanged();
    }
}

void ExplorerController::refreshDrives() {
    QVariantList list;
    const DWORD mask = GetLogicalDrives();
    for (int i = 0; i < 26; ++i) {
        if (!(mask & (1u << i))) continue;
        const QChar letter(static_cast<char>('A' + i));
        const QString rootPath = QStringLiteral("%1:\\").arg(letter);
        const UINT dtype = GetDriveTypeW(reinterpret_cast<const wchar_t *>(rootPath.utf16()));
        if (dtype == DRIVE_UNKNOWN || dtype == DRIVE_NO_ROOT_DIR) continue;

        wchar_t volName[MAX_PATH]{};
        wchar_t fsName[MAX_PATH]{};
        GetVolumeInformationW(reinterpret_cast<const wchar_t *>(rootPath.utf16()),
                              volName, MAX_PATH, nullptr, nullptr, nullptr, fsName, MAX_PATH);

        ULARGE_INTEGER freeAvail{}, totalBytes{}, totalFree{};
        const bool gotSpace = GetDiskFreeSpaceExW(reinterpret_cast<const wchar_t *>(rootPath.utf16()),
                                                  &freeAvail, &totalBytes, &totalFree);

        QString label = QString::fromWCharArray(volName).trimmed();
        QString kind = QStringLiteral("LOCAL DISK");
        if (dtype == DRIVE_REMOVABLE) {
            kind = label.contains(QStringLiteral("WALKMAN"), Qt::CaseInsensitive)
                ? QStringLiteral("WALKMAN")
                : QStringLiteral("REMOVABLE");
        } else if (dtype == DRIVE_REMOTE) {
            kind = QStringLiteral("NETWORK");
        } else if (dtype == DRIVE_CDROM) {
            kind = QStringLiteral("OPTICAL");
        }
        if (label.isEmpty()) {
            label = (dtype == DRIVE_REMOVABLE) ? QStringLiteral("Removable Disk") : QStringLiteral("Local Disk");
        }

        const qint64 freeVal = gotSpace ? static_cast<qint64>(freeAvail.QuadPart) : 0;
        const qint64 totalVal = gotSpace ? static_cast<qint64>(totalBytes.QuadPart) : 0;
        const qreal usedRatio = (totalVal > 0)
            ? std::clamp(static_cast<double>(totalVal - freeVal) / static_cast<double>(totalVal), 0.0, 1.0)
            : 0.0;

        list.push_back(QVariantMap{
            {QStringLiteral("letter"), QStringLiteral("%1:").arg(letter)},
            {QStringLiteral("path"), rootPath},
            {QStringLiteral("label"), label},
            {QStringLiteral("displayTitle"), QStringLiteral("%1 (%2:)").arg(label, letter)},
            {QStringLiteral("kind"), kind},
            {QStringLiteral("fs"), QString::fromWCharArray(fsName)},
            {QStringLiteral("freeBytes"), freeVal},
            {QStringLiteral("totalBytes"), totalVal},
            {QStringLiteral("freeText"), gotSpace ? FastDirModel::formatBytes(freeVal) : QStringLiteral("--")},
            {QStringLiteral("totalText"), gotSpace ? FastDirModel::formatBytes(totalVal) : QStringLiteral("--")},
            {QStringLiteral("usedRatio"), usedRatio},
            {QStringLiteral("lowSpace"), usedRatio >= 0.88}
        });
    }

    m_drives = std::move(list);
    emit drivesChanged();
}

QString ExplorerController::pinsFilePath() const {
    return QDir(SettingsStore::rootDir()).filePath(QStringLiteral("explorer_pins.json"));
}

void ExplorerController::loadPins() {
    QVariantList pins;
    QFile f(pinsFilePath());
    if (f.open(QIODevice::ReadOnly)) {
        const auto doc = QJsonDocument::fromJson(f.readAll());
        if (doc.isArray()) {
            for (const auto &v : doc.array()) {
                const QJsonObject o = v.toObject();
                const QString p = FastDirModel::normalizePath(o.value(QStringLiteral("path")).toString());
                if (!p.isEmpty() && pathExists(p)) {
                    pins.push_back(QVariantMap{
                        {QStringLiteral("label"), o.value(QStringLiteral("label")).toString()},
                        {QStringLiteral("path"), p},
                        {QStringLiteral("tag"), o.value(QStringLiteral("tag")).toString(QStringLiteral("PIN"))}
                    });
                }
            }
        }
    }

    if (pins.isEmpty()) {
        struct DefPin { const char *label; QStandardPaths::StandardLocation loc; const char *tag; };
        const DefPin defs[] = {
            {"Desktop",   QStandardPaths::DesktopLocation,  "DESK"},
            {"Downloads", QStandardPaths::DownloadLocation, "DL"},
            {"Documents", QStandardPaths::DocumentsLocation,"DOCS"},
            {"Pictures",  QStandardPaths::PicturesLocation, "IMG"},
            {"Videos",    QStandardPaths::MoviesLocation,   "VID"},
            {"Music",     QStandardPaths::MusicLocation,    "AUD"},
        };
        for (const auto &d : defs) {
            const QString p = FastDirModel::normalizePath(QStandardPaths::writableLocation(d.loc));
            if (!p.isEmpty() && pathExists(p)) {
                pins.push_back(QVariantMap{
                    {QStringLiteral("label"), QString::fromLatin1(d.label)},
                    {QStringLiteral("path"), p},
                    {QStringLiteral("tag"), QString::fromLatin1(d.tag)}
                });
            }
        }
        // Also pin Screenshots if present!
        const QString pics = QStandardPaths::writableLocation(QStandardPaths::PicturesLocation);
        const QString shots = FastDirModel::normalizePath(QDir(pics).filePath(QStringLiteral("Screenshots")));
        if (!shots.isEmpty() && pathExists(shots)) {
            pins.push_back(QVariantMap{
                {QStringLiteral("label"), QStringLiteral("Screenshots")},
                {QStringLiteral("path"), shots},
                {QStringLiteral("tag"), QStringLiteral("SHOT")}
            });
        }
    }

    m_quickPins = std::move(pins);
    emit quickPinsChanged();
}

void ExplorerController::savePins() const {
    QJsonArray arr;
    for (const auto &v : m_quickPins) {
        const QVariantMap m = v.toMap();
        QJsonObject o;
        o.insert(QStringLiteral("label"), m.value(QStringLiteral("label")).toString());
        o.insert(QStringLiteral("path"), m.value(QStringLiteral("path")).toString());
        o.insert(QStringLiteral("tag"), m.value(QStringLiteral("tag")).toString());
        arr.push_back(o);
    }
    QFile f(pinsFilePath());
    if (f.open(QIODevice::WriteOnly | QIODevice::Truncate)) {
        f.write(QJsonDocument(arr).toJson(QJsonDocument::Indented));
    }
}

bool ExplorerController::pinFolder(const QString &path, const QString &label) {
    const QString norm = FastDirModel::normalizePath(path);
    if (norm.isEmpty() || !pathExists(norm) || isPinned(norm)) return false;

    QString lbl = label.trimmed();
    if (lbl.isEmpty()) {
        const int sep = norm.lastIndexOf(QLatin1Char('\\'));
        lbl = (sep >= 0 && sep + 1 < norm.size()) ? norm.mid(sep + 1) : norm;
    }
    m_quickPins.push_back(QVariantMap{
        {QStringLiteral("label"), lbl},
        {QStringLiteral("path"), norm},
        {QStringLiteral("tag"), QStringLiteral("PIN")}
    });
    savePins();
    emit quickPinsChanged();
    return true;
}

bool ExplorerController::unpinFolder(const QString &path) {
    const QString norm = FastDirModel::normalizePath(path);
    for (int i = 0; i < m_quickPins.size(); ++i) {
        if (m_quickPins[i].toMap().value(QStringLiteral("path")).toString().compare(norm, Qt::CaseInsensitive) == 0) {
            m_quickPins.removeAt(i);
            savePins();
            emit quickPinsChanged();
            return true;
        }
    }
    return false;
}

bool ExplorerController::isPinned(const QString &path) const {
    const QString norm = FastDirModel::normalizePath(path);
    for (const auto &v : m_quickPins) {
        if (v.toMap().value(QStringLiteral("path")).toString().compare(norm, Qt::CaseInsensitive) == 0) {
            return true;
        }
    }
    return false;
}

void ExplorerController::openExternal(const QString &path) {
    if (path.isEmpty()) return;
    ShellExecuteW(nullptr, L"open",
                  reinterpret_cast<const wchar_t *>(path.utf16()),
                  nullptr, nullptr, SW_SHOWNORMAL);
}

void ExplorerController::openInTerminal(const QString &dirPath) {
    const QString dir = dirPath.isEmpty() ? QDir::homePath() : dirPath;
    if (!QProcess::startDetached(QStringLiteral("wt.exe"), {QStringLiteral("-d"), dir})) {
        QProcess::startDetached(QStringLiteral("powershell.exe"), {}, dir);
    }
}

void ExplorerController::openInCode(const QString &path) {
    if (path.isEmpty()) return;
    QProcess::startDetached(QStringLiteral("cmd.exe"), {QStringLiteral("/c"), QStringLiteral("code"), path});
}

void ExplorerController::openNewWindow(const QString &initialPath) {
    const QString exe = QCoreApplication::applicationFilePath();
    QStringList args;
    if (!initialPath.isEmpty()) args.push_back(initialPath);
    QProcess::startDetached(exe, args);
}

void ExplorerController::copyText(const QString &text) {
    if (auto *cb = QGuiApplication::clipboard()) {
        cb->setText(text);
    }
}

QString ExplorerController::formatSize(qint64 bytes) const {
    return FastDirModel::formatBytes(bytes);
}

QString ExplorerController::resolvePathInput(const QString &input) const {
    QString s = input.trimmed();
    if (s.isEmpty() || s.compare(QStringLiteral("This PC"), Qt::CaseInsensitive) == 0) {
        return QString();
    }
    if (s.startsWith(QLatin1Char('~'))) {
        s = QDir::homePath() + s.mid(1);
    }
    // Expand Windows %ENV% variables
    if (s.contains(QLatin1Char('%'))) {
        wchar_t expanded[MAX_PATH * 2]{};
        if (ExpandEnvironmentStringsW(reinterpret_cast<const wchar_t *>(s.utf16()), expanded, MAX_PATH * 2) > 0) {
            s = QString::fromWCharArray(expanded);
        }
    }
    return FastDirModel::normalizePath(s);
}

bool ExplorerController::pathExists(const QString &path) const {
    if (path.isEmpty()) return true;
    const DWORD attrs = GetFileAttributesW(reinterpret_cast<const wchar_t *>(path.utf16()));
    return attrs != INVALID_FILE_ATTRIBUTES;
}
