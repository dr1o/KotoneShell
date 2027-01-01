#include "WinShellBridge.h"
#include "FastDirModel.h"

#include <QColor>
#include <QCryptographicHash>
#include <QDateTime>
#include <QDrag>
#include <QFile>
#include <QFileInfo>
#include <QFont>
#include <QImageReader>
#include <QLocale>
#include <QMetaObject>
#include <QMimeData>
#include <QPainter>
#include <QPixmap>
#include <QPolygon>
#include <QUrl>
#include <QWindow>
#include <algorithm>
#include <thread>
#include <vector>
#include <windows.h>
#include <objbase.h>
#include <shellapi.h>
#include <shlobj.h>

namespace {

qint64 walkDirSizeDeep(const std::wstring &dir, std::atomic<uint64_t> &genRef, uint64_t myGen,
                       int &folderCount, int &fileCount, int depth) {
    if (genRef.load() != myGen || depth > 24) return 0;
    std::wstring pat = dir;
    if (!pat.empty() && pat.back() != L'\\') pat.push_back(L'\\');
    pat.push_back(L'*');

    WIN32_FIND_DATAW ffd{};
    HANDLE h = FindFirstFileExW(pat.c_str(), FindExInfoBasic, &ffd, FindExSearchNameMatch, nullptr, FIND_FIRST_EX_LARGE_FETCH);
    if (h == INVALID_HANDLE_VALUE) return 0;

    qint64 total = 0;
    do {
        if (genRef.load() != myGen) {
            FindClose(h);
            return total;
        }
        const wchar_t *fn = ffd.cFileName;
        if (fn[0] == L'.' && (fn[1] == L'\0' || (fn[1] == L'.' && fn[2] == L'\0'))) continue;
        if (ffd.dwFileAttributes & FILE_ATTRIBUTE_REPARSE_POINT) continue;

        if (ffd.dwFileAttributes & FILE_ATTRIBUTE_DIRECTORY) {
            ++folderCount;
            std::wstring sub = dir;
            if (!sub.empty() && sub.back() != L'\\') sub.push_back(L'\\');
            sub.append(fn);
            total += walkDirSizeDeep(sub, genRef, myGen, folderCount, fileCount, depth + 1);
        } else {
            ++fileCount;
            total += (static_cast<qint64>(ffd.nFileSizeHigh) << 32) | ffd.nFileSizeLow;
        }
    } while (FindNextFileW(h, &ffd));
    FindClose(h);
    return total;
}

} // namespace

WinShellBridge::WinShellBridge(QObject *parent)
    : QObject(parent) {}

WinShellBridge::~WinShellBridge() {
    m_statsGen.fetch_add(1);
    m_hashGen.fetch_add(1);
}

void WinShellBridge::startNativeDrag(QObject *sourceItem, const QStringList &paths) {
    if (!sourceItem || paths.isEmpty()) return;

    QList<QUrl> urls;
    urls.reserve(paths.size());
    for (const QString &p : paths) {
        const QString norm = FastDirModel::normalizePath(p);
        if (!norm.isEmpty()) {
            urls.push_back(QUrl::fromLocalFile(norm));
        }
    }
    if (urls.isEmpty()) return;

    auto *mime = new QMimeData();
    mime->setUrls(urls);

    // Crisp P3R Kotone Pink drag badge pixmap
    const QString label = (paths.size() == 1)
        ? QFileInfo(paths.first()).fileName()
        : QStringLiteral("%1 ITEMS").arg(paths.size());
    QPixmap pm(220, 38);
    pm.fill(Qt::transparent);
    QPainter painter(&pm);
    painter.setRenderHint(QPainter::Antialiasing, true);
    painter.setPen(Qt::NoPen);
    painter.setBrush(QColor(QStringLiteral("#00F0FF")));
    painter.drawPolygon(QPolygon({QPoint(10, 0), QPoint(216, 0), QPoint(208, 34), QPoint(2, 34)}));
    painter.setBrush(QColor(QStringLiteral("#180512")));
    painter.drawPolygon(QPolygon({QPoint(12, 4), QPoint(214, 4), QPoint(206, 36), QPoint(4, 36)}));
    painter.setPen(QColor(QStringLiteral("#FFFFFF")));
    QFont f(QStringLiteral("Plus Jakarta Sans"), 10, QFont::Black);
    painter.setFont(f);
    painter.drawText(QRect(18, 6, 184, 26), Qt::AlignVCenter | Qt::AlignLeft,
                     painter.fontMetrics().elidedText(label, Qt::ElideRight, 180));
    painter.end();

    auto *drag = new QDrag(sourceItem);
    drag->setMimeData(mime);
    drag->setPixmap(pm);
    drag->setHotSpot(QPoint(14, 18));
    drag->exec(Qt::CopyAction | Qt::MoveAction, Qt::CopyAction);
}

