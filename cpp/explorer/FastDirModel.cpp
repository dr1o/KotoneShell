#include "FastDirModel.h"

#include <QDir>
#include <QElapsedTimer>
#include <QFileInfo>
#include <QMetaObject>
#include <QUrl>
#include <algorithm>
#include <cmath>
#include <windows.h>
#include <shellapi.h>
#include <shlwapi.h>

namespace {

inline qint64 fileTimeToUnixMs(const FILETIME &ft) {
    const uint64_t raw = (static_cast<uint64_t>(ft.dwHighDateTime) << 32) | ft.dwLowDateTime;
    constexpr uint64_t kEpochDiff = 116444736000000000ULL;
    if (raw < kEpochDiff) return 0;
    return static_cast<qint64>((raw - kEpochDiff) / 10000ULL);
}

inline QString formatFileTimeFast(const FILETIME &ft) {
    FILETIME localFt{};
    SYSTEMTIME st{};
    if (!FileTimeToLocalFileTime(&ft, &localFt) || !FileTimeToSystemTime(&localFt, &st)) {
        return QString();
    }
    return QString::asprintf("%04u-%02u-%02u %02u:%02u",
                             st.wYear, st.wMonth, st.wDay, st.wHour, st.wMinute);
}

void classifyExtension(const QString &extLower, QString &category, QString &typeLabel) {
    if (extLower.isEmpty()) {
        category = QStringLiteral("other");
        typeLabel = QStringLiteral("FILE");
        return;
    }
    if (extLower == QLatin1String("png") || extLower == QLatin1String("jpg") ||
        extLower == QLatin1String("jpeg") || extLower == QLatin1String("webp") ||
        extLower == QLatin1String("gif") || extLower == QLatin1String("bmp") ||
        extLower == QLatin1String("ico") || extLower == QLatin1String("svg") ||
        extLower == QLatin1String("dds") || extLower == QLatin1String("tga") ||
        extLower == QLatin1String("psd")) {
        category = QStringLiteral("image");
        typeLabel = extLower.toUpper() + QStringLiteral(" IMG");
        return;
    }
    if (extLower == QLatin1String("mp4") || extLower == QLatin1String("mkv") ||
        extLower == QLatin1String("webm") || extLower == QLatin1String("mov") ||
        extLower == QLatin1String("avi") || extLower == QLatin1String("wmv")) {
        category = QStringLiteral("video");
        typeLabel = extLower.toUpper() + QStringLiteral(" VID");
        return;
    }
    if (extLower == QLatin1String("mp3") || extLower == QLatin1String("wav") ||
        extLower == QLatin1String("flac") || extLower == QLatin1String("ogg") ||
        extLower == QLatin1String("m4a") || extLower == QLatin1String("opus") ||
        extLower == QLatin1String("aac")) {
        category = QStringLiteral("audio");
        typeLabel = extLower.toUpper() + QStringLiteral(" AUD");
        return;
    }
    if (extLower == QLatin1String("zip") || extLower == QLatin1String("7z") ||
        extLower == QLatin1String("rar") || extLower == QLatin1String("tar") ||
        extLower == QLatin1String("gz") || extLower == QLatin1String("xz") ||
        extLower == QLatin1String("pak")) {
        category = QStringLiteral("archive");
        typeLabel = extLower.toUpper() + QStringLiteral(" ARC");
        return;
    }
    if (extLower == QLatin1String("exe") || extLower == QLatin1String("msi") ||
        extLower == QLatin1String("bat") || extLower == QLatin1String("cmd") ||
        extLower == QLatin1String("ps1") || extLower == QLatin1String("vbs") ||
        extLower == QLatin1String("lnk")) {
        category = QStringLiteral("exe");
        typeLabel = extLower.toUpper() + QStringLiteral(" APP");
        return;
    }
    if (extLower == QLatin1String("cpp") || extLower == QLatin1String("h") ||
        extLower == QLatin1String("hpp") || extLower == QLatin1String("c") ||
        extLower == QLatin1String("qml") || extLower == QLatin1String("py") ||
        extLower == QLatin1String("js") || extLower == QLatin1String("ts") ||
        extLower == QLatin1String("json") || extLower == QLatin1String("xml") ||
        extLower == QLatin1String("yaml") || extLower == QLatin1String("yml") ||
        extLower == QLatin1String("cmake") || extLower == QLatin1String("frag") ||
        extLower == QLatin1String("vert") || extLower == QLatin1String("glsl") ||
        extLower == QLatin1String("rs") || extLower == QLatin1String("go") ||
        extLower == QLatin1String("html") || extLower == QLatin1String("css")) {
        category = QStringLiteral("code");
        typeLabel = extLower.toUpper() + QStringLiteral(" CODE");
        return;
    }
    if (extLower == QLatin1String("txt") || extLower == QLatin1String("md") ||
        extLower == QLatin1String("log") || extLower == QLatin1String("ini") ||
        extLower == QLatin1String("cfg") || extLower == QLatin1String("csv")) {
        category = QStringLiteral("text");
        typeLabel = extLower.toUpper() + QStringLiteral(" TEXT");
        return;
    }
    if (extLower == QLatin1String("pdf")) {
        category = QStringLiteral("pdf");
        typeLabel = QStringLiteral("PDF DOC");
        return;
    }
    if (extLower == QLatin1String("doc") || extLower == QLatin1String("docx") ||
        extLower == QLatin1String("xls") || extLower == QLatin1String("xlsx") ||
        extLower == QLatin1String("ppt") || extLower == QLatin1String("pptx")) {
        category = QStringLiteral("doc");
        typeLabel = extLower.toUpper() + QStringLiteral(" DOC");
        return;
    }
    category = QStringLiteral("other");
    typeLabel = extLower.toUpper();
}

} // namespace

FastDirModel::FastDirModel(QObject *parent)
    : QAbstractListModel(parent) {
    m_watchDebounce.setSingleShot(true);
    m_watchDebounce.setInterval(85);
    connect(&m_watchDebounce, &QTimer::timeout, this, [this]() {
        if (!m_path.isEmpty()) {
            QString keepName;
            if (m_currentIndex >= 0 && m_currentIndex < m_visibleEntries.size()) {
                keepName = m_visibleEntries[m_currentIndex].name;
            }
            startScan(m_path, keepName);
        }
    });

    m_history.push_back(QString());
    m_historyIndex = 0;
    rebuildBreadcrumbs();
}

FastDirModel::~FastDirModel() {
    m_scanGen.fetch_add(1);
    stopWatcher();
}

int FastDirModel::rowCount(const QModelIndex &parent) const {
    if (parent.isValid()) return 0;
    return m_visibleEntries.size();
}

QVariant FastDirModel::data(const QModelIndex &index, int role) const {
    if (!index.isValid() || index.row() < 0 || index.row() >= m_visibleEntries.size()) {
        return {};
    }
    const FileEntry &e = m_visibleEntries[index.row()];
    switch (role) {
    case NameRole:         return e.name;
    case PathRole:         return e.path;
    case ExtensionRole:    return e.extension;
    case TypeLabelRole:    return e.typeLabel;
    case CategoryRole:     return e.category;
    case SizeRole:         return e.size;
    case SizeTextRole:     return e.sizeText;
    case ModifiedMsRole:   return e.modifiedMs;
    case ModifiedTextRole: return e.modifiedText;
    case IsDirRole:        return e.isDir;
    case IsHiddenRole:     return e.isHidden;
    case IsSelectedRole:   return m_selectedPaths.contains(e.path);
    case EncodedPathRole:  return QString::fromUtf8(QUrl::toPercentEncoding(e.path));
    default:               return {};
    }
}

QHash<int, QByteArray> FastDirModel::roleNames() const {
    return {
        {NameRole, "name"},
        {PathRole, "path"},
        {ExtensionRole, "extension"},
        {TypeLabelRole, "typeLabel"},
        {CategoryRole, "category"},
        {SizeRole, "size"},
        {SizeTextRole, "sizeText"},
        {ModifiedMsRole, "modifiedMs"},
        {ModifiedTextRole, "modifiedText"},
        {IsDirRole, "isDir"},
        {IsHiddenRole, "isHidden"},
        {IsSelectedRole, "isSelected"},
        {EncodedPathRole, "encodedPath"},
    };
}

QString FastDirModel::formatBytes(qint64 bytes) {
    if (bytes < 0) return QStringLiteral("--");
    if (bytes < 1024) return QString::number(bytes) + QStringLiteral(" B");
    const double kb = bytes / 1024.0;
    if (kb < 1024.0) return QString::number(kb, 'f', kb < 10.0 ? 1 : 0) + QStringLiteral(" KB");
    const double mb = kb / 1024.0;
    if (mb < 1024.0) return QString::number(mb, 'f', mb < 10.0 ? 2 : 1) + QStringLiteral(" MB");
    const double gb = mb / 1024.0;
    if (gb < 1024.0) return QString::number(gb, 'f', gb < 100.0 ? 1 : 0) + QStringLiteral(" GB");
    const double tb = gb / 1024.0;
    return QString::number(tb, 'f', 2) + QStringLiteral(" TB");
}

QString FastDirModel::normalizePath(const QString &raw) {
    QString p = raw.trimmed();
    if (p.isEmpty() || p.compare(QStringLiteral("This PC"), Qt::CaseInsensitive) == 0) {
        return QString();
    }
    p.replace(QLatin1Char('/'), QLatin1Char('\\'));
    // Handle bare drive letter like "C:" -> "C:\"
    if (p.size() == 2 && p[1] == QLatin1Char(':')) {
        p[0] = p[0].toUpper();
        p.append(QLatin1Char('\\'));
        return p;
    }
    if (p.size() >= 2 && p[1] == QLatin1Char(':')) {
        p[0] = p[0].toUpper();
    }
    // Strip trailing backslashes except drive root "C:\"
    while (p.size() > 3 && p.endsWith(QLatin1Char('\\'))) {
        p.chop(1);
    }
    return p;
}