QStringList WinShellBridge::urlsToLocalPaths(const QList<QUrl> &urls) const {
    QStringList out;
    out.reserve(urls.size());
    for (const QUrl &u : urls) {
        if (u.isLocalFile()) {
            const QString norm = FastDirModel::normalizePath(u.toLocalFile());
            if (!norm.isEmpty()) out.push_back(norm);
        }
    }
    return out;
}

bool WinShellBridge::sameDrive(const QString &pathA, const QString &pathB) const {
    if (pathA.size() < 2 || pathB.size() < 2) return false;
    return pathA[1] == QLatin1Char(':') && pathB[1] == QLatin1Char(':') &&
           pathA[0].toUpper() == pathB[0].toUpper();
}

bool WinShellBridge::showNativeContextMenu(QObject *qmlWindow, const QStringList &paths, int globalX, int globalY) {
    if (paths.isEmpty()) return false;
    auto *win = qobject_cast<QWindow *>(qmlWindow);
    HWND hwnd = win ? reinterpret_cast<HWND>(win->winId()) : GetForegroundWindow();

    const QString firstNorm = FastDirModel::normalizePath(paths.first());
    const QFileInfo firstFi(firstNorm);
    const QString parentDir = FastDirModel::normalizePath(firstFi.absolutePath());
    if (parentDir.isEmpty()) return false;

    PIDLIST_ABSOLUTE parentPidl = nullptr;
    HRESULT hr = SHParseDisplayName(reinterpret_cast<const wchar_t *>(parentDir.utf16()), nullptr, &parentPidl, 0, nullptr);
    if (FAILED(hr) || !parentPidl) return false;

    IShellFolder *parentFolder = nullptr;
    hr = SHBindToObject(nullptr, parentPidl, nullptr, IID_PPV_ARGS(&parentFolder));
    CoTaskMemFree(parentPidl);
    if (FAILED(hr) || !parentFolder) return false;

    std::vector<PITEMID_CHILD> children;
    children.reserve(paths.size());
    for (const QString &p : paths) {
        const QString name = QFileInfo(FastDirModel::normalizePath(p)).fileName();
        PITEMID_CHILD child = nullptr;
        if (SUCCEEDED(parentFolder->ParseDisplayName(hwnd, nullptr,
                                                     const_cast<LPWSTR>(reinterpret_cast<const wchar_t *>(name.utf16())),
                                                     nullptr, &child, nullptr)) && child) {
            children.push_back(child);
        }
    }

    if (children.empty()) {
        parentFolder->Release();
        return false;
    }

    IContextMenu *ctxMenu = nullptr;
    hr = parentFolder->GetUIObjectOf(hwnd, static_cast<UINT>(children.size()),
                                     const_cast<PCUITEMID_CHILD_ARRAY>(children.data()),
                                     IID_IContextMenu, nullptr, reinterpret_cast<void **>(&ctxMenu));

    for (auto *c : children) CoTaskMemFree(c);
    parentFolder->Release();

    if (FAILED(hr) || !ctxMenu) return false;

    HMENU hMenu = CreatePopupMenu();
    if (!hMenu) {
        ctxMenu->Release();
        return false;
    }

    ctxMenu->QueryContextMenu(hMenu, 0, 1, 0x7FFF, CMF_NORMAL | CMF_EXPLORE);
    POINT pt{globalX, globalY};
    if (globalX == 0 && globalY == 0) {
        GetCursorPos(&pt);
    }

    SetForegroundWindow(hwnd);
    const UINT cmd = TrackPopupMenuEx(hMenu, TPM_RETURNCMD | TPM_RIGHTBUTTON, pt.x, pt.y, hwnd, nullptr);
    if (cmd >= 1) {
        CMINVOKECOMMANDINFOEX ici{};
        ici.cbSize = sizeof(ici);
        ici.fMask = CMIC_MASK_UNICODE | CMIC_MASK_PTINVOKE;
        ici.hwnd = hwnd;
        ici.lpVerb = MAKEINTRESOURCEA(cmd - 1);
        ici.lpVerbW = MAKEINTRESOURCEW(cmd - 1);
        ici.nShow = SW_SHOWNORMAL;
        ici.ptInvoke = pt;
        ctxMenu->InvokeCommand(reinterpret_cast<LPCMINVOKECOMMANDINFO>(&ici));
    }

    DestroyMenu(hMenu);
    ctxMenu->Release();
    return cmd >= 1;
}

void WinShellBridge::showProperties(const QString &path) {
    const QString norm = FastDirModel::normalizePath(path);
    if (norm.isEmpty()) return;
    SHELLEXECUTEINFOW sei{};
    sei.cbSize = sizeof(sei);
    sei.fMask = SEE_MASK_INVOKEIDLIST;
    sei.lpVerb = L"properties";
    sei.lpFile = reinterpret_cast<const wchar_t *>(norm.utf16());
    sei.nShow = SW_SHOW;
    ShellExecuteExW(&sei);
}