int FastDirModel::computeDepth(const QString &normPath) {
    if (normPath.isEmpty()) return 0;
    if (normPath.size() <= 3 && normPath.endsWith(QLatin1String(":\\"))) return 1;
    int depth = 1;
    for (int i = 3; i < normPath.size(); ++i) {
        if (normPath[i] == QLatin1Char('\\')) ++depth;
    }
    return depth + 1;
}

QString FastDirModel::folderName() const {
    if (m_path.isEmpty()) return QStringLiteral("THIS PC");
    if (m_path.size() <= 3 && m_path.endsWith(QLatin1String(":\\"))) {
        return m_path.left(2);
    }
    const int slash = m_path.lastIndexOf(QLatin1Char('\\'));
    return (slash >= 0) ? m_path.mid(slash + 1) : m_path;
}

QString FastDirModel::driveLetter() const {
    if (m_path.size() >= 2 && m_path[1] == QLatin1Char(':')) {
        return m_path.left(2).toUpper();
    }
    return QStringLiteral("SEES");
}

QString FastDirModel::selectedSummary() const {
    if (m_selectedPaths.isEmpty()) return QString();
    if (m_selectedTotalBytes > 0) {
        return QStringLiteral("%1 selected · %2")
            .arg(m_selectedPaths.size())
            .arg(formatBytes(m_selectedTotalBytes));
    }
    return QStringLiteral("%1 selected").arg(m_selectedPaths.size());
}

void FastDirModel::setPath(const QString &newPath) {
    navigateTo(newPath, true, false);
}

void FastDirModel::navigateTo(const QString &targetPath, bool recordHistory, bool preserveTrail) {
    const QString norm = normalizePath(targetPath);
    if (norm == m_path && (!norm.isEmpty() || !m_allEntries.isEmpty() == false)) {
        if (!norm.isEmpty()) refresh();
        return;
    }

    if (!norm.isEmpty()) {
        const DWORD attrs = GetFileAttributesW(reinterpret_cast<const wchar_t *>(norm.utf16()));
        if (attrs == INVALID_FILE_ATTRIBUTES || !(attrs & FILE_ATTRIBUTE_DIRECTORY)) {
            setLastError(QStringLiteral("Path not found: %1").arg(norm));
            return;
        }
    }

    const QString oldPath = m_path;
    const int oldDepth = m_depth;
    const int newDepth = computeDepth(norm);

    // Remember which child we just climbed out of so Up/Q smoothly highlights it
    QString focusChild;
    if (!oldPath.isEmpty() && oldDepth > newDepth) {
        const int sep = oldPath.lastIndexOf(QLatin1Char('\\'));
        if (sep >= 0) {
            focusChild = oldPath.mid(sep + 1);
        }
    }

    m_path = norm;
    m_depth = newDepth;
    m_lastNavDir = (newDepth > oldDepth) ? 1 : ((newDepth < oldDepth) ? -1 : 1);

    // Preserve breadcrumb trail when stepping along an ancestor of m_trailPath!
    auto isPathPrefix = [](const QString &ancestor, const QString &descendant) -> bool {
        if (ancestor.isEmpty()) return true;
        if (descendant.size() < ancestor.size()) return false;
        if (!descendant.startsWith(ancestor, Qt::CaseInsensitive)) return false;
        if (descendant.size() == ancestor.size()) return true;
        if (ancestor.endsWith(QLatin1Char('\\'))) return true;
        return descendant[ancestor.size()] == QLatin1Char('\\');
    };

    if (preserveTrail && !m_trailPath.isEmpty() && isPathPrefix(m_path, m_trailPath)) {
        // Keep m_trailPath intact so E glides right back down!
    } else if (!m_path.isEmpty() && isPathPrefix(m_path, m_trailPath)) {
        // Even on Backspace/Up, keeping the trail feels awesome until user branches elsewhere!
    } else {
        m_trailPath = m_path;
    }

    // Reset filter & selection on folder switch
    if (!m_filterText.isEmpty()) {
        m_filterText.clear();
        emit filterTextChanged();
    }
    m_selectedPaths.clear();
    m_selectedTotalBytes = 0;
    m_selectionAnchor = -1;
    emit selectionChanged();

    if (recordHistory) {
        if (m_historyIndex >= 0 && m_historyIndex + 1 < m_history.size()) {
            m_history.erase(m_history.begin() + m_historyIndex + 1, m_history.end());
        }
        if (m_history.isEmpty() || m_history.last().compare(m_path, Qt::CaseInsensitive) != 0) {
            m_history.push_back(m_path);
            if (m_history.size() > 64) {
                m_history.removeFirst();
            }
            m_historyIndex = m_history.size() - 1;
        }
        emit historyChanged();
    }

    setLastError(QString());
    rebuildBreadcrumbs();
    updateDriveStats();
    emit pathChanged();
    emit navTransitioned(m_lastNavDir, m_depth);

    if (m_path.isEmpty()) {
        m_scanGen.fetch_add(1);
        stopWatcher();
        beginResetModel();
        m_allEntries.clear();
        m_visibleEntries.clear();
        m_folderCount = 0;
        m_fileCount = 0;
        m_loadTimeMs = 0.0;
        endResetModel();
        if (m_loading) {
            m_loading = false;
            emit loadingChanged();
        }
        setCurrentIndex(-1);
        emit loadStatsChanged();
        return;
    }

    startWatcher(m_path);
    startScan(m_path, focusChild);
}