void WinShellBridge::showOpenWith(const QString &path) {
    const QString norm = FastDirModel::normalizePath(path);
    if (norm.isEmpty()) return;
    OPENASINFO oai{};
    oai.pcszFile = reinterpret_cast<const wchar_t *>(norm.utf16());
    oai.oaifInFlags = OAIF_ALLOW_REGISTRATION | OAIF_EXEC;
    SHOpenWithDialog(GetForegroundWindow(), &oai);
}

void WinShellBridge::cancelStats() {
    m_statsGen.fetch_add(1);
    m_hashGen.fetch_add(1);
    if (m_statsLoading || m_statsHashing) {
        m_statsLoading = false;
        m_statsHashing = false;
        emit statsChanged();
    }
}

void WinShellBridge::inspectDeepStats(const QString &path) {
    const uint64_t gen = m_statsGen.fetch_add(1) + 1;
    m_hashGen.fetch_add(1);

    const QString norm = FastDirModel::normalizePath(path);
    if (norm.isEmpty()) return;

    m_statsPath = norm;
    m_statsName = QFileInfo(norm).fileName();
    if (m_statsName.isEmpty()) m_statsName = norm;
    m_statsLoading = true;
    m_statsHashing = false;
    m_statsSha256.clear();
    m_statsBreakdown.clear();
    m_statsDimensions.clear();
    m_statsSubFolders = 0;
    m_statsSubFiles = 0;
    emit statsChanged();

    std::thread([this, norm, gen]() {
        const QFileInfo fi(norm);
        const bool isDir = fi.isDir();
        const QString ext = isDir ? QString() : fi.suffix().toUpper();
        const QString typeLbl = isDir ? QStringLiteral("DIRECTORY") : (ext.isEmpty() ? QStringLiteral("FILE") : (ext + QStringLiteral(" FILE")));

        const QString created = fi.birthTime().isValid() ? fi.birthTime().toString(QStringLiteral("yyyy-MM-dd HH:mm:ss")) : QStringLiteral("--");
        const QString modified = fi.lastModified().isValid() ? fi.lastModified().toString(QStringLiteral("yyyy-MM-dd HH:mm:ss")) : QStringLiteral("--");
        const QString accessed = fi.lastRead().isValid() ? fi.lastRead().toString(QStringLiteral("yyyy-MM-dd HH:mm:ss")) : QStringLiteral("--");

        const DWORD attrs = GetFileAttributesW(reinterpret_cast<const wchar_t *>(norm.utf16()));
        QStringList attrTags;
        if (attrs != INVALID_FILE_ATTRIBUTES) {
            if (attrs & FILE_ATTRIBUTE_READONLY)   attrTags.push_back(QStringLiteral("READ-ONLY"));
            if (attrs & FILE_ATTRIBUTE_HIDDEN)     attrTags.push_back(QStringLiteral("HIDDEN"));
            if (attrs & FILE_ATTRIBUTE_SYSTEM)     attrTags.push_back(QStringLiteral("SYSTEM"));
            if (attrs & FILE_ATTRIBUTE_ARCHIVE)    attrTags.push_back(QStringLiteral("ARCHIVE"));
            if (attrs & FILE_ATTRIBUTE_COMPRESSED) attrTags.push_back(QStringLiteral("COMPRESSED"));
            if (attrs & FILE_ATTRIBUTE_ENCRYPTED)  attrTags.push_back(QStringLiteral("ENCRYPTED"));
        }
        if (attrTags.isEmpty()) attrTags.push_back(QStringLiteral("NORMAL"));

        QString dims;
        qint64 totalBytes = 0;
        int subFolders = 0;
        int subFiles = 0;
        QVariantList breakdown;

        if (!isDir) {
            totalBytes = fi.size();
            QImageReader ir(norm);
            const QSize sz = ir.size();
            if (sz.isValid() && sz.width() > 0 && sz.height() > 0) {
                dims = QStringLiteral("%1 × %2 px").arg(sz.width()).arg(sz.height());
            }
        } else {
            // Measure top-level children individually to build P3R HP/SP Storage Breakdown Bars!
            struct ChildBar { QString name; qint64 bytes; bool isDir; };
            std::vector<ChildBar> bars;

            QString pat = norm;
            if (!pat.endsWith(QLatin1Char('\\'))) pat.append(QLatin1Char('\\'));
            pat.append(QLatin1Char('*'));

            WIN32_FIND_DATAW ffd{};
            HANDLE h = FindFirstFileExW(reinterpret_cast<const wchar_t *>(pat.utf16()),
                                        FindExInfoBasic, &ffd, FindExSearchNameMatch, nullptr, FIND_FIRST_EX_LARGE_FETCH);
            if (h != INVALID_HANDLE_VALUE) {
                const QString prefix = norm.endsWith(QLatin1Char('\\')) ? norm : (norm + QLatin1Char('\\'));
                do {
                    if (m_statsGen.load() != gen) {
                        FindClose(h);
                        return;
                    }
                    const wchar_t *fn = ffd.cFileName;
                    if (fn[0] == L'.' && (fn[1] == L'\0' || (fn[1] == L'.' && fn[2] == L'\0'))) continue;
                    const QString cname = QString::fromWCharArray(fn);
                    const bool cDir = (ffd.dwFileAttributes & FILE_ATTRIBUTE_DIRECTORY) != 0;
                    qint64 cBytes = 0;
                    if (cDir) {
                        ++subFolders;
                        if (!(ffd.dwFileAttributes & FILE_ATTRIBUTE_REPARSE_POINT)) {
                            const QString subPath = prefix + cname;
                            const std::wstring wsub(reinterpret_cast<const wchar_t *>(subPath.utf16()), subPath.size());
                            cBytes = walkDirSizeDeep(wsub, m_statsGen, gen, subFolders, subFiles, 1);
                        }
                    } else {
                        ++subFiles;
                        cBytes = (static_cast<qint64>(ffd.nFileSizeHigh) << 32) | ffd.nFileSizeLow;
                    }
                    totalBytes += cBytes;
                    bars.push_back(ChildBar{cname, cBytes, cDir});
                } while (FindNextFileW(h, &ffd));
                FindClose(h);
            }

            std::sort(bars.begin(), bars.end(), [](const ChildBar &a, const ChildBar &b) {
                return a.bytes > b.bytes;
            });

            const qint64 denom = std::max<qint64>(1, totalBytes);
            const int showCount = std::min<int>(6, static_cast<int>(bars.size()));
            for (int i = 0; i < showCount; ++i) {
                breakdown.push_back(QVariantMap{
                    {QStringLiteral("name"), bars[i].name},
                    {QStringLiteral("isDir"), bars[i].isDir},
                    {QStringLiteral("sizeText"), FastDirModel::formatBytes(bars[i].bytes)},
                    {QStringLiteral("ratio"), std::clamp(double(bars[i].bytes) / double(denom), 0.02, 1.0)},
                    {QStringLiteral("percentText"), QStringLiteral("%1%").arg(std::round((double(bars[i].bytes) * 100.0) / double(denom)))}
                });
            }
        }

        const QString sizeTxt = FastDirModel::formatBytes(totalBytes);
        const QString exactTxt = QLocale().toString(totalBytes) + QStringLiteral(" bytes");

        QMetaObject::invokeMethod(this, [this, gen, isDir, typeLbl, sizeTxt, exactTxt, created, modified, accessed,
                                         attrTags, dims, subFolders, subFiles, breakdown]() {
            if (m_statsGen.load() != gen) return;
            m_statsIsDir = isDir;
            m_statsTypeLabel = typeLbl;
            m_statsSizeText = sizeTxt;
            m_statsExactBytes = exactTxt;
            m_statsCreated = created;
            m_statsModified = modified;
            m_statsAccessed = accessed;
            m_statsAttributes = attrTags;
            m_statsDimensions = dims;
            m_statsSubFolders = subFolders;
            m_statsSubFiles = subFiles;
            m_statsBreakdown = breakdown;
            m_statsLoading = false;
            emit statsChanged();
        }, Qt::QueuedConnection);
    }).detach();
}

void WinShellBridge::computeSha256() {
    if (m_statsPath.isEmpty() || m_statsIsDir) return;
    const uint64_t hgen = m_hashGen.fetch_add(1) + 1;
    const QString path = m_statsPath;

    m_statsHashing = true;
    m_statsSha256 = QStringLiteral("Computing SHA-256...");
    emit statsChanged();

    std::thread([this, path, hgen]() {
        QFile f(path);
        QString digest;
        if (f.open(QIODevice::ReadOnly)) {
            QCryptographicHash hash(QCryptographicHash::Sha256);
            QByteArray buf(256 * 1024, Qt::Uninitialized);
            while (!f.atEnd()) {
                if (m_hashGen.load() != hgen) return;
                const qint64 n = f.read(buf.data(), buf.size());
                if (n <= 0) break;
                hash.addData(QByteArrayView(buf.constData(), n));
            }
            digest = QString::fromLatin1(hash.result().toHex()).toUpper();
        } else {
            digest = QStringLiteral("Unable to open file");
        }

        QMetaObject::invokeMethod(this, [this, hgen, digest]() {
            if (m_hashGen.load() != hgen) return;
            m_statsHashing = false;
            m_statsSha256 = digest;
            emit statsChanged();
        }, Qt::QueuedConnection);
    }).detach();
}