void FastDirModel::goHome() {
    navigateTo(QString(), true, true);
}

void FastDirModel::goUp() {
    if (m_path.isEmpty()) return;
    if (m_path.size() <= 3 && m_path.endsWith(QLatin1String(":\\"))) {
        navigateTo(QString(), true, true);
        return;
    }
    const int slash = m_path.lastIndexOf(QLatin1Char('\\'));
    if (slash <= 2) {
        navigateTo(m_path.left(3), true, true);
    } else {
        navigateTo(m_path.left(slash), true, true);
    }
}

void FastDirModel::goBack() {
    if (!canGoBack()) return;
    --m_historyIndex;
    emit historyChanged();
    navigateTo(m_history[m_historyIndex], false, true);
}

void FastDirModel::goForward() {
    if (!canGoForward()) return;
    ++m_historyIndex;
    emit historyChanged();
    navigateTo(m_history[m_historyIndex], false, true);
}

bool FastDirModel::stepBreadcrumb(int delta) {
    if (delta < 0) {
        if (m_activeCrumbIndex > 0) {
            const QVariantMap target = m_breadcrumbs[m_activeCrumbIndex - 1].toMap();
            navigateTo(target.value(QStringLiteral("path")).toString(), true, true);
            return true;
        }
        return false;
    }
    if (delta > 0) {
        if (m_activeCrumbIndex + 1 < m_breadcrumbs.size()) {
            const QVariantMap target = m_breadcrumbs[m_activeCrumbIndex + 1].toMap();
            navigateTo(target.value(QStringLiteral("path")).toString(), true, true);
            return true;
        }
        // At tip of trail: step cleanly into the currently selected folder if any!
        if (!m_path.isEmpty() && m_currentIndex >= 0 && m_currentIndex < m_visibleEntries.size()) {
            if (m_visibleEntries[m_currentIndex].isDir) {
                navigateTo(m_visibleEntries[m_currentIndex].path, true, false);
                return true;
            }
        }
    }
    return false;
}

void FastDirModel::refresh() {
    if (m_path.isEmpty()) return;
    QString focusName;
    if (m_currentIndex >= 0 && m_currentIndex < m_visibleEntries.size()) {
        focusName = m_visibleEntries[m_currentIndex].name;
    }
    updateDriveStats();
    startScan(m_path, focusName);
}

void FastDirModel::openIndex(int idx) {
    if (idx < 0 || idx >= m_visibleEntries.size()) return;
    const FileEntry e = m_visibleEntries[idx];
    if (e.isDir) {
        navigateTo(e.path, true, false);
    } else {
        ShellExecuteW(nullptr, L"open",
                      reinterpret_cast<const wchar_t *>(e.path.utf16()),
                      nullptr,
                      reinterpret_cast<const wchar_t *>(m_path.utf16()),
                      SW_SHOWNORMAL);
        emit externalFileOpened(e.path);
    }
}

void FastDirModel::setFilterText(const QString &text) {
    if (m_filterText == text) return;
    m_filterText = text;
    emit filterTextChanged();
    applyFilterAndSort();
}

void FastDirModel::setSortField(const QString &field) {
    if (m_sortField == field) return;
    m_sortField = field;
    emit sortChanged();
    applyFilterAndSort();
}

void FastDirModel::setSortAscending(bool asc) {
    if (m_sortAscending == asc) return;
    m_sortAscending = asc;
    emit sortChanged();
    applyFilterAndSort();
}

void FastDirModel::setViewMode(const QString &mode) {
    const QString norm = (mode == QLatin1String("grid")) ? QStringLiteral("grid") : QStringLiteral("list");
    if (m_viewMode == norm) return;
    m_viewMode = norm;
    emit viewModeChanged();
}

void FastDirModel::toggleViewMode() {
    setViewMode(m_viewMode == QLatin1String("list") ? QStringLiteral("grid") : QStringLiteral("list"));
}

void FastDirModel::toggleSort(const QString &field) {
    if (m_sortField == field) {
        setSortAscending(!m_sortAscending);
    } else {
        m_sortField = field;
        m_sortAscending = (field == QLatin1String("name") || field == QLatin1String("type"));
        emit sortChanged();
        applyFilterAndSort();
    }
}

void FastDirModel::setShowHidden(bool show) {
    if (m_showHidden == show) return;
    m_showHidden = show;
    emit showHiddenChanged();
    applyFilterAndSort();
}

void FastDirModel::setCurrentIndex(int idx) {
    const int clamped = m_visibleEntries.isEmpty() ? -1 : std::clamp(idx, 0, int(m_visibleEntries.size()) - 1);
    if (m_currentIndex == clamped) return;
    m_currentIndex = clamped;
    emit currentIndexChanged();
}

void FastDirModel::toggleSelect(int idx) {
    if (idx < 0 || idx >= m_visibleEntries.size()) return;
    const QString p = m_visibleEntries[idx].path;
    if (m_selectedPaths.contains(p)) {
        m_selectedPaths.remove(p);
    } else {
        m_selectedPaths.insert(p);
    }
    m_selectionAnchor = idx;
    recalculateSelectionStats();
    const QModelIndex mi = index(idx, 0);
    emit dataChanged(mi, mi, {IsSelectedRole});
    emit selectionChanged();
}

void FastDirModel::selectOnly(int idx) {
    if (idx < 0 || idx >= m_visibleEntries.size()) return;
    m_selectedPaths.clear();
    m_selectedPaths.insert(m_visibleEntries[idx].path);
    m_selectionAnchor = idx;
    recalculateSelectionStats();
    if (!m_visibleEntries.isEmpty()) {
        emit dataChanged(index(0, 0), index(m_visibleEntries.size() - 1, 0), {IsSelectedRole});
    }
    emit selectionChanged();
}

void FastDirModel::selectRangeTo(int idx) {
    if (idx < 0 || idx >= m_visibleEntries.size()) return;
    const int anchor = (m_selectionAnchor >= 0 && m_selectionAnchor < m_visibleEntries.size())
        ? m_selectionAnchor
        : std::max(0, m_currentIndex);
    const int lo = std::min(anchor, idx);
    const int hi = std::max(anchor, idx);
    m_selectedPaths.clear();
    for (int i = lo; i <= hi; ++i) {
        m_selectedPaths.insert(m_visibleEntries[i].path);
    }
    recalculateSelectionStats();
    emit dataChanged(index(0, 0), index(m_visibleEntries.size() - 1, 0), {IsSelectedRole});
    emit selectionChanged();
}

void FastDirModel::selectAll() {
    m_selectedPaths.clear();
    for (const auto &e : m_visibleEntries) {
        m_selectedPaths.insert(e.path);
    }
    recalculateSelectionStats();
    if (!m_visibleEntries.isEmpty()) {
        emit dataChanged(index(0, 0), index(m_visibleEntries.size() - 1, 0), {IsSelectedRole});
    }
    emit selectionChanged();
}

void FastDirModel::clearSelection() {
    if (m_selectedPaths.isEmpty()) return;
    m_selectedPaths.clear();
    m_selectedTotalBytes = 0;
    if (!m_visibleEntries.isEmpty()) {
        emit dataChanged(index(0, 0), index(m_visibleEntries.size() - 1, 0), {IsSelectedRole});
    }
    emit selectionChanged();
}

QStringList FastDirModel::selectedPaths() const {
    QStringList out;
    out.reserve(m_selectedPaths.size());
    for (const auto &e : m_visibleEntries) {
        if (m_selectedPaths.contains(e.path)) {
            out.push_back(e.path);
        }
    }
    return out;
}

QVariantMap FastDirModel::itemAt(int idx) const {
    if (idx < 0 || idx >= m_visibleEntries.size()) return {};
    const FileEntry &e = m_visibleEntries[idx];
    return {
        {QStringLiteral("name"), e.name},
        {QStringLiteral("path"), e.path},
        {QStringLiteral("extension"), e.extension},
        {QStringLiteral("typeLabel"), e.typeLabel},
        {QStringLiteral("category"), e.category},
        {QStringLiteral("size"), e.size},
        {QStringLiteral("sizeText"), e.sizeText},
        {QStringLiteral("modifiedText"), e.modifiedText},
        {QStringLiteral("isDir"), e.isDir},
        {QStringLiteral("isHidden"), e.isHidden},
        {QStringLiteral("isSelected"), m_selectedPaths.contains(e.path)},
    };
}

bool FastDirModel::createFolder(const QString &name) {
    if (m_path.isEmpty() || name.trimmed().isEmpty()) return false;
    const QString full = m_path.endsWith(QLatin1Char('\\')) ? (m_path + name.trimmed())
                                                            : (m_path + QLatin1Char('\\') + name.trimmed());
    if (!CreateDirectoryW(reinterpret_cast<const wchar_t *>(full.utf16()), nullptr)) {
        setLastError(QStringLiteral("Failed to create folder: %1").arg(name));
        return false;
    }
    startScan(m_path, name.trimmed());
    return true;
}

bool FastDirModel::renameItem(int idx, const QString &newName) {
    if (m_path.isEmpty() || idx < 0 || idx >= m_visibleEntries.size()) return false;
    const QString clean = newName.trimmed();
    if (clean.isEmpty()) return false;
    const QString oldPath = m_visibleEntries[idx].path;
    const QString newPath = m_path.endsWith(QLatin1Char('\\')) ? (m_path + clean)
                                                               : (m_path + QLatin1Char('\\') + clean);
    if (oldPath.compare(newPath, Qt::CaseSensitive) == 0) return true;
    if (!MoveFileExW(reinterpret_cast<const wchar_t *>(oldPath.utf16()),
                     reinterpret_cast<const wchar_t *>(newPath.utf16()),
                     0)) {
        setLastError(QStringLiteral("Could not rename to: %1").arg(clean));
        return false;
    }
    startScan(m_path, clean);
    return true;
}

bool FastDirModel::recycleSelectedOrCurrent() {
    QStringList targets = selectedPaths();
    if (targets.isEmpty() && m_currentIndex >= 0 && m_currentIndex < m_visibleEntries.size()) {
        targets.push_back(m_visibleEntries[m_currentIndex].path);
    }
    if (targets.isEmpty()) return false;

    std::wstring doubleNull;
    for (const QString &t : targets) {
        doubleNull.append(reinterpret_cast<const wchar_t *>(t.utf16()), t.size());
        doubleNull.push_back(L'\0');
    }
    doubleNull.push_back(L'\0');

    SHFILEOPSTRUCTW op{};
    op.wFunc = FO_DELETE;
    op.pFrom = doubleNull.c_str();
    op.fFlags = FOF_ALLOWUNDO | FOF_NOCONFIRMATION | FOF_SILENT;
    const int res = SHFileOperationW(&op);
    if (res != 0) {
        setLastError(QStringLiteral("Recycle failed (code %1)").arg(res));
        return false;
    }
    m_selectedPaths.clear();
    m_selectedTotalBytes = 0;
    emit selectionChanged();
    refresh();
    return true;
}

void FastDirModel::startScan(const QString &dirPath, const QString &focusTargetName) {
    const uint64_t gen = m_scanGen.fetch_add(1) + 1;
    if (!m_loading) {
        m_loading = true;
        emit loadingChanged();
    }

    std::thread([this, dirPath, focusTargetName, gen]() {
        QElapsedTimer timer;
        timer.start();

        QString pattern = dirPath;
        if (!pattern.endsWith(QLatin1Char('\\'))) pattern.append(QLatin1Char('\\'));
        pattern.append(QLatin1Char('*'));

        WIN32_FIND_DATAW ffd{};
        HANDLE hFind = FindFirstFileExW(
            reinterpret_cast<const wchar_t *>(pattern.utf16()),
            FindExInfoBasic,
            &ffd,
            FindExSearchNameMatch,
            nullptr,
            FIND_FIRST_EX_LARGE_FETCH);

        QVector<FileEntry> scanned;
        QString errorText;

        if (hFind == INVALID_HANDLE_VALUE) {
            const DWORD err = GetLastError();
            if (err != ERROR_FILE_NOT_FOUND) {
                errorText = (err == ERROR_ACCESS_DENIED)
                    ? QStringLiteral("Access denied: %1").arg(dirPath)
                    : QStringLiteral("Could not open folder (Win32 error %1)").arg(err);
            }
        } else {
            scanned.reserve(256);
            const QString prefix = dirPath.endsWith(QLatin1Char('\\')) ? dirPath : (dirPath + QLatin1Char('\\'));

            do {
                if (m_scanGen.load() != gen) {
                    FindClose(hFind);
                    return;
                }
                const wchar_t *fn = ffd.cFileName;
                if (fn[0] == L'.' && (fn[1] == L'\0' || (fn[1] == L'.' && fn[2] == L'\0'))) {
                    continue;
                }

                FileEntry e;
                e.name = QString::fromWCharArray(fn);
                e.path = prefix + e.name;
                e.isDir = (ffd.dwFileAttributes & FILE_ATTRIBUTE_DIRECTORY) != 0;
                e.isHidden = (ffd.dwFileAttributes & FILE_ATTRIBUTE_HIDDEN) != 0;
                e.isSystem = (ffd.dwFileAttributes & FILE_ATTRIBUTE_SYSTEM) != 0;
                e.modifiedMs = fileTimeToUnixMs(ffd.ftLastWriteTime);
                e.modifiedText = formatFileTimeFast(ffd.ftLastWriteTime);

                if (e.isDir) {
                    e.size = -1;
                    e.sizeText = QStringLiteral("DIR");
                    e.category = QStringLiteral("folder");
                    e.typeLabel = QStringLiteral("FOLDER");
                } else {
                    e.size = (static_cast<qint64>(ffd.nFileSizeHigh) << 32) | ffd.nFileSizeLow;
                    e.sizeText = formatBytes(e.size);
                    const int dot = e.name.lastIndexOf(QLatin1Char('.'));
                    if (dot > 0 && dot + 1 < e.name.size()) {
                        e.extension = e.name.mid(dot + 1).toLower();
                    }
                    classifyExtension(e.extension, e.category, e.typeLabel);
                }
                scanned.push_back(std::move(e));
            } while (FindNextFileW(hFind, &ffd));

            FindClose(hFind);
        }

        const double elapsedMs = timer.nsecsElapsed() / 1e6;

        QMetaObject::invokeMethod(this, [this, gen, scanned = std::move(scanned), elapsedMs, focusTargetName, errorText]() mutable {
            if (m_scanGen.load() != gen) return;
            m_allEntries = std::move(scanned);
            m_loadTimeMs = elapsedMs;
            if (!errorText.isEmpty()) {
                setLastError(errorText);
            }
            applyFilterAndSort(focusTargetName);
            if (m_loading) {
                m_loading = false;
                emit loadingChanged();
            }
            emit loadStatsChanged();
        }, Qt::QueuedConnection);
    }).detach();
}

void FastDirModel::applyFilterAndSort(const QString &focusTargetName) {
    QVector<FileEntry> out;
    out.reserve(m_allEntries.size());
    const QString needle = m_filterText.trimmed().toLower();

    int folders = 0;
    int files = 0;

    for (const auto &e : m_allEntries) {
        if (!m_showHidden && (e.isHidden || e.isSystem)) {
            continue;
        }
        if (!needle.isEmpty() && !e.name.toLower().contains(needle)) {
            continue;
        }
        if (e.isDir) ++folders;
        else ++files;
        out.push_back(e);
    }

    const QString field = m_sortField;
    const bool asc = m_sortAscending;

    std::sort(out.begin(), out.end(), [&](const FileEntry &a, const FileEntry &b) {
        // Folders always first
        if (a.isDir != b.isDir) return a.isDir;

        int cmp = 0;
        if (field == QLatin1String("size")) {
            if (a.size != b.size) cmp = (a.size < b.size) ? -1 : 1;
        } else if (field == QLatin1String("modified")) {
            if (a.modifiedMs != b.modifiedMs) cmp = (a.modifiedMs < b.modifiedMs) ? -1 : 1;
        } else if (field == QLatin1String("type")) {
            cmp = a.typeLabel.compare(b.typeLabel, Qt::CaseInsensitive);
        }

        if (cmp == 0) {
            cmp = StrCmpLogicalW(reinterpret_cast<const wchar_t *>(a.name.utf16()),
                                 reinterpret_cast<const wchar_t *>(b.name.utf16()));
        }
        return asc ? (cmp < 0) : (cmp > 0);
    });

    beginResetModel();
    m_visibleEntries = std::move(out);
    m_folderCount = folders;
    m_fileCount = files;
    endResetModel();

    int nextIdx = m_visibleEntries.isEmpty() ? -1 : 0;
    if (!focusTargetName.isEmpty()) {
        for (int i = 0; i < m_visibleEntries.size(); ++i) {
            if (m_visibleEntries[i].name.compare(focusTargetName, Qt::CaseInsensitive) == 0) {
                nextIdx = i;
                break;
            }
        }
    } else if (m_currentIndex >= 0 && m_currentIndex < m_visibleEntries.size()) {
        nextIdx = m_currentIndex;
    }

    m_currentIndex = nextIdx;
    emit currentIndexChanged();
    recalculateSelectionStats();
    emit loadStatsChanged();
}

void FastDirModel::rebuildBreadcrumbs() {
    QVariantList list;
    list.push_back(QVariantMap{
        {QStringLiteral("label"), QStringLiteral("This PC")},
        {QStringLiteral("path"), QString()},
        {QStringLiteral("depth"), 0},
        {QStringLiteral("isTrailing"), false}
    });

    const QString sourcePath = m_trailPath.isEmpty() ? m_path : m_trailPath;
    int activeIdx = 0;

    if (!sourcePath.isEmpty()) {
        QStringList parts = sourcePath.split(QLatin1Char('\\'), Qt::SkipEmptyParts);
        QString accum;
        for (int i = 0; i < parts.size(); ++i) {
            if (i == 0) {
                accum = parts[0] + QLatin1Char('\\');
            } else {
                if (!accum.endsWith(QLatin1Char('\\'))) accum.append(QLatin1Char('\\'));
                accum.append(parts[i]);
            }
            const bool isActive = (accum.compare(m_path, Qt::CaseInsensitive) == 0);
            if (isActive) activeIdx = i + 1;

            const bool trailing = !m_path.isEmpty()
                ? (accum.size() > m_path.size())
                : true;

            list.push_back(QVariantMap{
                {QStringLiteral("label"), parts[i]},
                {QStringLiteral("path"), accum},
                {QStringLiteral("depth"), i + 1},
                {QStringLiteral("isTrailing"), trailing}
            });
        }
    }

    m_breadcrumbs = std::move(list);
    m_activeCrumbIndex = activeIdx;
    emit breadcrumbsChanged();
}

void FastDirModel::updateDriveStats() {
    if (m_path.size() < 2 || m_path[1] != QLatin1Char(':')) {
        m_driveFreeText.clear();
        m_driveTotalText.clear();
        m_driveUsedRatio = 0.0;
        emit driveStatsChanged();
        return;
    }

    const QString root = m_path.left(2) + QLatin1Char('\\');
    ULARGE_INTEGER freeAvail{}, totalBytes{}, totalFree{};
    if (GetDiskFreeSpaceExW(reinterpret_cast<const wchar_t *>(root.utf16()),
                            &freeAvail, &totalBytes, &totalFree) && totalBytes.QuadPart > 0) {
        m_driveFreeText = formatBytes(static_cast<qint64>(freeAvail.QuadPart));
        m_driveTotalText = formatBytes(static_cast<qint64>(totalBytes.QuadPart));
        const double used = static_cast<double>(totalBytes.QuadPart - freeAvail.QuadPart);
        m_driveUsedRatio = std::clamp(used / static_cast<double>(totalBytes.QuadPart), 0.0, 1.0);
    } else {
        m_driveFreeText = QStringLiteral("--");
        m_driveTotalText = QStringLiteral("--");
        m_driveUsedRatio = 0.0;
    }
    emit driveStatsChanged();
}

void FastDirModel::recalculateSelectionStats() {
    qint64 total = 0;
    for (const auto &e : m_visibleEntries) {
        if (m_selectedPaths.contains(e.path) && !e.isDir && e.size > 0) {
            total += e.size;
        }
    }
    m_selectedTotalBytes = total;
}

void FastDirModel::startWatcher(const QString &dirPath) {
    stopWatcher();
    if (dirPath.isEmpty()) return;

    HANDLE stopEv = CreateEventW(nullptr, TRUE, FALSE, nullptr);
    m_watcherStopEvent = stopEv;

    m_watcherThread = std::thread([this, dirPath, stopEv]() {
        HANDLE hDir = CreateFileW(
            reinterpret_cast<const wchar_t *>(dirPath.utf16()),
            FILE_LIST_DIRECTORY,
            FILE_SHARE_READ | FILE_SHARE_WRITE | FILE_SHARE_DELETE,
            nullptr,
            OPEN_EXISTING,
            FILE_FLAG_BACKUP_SEMANTICS | FILE_FLAG_OVERLAPPED,
            nullptr);
        if (hDir == INVALID_HANDLE_VALUE) {
            return;
        }

        HANDLE ioEv = CreateEventW(nullptr, TRUE, FALSE, nullptr);
        alignas(4) BYTE buf[8192];

        while (true) {
            ResetEvent(ioEv);
            OVERLAPPED ov{};
            ov.hEvent = ioEv;
            DWORD bytesReturned = 0;
            const BOOL ok = ReadDirectoryChangesW(
                hDir, buf, sizeof(buf), FALSE,
                FILE_NOTIFY_CHANGE_FILE_NAME | FILE_NOTIFY_CHANGE_DIR_NAME |
                FILE_NOTIFY_CHANGE_SIZE | FILE_NOTIFY_CHANGE_LAST_WRITE,
                &bytesReturned, &ov, nullptr);
            if (!ok) break;

            HANDLE handles[2] = {stopEv, ioEv};
            const DWORD waitRes = WaitForMultipleObjects(2, handles, FALSE, INFINITE);
            if (waitRes == WAIT_OBJECT_0) {
                CancelIoEx(hDir, &ov);
                break;
            }
            if (waitRes == WAIT_OBJECT_0 + 1) {
                DWORD transferred = 0;
                if (GetOverlappedResult(hDir, &ov, &transferred, FALSE) && transferred > 0) {
                    QMetaObject::invokeMethod(this, [this]() {
                        m_watchDebounce.start();
                    }, Qt::QueuedConnection);
                }
            } else {
                break;
            }
        }

        CloseHandle(ioEv);
        CloseHandle(hDir);
    });
}

void FastDirModel::stopWatcher() {
    if (m_watcherStopEvent) {
        SetEvent(static_cast<HANDLE>(m_watcherStopEvent));
    }
    if (m_watcherThread.joinable()) {
        m_watcherThread.join();
    }
    if (m_watcherStopEvent) {
        CloseHandle(static_cast<HANDLE>(m_watcherStopEvent));
        m_watcherStopEvent = nullptr;
    }
}

void FastDirModel::setLastError(const QString &err) {
    if (m_lastError == err) return;
    m_lastError = err;
    emit lastErrorChanged();
}
