#include "FileOpsQueue.h"
#include "FastDirModel.h"

#include <QDir>
#include <QElapsedTimer>
#include <QFileInfo>
#include <QMetaObject>
#include <QMutexLocker>
#include <QProcess>
#include <QSet>
#include <algorithm>
#include <cstring>
#include <windows.h>
#include <shellapi.h>
#include <shlobj.h>

namespace {

bool deleteDirectoryRecursiveWin32(const QString &dirPath, std::atomic<bool> &cancelFlag) {
    QString pat = dirPath;
    if (!pat.endsWith(QLatin1Char('\\'))) pat.append(QLatin1Char('\\'));
    pat.append(QLatin1Char('*'));

    WIN32_FIND_DATAW ffd{};
    HANDLE h = FindFirstFileExW(reinterpret_cast<const wchar_t *>(pat.utf16()),
                                FindExInfoBasic, &ffd, FindExSearchNameMatch, nullptr, FIND_FIRST_EX_LARGE_FETCH);
    if (h != INVALID_HANDLE_VALUE) {
        const QString prefix = dirPath.endsWith(QLatin1Char('\\')) ? dirPath : (dirPath + QLatin1Char('\\'));
        do {
            if (cancelFlag.load()) {
                FindClose(h);
                return false;
            }
            const wchar_t *fn = ffd.cFileName;
            if (fn[0] == L'.' && (fn[1] == L'\0' || (fn[1] == L'.' && fn[2] == L'\0'))) continue;
            const QString child = prefix + QString::fromWCharArray(fn);
            if (ffd.dwFileAttributes & FILE_ATTRIBUTE_READONLY) {
                SetFileAttributesW(reinterpret_cast<const wchar_t *>(child.utf16()),
                                   ffd.dwFileAttributes & ~FILE_ATTRIBUTE_READONLY);
            }
            if ((ffd.dwFileAttributes & FILE_ATTRIBUTE_DIRECTORY) && !(ffd.dwFileAttributes & FILE_ATTRIBUTE_REPARSE_POINT)) {
                deleteDirectoryRecursiveWin32(child, cancelFlag);
            } else if (ffd.dwFileAttributes & FILE_ATTRIBUTE_DIRECTORY) {
                RemoveDirectoryW(reinterpret_cast<const wchar_t *>(child.utf16()));
            } else {
                DeleteFileW(reinterpret_cast<const wchar_t *>(child.utf16()));
            }
        } while (FindNextFileW(h, &ffd));
        FindClose(h);
    }
    return RemoveDirectoryW(reinterpret_cast<const wchar_t *>(dirPath.utf16())) != FALSE;
}

bool recycleListWin32(const QStringList &paths) {
    if (paths.isEmpty()) return true;
    std::wstring doubleNull;
    for (const QString &p : paths) {
        const QString norm = FastDirModel::normalizePath(p);
        if (norm.isEmpty()) continue;
        doubleNull.append(reinterpret_cast<const wchar_t *>(norm.utf16()), norm.size());
        doubleNull.push_back(L'\0');
    }
    if (doubleNull.empty()) return true;
    doubleNull.push_back(L'\0');

    SHFILEOPSTRUCTW op{};
    op.wFunc = FO_DELETE;
    op.pFrom = doubleNull.c_str();
    op.fFlags = FOF_ALLOWUNDO | FOF_NOCONFIRMATION | FOF_SILENT;
    return SHFileOperationW(&op) == 0;
}

qint64 measurePathBytesRecursive(const QString &path, int depth = 0) {
    if (depth > 20) return 0;
    const DWORD attrs = GetFileAttributesW(reinterpret_cast<const wchar_t *>(path.utf16()));
    if (attrs == INVALID_FILE_ATTRIBUTES) return 0;
    if (!(attrs & FILE_ATTRIBUTE_DIRECTORY)) {
        WIN32_FILE_ATTRIBUTE_DATA fad{};
        if (GetFileAttributesExW(reinterpret_cast<const wchar_t *>(path.utf16()), GetFileExInfoStandard, &fad)) {
            return (static_cast<qint64>(fad.nFileSizeHigh) << 32) | fad.nFileSizeLow;
        }
        return 0;
    }
    if (attrs & FILE_ATTRIBUTE_REPARSE_POINT) return 0;

    QString pat = path;
    if (!pat.endsWith(QLatin1Char('\\'))) pat.append(QLatin1Char('\\'));
    pat.append(QLatin1Char('*'));

    WIN32_FIND_DATAW ffd{};
    HANDLE h = FindFirstFileExW(reinterpret_cast<const wchar_t *>(pat.utf16()),
                                FindExInfoBasic, &ffd, FindExSearchNameMatch, nullptr, FIND_FIRST_EX_LARGE_FETCH);
    if (h == INVALID_HANDLE_VALUE) return 0;

    qint64 total = 0;
    const QString prefix = path.endsWith(QLatin1Char('\\')) ? path : (path + QLatin1Char('\\'));
    do {
        const wchar_t *fn = ffd.cFileName;
        if (fn[0] == L'.' && (fn[1] == L'\0' || (fn[1] == L'.' && fn[2] == L'\0'))) continue;
        if (ffd.dwFileAttributes & FILE_ATTRIBUTE_DIRECTORY) {
            if (!(ffd.dwFileAttributes & FILE_ATTRIBUTE_REPARSE_POINT)) {
                total += measurePathBytesRecursive(prefix + QString::fromWCharArray(fn), depth + 1);
            }
        } else {
            total += (static_cast<qint64>(ffd.nFileSizeHigh) << 32) | ffd.nFileSizeLow;
        }
    } while (FindNextFileW(h, &ffd));
    FindClose(h);
    return total;
}

bool writeWindowsClipboardFiles(const QStringList &paths, bool isCut) {
    if (paths.isEmpty()) return false;
    std::wstring multi;
    for (const QString &raw : paths) {
        const QString norm = FastDirModel::normalizePath(raw);
        if (norm.isEmpty()) continue;
        multi.append(reinterpret_cast<const wchar_t *>(norm.utf16()), norm.size());
        multi.push_back(L'\0');
    }
    if (multi.empty()) return false;
    multi.push_back(L'\0');

    const SIZE_T dropSize = sizeof(DROPFILES) + multi.size() * sizeof(wchar_t);
    HGLOBAL hDrop = GlobalAlloc(GHND, dropSize);
    if (!hDrop) return false;
    if (void *ptr = GlobalLock(hDrop)) {
        auto *df = static_cast<DROPFILES *>(ptr);
        df->pFiles = sizeof(DROPFILES);
        df->fWide = TRUE;
        std::memcpy(static_cast<char *>(ptr) + sizeof(DROPFILES), multi.data(), multi.size() * sizeof(wchar_t));
        GlobalUnlock(hDrop);
    }

    HGLOBAL hEffect = GlobalAlloc(GHND, sizeof(DWORD));
    if (hEffect) {
        if (void *ptr = GlobalLock(hEffect)) {
            *static_cast<DWORD *>(ptr) = isCut ? DROPEFFECT_MOVE : DROPEFFECT_COPY;
            GlobalUnlock(hEffect);
        }
    }

    if (!OpenClipboard(nullptr)) {
        GlobalFree(hDrop);
        if (hEffect) GlobalFree(hEffect);
        return false;
    }
    EmptyClipboard();
    const bool ok = SetClipboardData(CF_HDROP, hDrop) != nullptr;
    if (!ok) GlobalFree(hDrop);

    const UINT fmtDropEffect = RegisterClipboardFormatW(CFSTR_PREFERREDDROPEFFECT);
    if (hEffect && fmtDropEffect != 0) {
        if (!SetClipboardData(fmtDropEffect, hEffect)) {
            GlobalFree(hEffect);
        }
    } else if (hEffect) {
        GlobalFree(hEffect);
    }
    CloseClipboard();
    return ok;
}

bool readWindowsClipboardFiles(QStringList &outPaths, bool &outIsCut) {
    outPaths.clear();
    outIsCut = false;
    if (!IsClipboardFormatAvailable(CF_HDROP)) return false;
    if (!OpenClipboard(nullptr)) return false;

    if (HANDLE hDrop = GetClipboardData(CF_HDROP)) {
        auto *drop = static_cast<HDROP>(hDrop);
        const UINT count = DragQueryFileW(drop, 0xFFFFFFFFu, nullptr, 0);
        for (UINT i = 0; i < count; ++i) {
            const UINT len = DragQueryFileW(drop, i, nullptr, 0);
            if (len > 0) {
                std::wstring buf(len + 1, L'\0');
                DragQueryFileW(drop, i, buf.data(), len + 1);
                outPaths.push_back(QString::fromWCharArray(buf.c_str()));
            }
        }
    }

    const UINT fmtDropEffect = RegisterClipboardFormatW(CFSTR_PREFERREDDROPEFFECT);
    if (fmtDropEffect != 0 && IsClipboardFormatAvailable(fmtDropEffect)) {
        if (HANDLE hEff = GetClipboardData(fmtDropEffect)) {
            if (void *ptr = GlobalLock(hEff)) {
                const DWORD eff = *static_cast<DWORD *>(ptr);
                outIsCut = (eff & DROPEFFECT_MOVE) != 0;
                GlobalUnlock(hEff);
            }
        }
    }

    CloseClipboard();
    return !outPaths.isEmpty();
}

} // namespace

FileOpsQueue::FileOpsQueue(QObject *parent)
    : QObject(parent) {
    m_worker = std::thread(&FileOpsQueue::workerLoop, this);
}

FileOpsQueue::~FileOpsQueue() {
    m_stop.store(true);
    m_cancelFlag.store(true);
    {
        QMutexLocker lk(&m_conflictMtx);
        m_conflictReply = ConflictCancel;
        m_conflictCv.wakeAll();
    }
    {
        QMutexLocker lk(&m_mtx);
        m_queue.clear();
        m_cv.wakeAll();
    }
    if (m_worker.joinable()) m_worker.join();
}

bool FileOpsQueue::hasClipboardFiles() const {
    return IsClipboardFormatAvailable(CF_HDROP) != FALSE;
}

bool FileOpsQueue::clipboardIsCut() const {
    QStringList dummy;
    bool cut = false;
    readWindowsClipboardFiles(dummy, cut);
    return cut;
}

bool FileOpsQueue::copyToClipboard(const QStringList &paths) {
    const bool ok = writeWindowsClipboardFiles(paths, false);
    emit clipboardChanged();
    return ok;
}

bool FileOpsQueue::cutToClipboard(const QStringList &paths) {
    const bool ok = writeWindowsClipboardFiles(paths, true);
    emit clipboardChanged();
    return ok;
}

bool FileOpsQueue::pasteFromClipboard(const QString &destDir) {
    QStringList src;
    bool isCut = false;
    if (!readWindowsClipboardFiles(src, isCut) || destDir.isEmpty()) {
        return false;
    }
    if (isCut) {
        moveFiles(src, destDir);
    } else {
        copyFiles(src, destDir);
    }
    return true;
}

void FileOpsQueue::copyFiles(const QStringList &sources, const QString &destDir) {
    if (sources.isEmpty() || destDir.isEmpty()) return;
    Job j;
    j.kind = JobKind::Copy;
    j.label = QStringLiteral("COPYING %1 ITEM(S)").arg(sources.size());
    j.sources = sources;
    j.destDir = FastDirModel::normalizePath(destDir);
    enqueueJob(std::move(j));
}

void FileOpsQueue::moveFiles(const QStringList &sources, const QString &destDir) {
    if (sources.isEmpty() || destDir.isEmpty()) return;
    Job j;
    j.kind = JobKind::Move;
    j.label = QStringLiteral("MOVING %1 ITEM(S)").arg(sources.size());
    j.sources = sources;
    j.destDir = FastDirModel::normalizePath(destDir);
    enqueueJob(std::move(j));
}

void FileOpsQueue::duplicateFiles(const QStringList &sources) {
    if (sources.isEmpty()) return;
    Job j;
    j.kind = JobKind::Duplicate;
    j.label = QStringLiteral("DUPLICATING %1 ITEM(S)").arg(sources.size());
    j.sources = sources;
    enqueueJob(std::move(j));
}

void FileOpsQueue::recycleFiles(const QStringList &paths) {
    if (paths.isEmpty()) return;
    Job j;
    j.kind = JobKind::Recycle;
    j.label = QStringLiteral("RECYCLING %1 ITEM(S)").arg(paths.size());
    j.sources = paths;
    enqueueJob(std::move(j));
}

void FileOpsQueue::permanentDeleteFiles(const QStringList &paths) {
    if (paths.isEmpty()) return;
    Job j;
    j.kind = JobKind::PermanentDelete;
    j.label = QStringLiteral("SHREDDING %1 ITEM(S)").arg(paths.size());
    j.sources = paths;
    enqueueJob(std::move(j));
}

void FileOpsQueue::compressToZip(const QStringList &sources, const QString &zipFilePath) {
    if (sources.isEmpty() || zipFilePath.isEmpty()) return;
    Job j;
    j.kind = JobKind::CompressZip;
    j.label = QStringLiteral("COMPRESSING TO ZIP");
    j.sources = sources;
    j.destDir = FastDirModel::normalizePath(zipFilePath);
    enqueueJob(std::move(j));
}

void FileOpsQueue::extractArchive(const QString &archivePath, const QString &destDir) {
    if (archivePath.isEmpty() || destDir.isEmpty()) return;
    Job j;
    j.kind = JobKind::ExtractArchive;
    j.label = QStringLiteral("EXTRACTING ARCHIVE");
    j.sources = {FastDirModel::normalizePath(archivePath)};
    j.destDir = FastDirModel::normalizePath(destDir);
    enqueueJob(std::move(j));
}

void FileOpsQueue::executeBatchRename(const QVariantList &pairs) {
    if (pairs.isEmpty()) return;
    Job j;
    j.kind = JobKind::BatchRename;
    j.label = QStringLiteral("BATCH RENAMING %1 ITEM(S)").arg(pairs.size());
    j.renamePairs = pairs;
    enqueueJob(std::move(j));
}

void FileOpsQueue::recordRenameUndo(const QString &oldPath, const QString &newPath) {
    UndoRecord rec;
    rec.description = QStringLiteral("Rename %1").arg(QFileInfo(newPath).fileName());
    rec.steps.push_back(UndoStep{UndoStep::Kind::RenameBack, newPath, oldPath});
    rec.affectedDirs = {QFileInfo(newPath).absolutePath()};
    m_undoStack.push_back(std::move(rec));
    if (m_undoStack.size() > 30) m_undoStack.erase(m_undoStack.begin());
    emit undoChanged();
}

void FileOpsQueue::recordNewFolderUndo(const QString &folderPath) {
    UndoRecord rec;
    rec.description = QStringLiteral("New Folder %1").arg(QFileInfo(folderPath).fileName());
    rec.steps.push_back(UndoStep{UndoStep::Kind::RemoveEmptyDir, folderPath, QString()});
    rec.affectedDirs = {QFileInfo(folderPath).absolutePath()};
    m_undoStack.push_back(std::move(rec));
    if (m_undoStack.size() > 30) m_undoStack.erase(m_undoStack.begin());
    emit undoChanged();
}

void FileOpsQueue::resolveConflict(int choice, bool applyToAll) {
    QMutexLocker lk(&m_conflictMtx);
    m_conflictReply = choice;
    if (applyToAll) {
        m_conflictApplyAllChoice = choice;
    }
    m_conflictActive = false;
    m_conflictCv.wakeAll();
    emit conflictChanged();
}

void FileOpsQueue::cancelCurrent() {
    m_cancelFlag.store(true);
    QMutexLocker lk(&m_conflictMtx);
    if (m_conflictActive) {
        m_conflictReply = ConflictCancel;
        m_conflictActive = false;
        m_conflictCv.wakeAll();
        emit conflictChanged();
    }
}

void FileOpsQueue::undo() {
    if (m_undoStack.empty()) return;
    UndoRecord rec = std::move(m_undoStack.back());
    m_undoStack.pop_back();
    emit undoChanged();

    Job j;
    j.kind = JobKind::Undo;
    j.label = QStringLiteral("UNDOING: %1").arg(rec.description);
    j.undoRecord = std::move(rec);
    enqueueJob(std::move(j));
}

void FileOpsQueue::enqueueJob(Job job) {
    QMutexLocker lk(&m_mtx);
    m_queue.push_back(std::move(job));
    m_cv.wakeOne();
}

void FileOpsQueue::emitProgress(bool busy, const QString &label, const QString &item, int done, int total, qreal pct, const QString &speed) {
    QMetaObject::invokeMethod(this, [this, busy, label, item, done, total, pct, speed]() {
        m_busy = busy;
        m_jobLabel = label;
        m_currentItem = item;
        m_doneItems = done;
        m_totalItems = total;
        m_percent = std::clamp(pct, 0.0, 1.0);
        m_speedText = speed;
        emit progressChanged();
    }, Qt::QueuedConnection);
}

QString FileOpsQueue::makeUniqueTarget(const QString &desiredPath) {
    if (GetFileAttributesW(reinterpret_cast<const wchar_t *>(desiredPath.utf16())) == INVALID_FILE_ATTRIBUTES) {
        return desiredPath;
    }
    const QFileInfo fi(desiredPath);
    const QString dir = fi.absolutePath();
    const bool isDir = fi.isDir();
    const QString base = isDir ? fi.fileName() : fi.completeBaseName();
    const QString ext = (!isDir && !fi.suffix().isEmpty()) ? (QLatin1Char('.') + fi.suffix()) : QString();

    for (int n = 1; n < 9999; ++n) {
        const QString cand = FastDirModel::normalizePath(
            QStringLiteral("%1\\%2 (%3)%4").arg(dir, base).arg(n).arg(ext));
        if (GetFileAttributesW(reinterpret_cast<const wchar_t *>(cand.utf16())) == INVALID_FILE_ATTRIBUTES) {
            return cand;
        }
    }
    return desiredPath;
}

qint64 FileOpsQueue::measureTotalBytes(const QStringList &paths) {
    qint64 total = 0;
    for (const QString &p : paths) {
        total += measurePathBytesRecursive(p);
    }
    return total;
}

int FileOpsQueue::askConflict(const QString &src, const QString &dst) {
    QMutexLocker lk(&m_conflictMtx);
    if (m_conflictApplyAllChoice != ConflictPending) {
        return m_conflictApplyAllChoice;
    }
    m_conflictReply = ConflictPending;
    m_conflictActive = true;
    m_conflictSource = src;
    m_conflictDest = dst;
    QMetaObject::invokeMethod(this, [this]() { emit conflictChanged(); }, Qt::QueuedConnection);

    while (!m_stop.load() && !m_cancelFlag.load() && m_conflictReply == ConflictPending) {
        m_conflictCv.wait(&m_conflictMtx, 100);
    }
    const int choice = m_cancelFlag.load() ? ConflictCancel : m_conflictReply;
    m_conflictActive = false;
    QMetaObject::invokeMethod(this, [this]() { emit conflictChanged(); }, Qt::QueuedConnection);
    return choice;
}

bool FileOpsQueue::copySingleFileWithProgress(const QString &src, const QString &dst,
                                              qint64 &doneBytes, qint64 totalBytes, qint64 startMs) {
    if (m_cancelFlag.load()) return false;
    BOOL cancelBool = FALSE;

    struct CbData {
        FileOpsQueue *q;
        std::atomic<bool> *cancelFlag;
        QString label;
        QString name;
        qint64 baseDone;
        qint64 total;
        qint64 startMs;
        qint64 lastMs;
    } data{this, &m_cancelFlag, m_jobLabel, QFileInfo(src).fileName(), doneBytes, std::max<qint64>(1, totalBytes), startMs, 0};

    auto cb = [](LARGE_INTEGER, LARGE_INTEGER transferred, LARGE_INTEGER, LARGE_INTEGER,
                 DWORD, DWORD, HANDLE, HANDLE, LPVOID lpData) -> DWORD {
        auto *d = static_cast<CbData *>(lpData);
        if (d->cancelFlag->load()) return PROGRESS_CANCEL;
        const qint64 now = GetTickCount64();
        if (now - d->lastMs >= 60) {
            d->lastMs = now;
            const qint64 curDone = d->baseDone + transferred.QuadPart;
            const qreal pct = std::clamp(double(curDone) / double(d->total), 0.0, 1.0);
            const double sec = std::max(0.05, (now - d->startMs) / 1000.0);
            const double mbps = (curDone / (1024.0 * 1024.0)) / sec;
            const QString spd = QStringLiteral("%1 MB/s").arg(mbps, 0, 'f', mbps < 10.0 ? 1 : 0);
            d->q->emitProgress(true, d->label, d->name, d->q->m_doneItems, d->q->m_totalItems, pct, spd);
        }
        return PROGRESS_CONTINUE;
    };

    const BOOL ok = CopyFileExW(
        reinterpret_cast<const wchar_t *>(src.utf16()),
        reinterpret_cast<const wchar_t *>(dst.utf16()),
        cb, &data, &cancelBool, 0);

    if (ok) {
        WIN32_FILE_ATTRIBUTE_DATA fad{};
        if (GetFileAttributesExW(reinterpret_cast<const wchar_t *>(src.utf16()), GetFileExInfoStandard, &fad)) {
            doneBytes += (static_cast<qint64>(fad.nFileSizeHigh) << 32) | fad.nFileSizeLow;
        }
    }
    return ok != FALSE;
}

bool FileOpsQueue::copyEntryRecursive(const QString &src, const QString &dst, bool isMove,
                                      qint64 &doneBytes, qint64 totalBytes, qint64 startMs,
                                      std::vector<UndoStep> &undoSteps) {
    if (m_cancelFlag.load()) return false;
    const DWORD attrs = GetFileAttributesW(reinterpret_cast<const wchar_t *>(src.utf16()));
    if (attrs == INVALID_FILE_ATTRIBUTES) return false;

    QString target = dst;
    const bool dstExists = GetFileAttributesW(reinterpret_cast<const wchar_t *>(target.utf16())) != INVALID_FILE_ATTRIBUTES;
    if (dstExists) {
        if (src.compare(target, Qt::CaseInsensitive) == 0) {
            if (isMove) return true; // Moving onto itself -> no-op
            target = makeUniqueTarget(target);
        } else {
            const int choice = askConflict(src, target);
            if (choice == ConflictSkip) return true;
            if (choice == ConflictCancel) {
                m_cancelFlag.store(true);
                return false;
            }
            if (choice == ConflictKeepBoth) {
                target = makeUniqueTarget(target);
            }
        }
    }

    // Fast O(1) same-volume rename for Move!
    if (isMove && src.size() >= 2 && target.size() >= 2 &&
        src[0].toUpper() == target[0].toUpper() && src[1] == QLatin1Char(':') && target[1] == QLatin1Char(':')) {
        if (MoveFileExW(reinterpret_cast<const wchar_t *>(src.utf16()),
                        reinterpret_cast<const wchar_t *>(target.utf16()),
                        MOVEFILE_REPLACE_EXISTING)) {
            undoSteps.push_back(UndoStep{UndoStep::Kind::MoveBack, target, src});
            return true;
        }
    }

    if (attrs & FILE_ATTRIBUTE_DIRECTORY) {
        CreateDirectoryW(reinterpret_cast<const wchar_t *>(target.utf16()), nullptr);
        QString pat = src;
        if (!pat.endsWith(QLatin1Char('\\'))) pat.append(QLatin1Char('\\'));
        pat.append(QLatin1Char('*'));

        WIN32_FIND_DATAW ffd{};
        HANDLE h = FindFirstFileExW(reinterpret_cast<const wchar_t *>(pat.utf16()),
                                    FindExInfoBasic, &ffd, FindExSearchNameMatch, nullptr, FIND_FIRST_EX_LARGE_FETCH);
        bool allOk = true;
        if (h != INVALID_HANDLE_VALUE) {
            const QString srcPre = src.endsWith(QLatin1Char('\\')) ? src : (src + QLatin1Char('\\'));
            const QString dstPre = target.endsWith(QLatin1Char('\\')) ? target : (target + QLatin1Char('\\'));
            do {
                if (m_cancelFlag.load()) { allOk = false; break; }
                const wchar_t *fn = ffd.cFileName;
                if (fn[0] == L'.' && (fn[1] == L'\0' || (fn[1] == L'.' && fn[2] == L'\0'))) continue;
                const QString name = QString::fromWCharArray(fn);
                std::vector<UndoStep> dummy;
                if (!copyEntryRecursive(srcPre + name, dstPre + name, false, doneBytes, totalBytes, startMs, dummy)) {
                    allOk = false;
                }
            } while (FindNextFileW(h, &ffd));
            FindClose(h);
        }
        if (allOk) {
            if (isMove) {
                deleteDirectoryRecursiveWin32(src, m_cancelFlag);
                undoSteps.push_back(UndoStep{UndoStep::Kind::MoveBack, target, src});
            } else {
                undoSteps.push_back(UndoStep{UndoStep::Kind::DeleteCreated, target, QString()});
            }
        }
        return allOk;
    }

    const bool ok = copySingleFileWithProgress(src, target, doneBytes, totalBytes, startMs);
    if (ok) {
        if (isMove) {
            DeleteFileW(reinterpret_cast<const wchar_t *>(src.utf16()));
            undoSteps.push_back(UndoStep{UndoStep::Kind::MoveBack, target, src});
        } else {
            undoSteps.push_back(UndoStep{UndoStep::Kind::DeleteCreated, target, QString()});
        }
    }
    return ok;
}

void FileOpsQueue::workerLoop() {
    while (!m_stop.load()) {
        Job job;
        {
            QMutexLocker lk(&m_mtx);
            while (!m_stop.load() && m_queue.empty()) {
                m_cv.wait(&m_mtx, 100);
            }
            if (m_stop.load()) break;
            job = std::move(m_queue.front());
            m_queue.pop_front();
        }
        runJob(job);
    }
}

void FileOpsQueue::runJob(const Job &job) {
    m_cancelFlag.store(false);
    {
        QMutexLocker lk(&m_conflictMtx);
        m_conflictApplyAllChoice = ConflictPending;
    }

    const qint64 startMs = GetTickCount64();
    const int totalItems = (job.kind == JobKind::BatchRename) ? job.renamePairs.size()
                         : (job.kind == JobKind::Undo ? static_cast<int>(job.undoRecord.steps.size()) : job.sources.size());

    emitProgress(true, job.label, QString(), 0, totalItems, 0.02, QString());

    bool allOk = true;
    QString summary;
    QSet<QString> dirs;
    std::vector<UndoStep> undoSteps;

    if (job.kind == JobKind::Copy || job.kind == JobKind::Move || job.kind == JobKind::Duplicate) {
        const qint64 totalBytes = std::max<qint64>(1, measureTotalBytes(job.sources));
        qint64 doneBytes = 0;
        const bool isMove = (job.kind == JobKind::Move);

        for (int i = 0; i < job.sources.size(); ++i) {
            if (m_cancelFlag.load()) { allOk = false; break; }
            const QString src = FastDirModel::normalizePath(job.sources[i]);
            const QFileInfo fi(src);
            const QString targetDir = (job.kind == JobKind::Duplicate) ? fi.absolutePath() : job.destDir;
            QString dst = targetDir.endsWith(QLatin1Char('\\'))
                ? (targetDir + fi.fileName())
                : (targetDir + QLatin1Char('\\') + fi.fileName());
            if (job.kind == JobKind::Duplicate) {
                dst = makeUniqueTarget(dst);
            }

            dirs.insert(FastDirModel::normalizePath(fi.absolutePath()));
            dirs.insert(FastDirModel::normalizePath(targetDir));
            emitProgress(true, job.label, fi.fileName(), i, totalItems,
                         std::clamp(double(doneBytes) / double(totalBytes), 0.0, 0.99), m_speedText);

            if (!copyEntryRecursive(src, dst, isMove, doneBytes, totalBytes, startMs, undoSteps)) {
                allOk = false;
            }
        }
        if (m_cancelFlag.load()) {
            summary = QStringLiteral("Operation cancelled");
        } else {
            summary = isMove
                ? QStringLiteral("Moved %1 item(s)").arg(job.sources.size())
                : (job.kind == JobKind::Duplicate
                    ? QStringLiteral("Duplicated %1 item(s)").arg(job.sources.size())
                    : QStringLiteral("Copied %1 item(s)").arg(job.sources.size()));
        }
    } else if (job.kind == JobKind::Recycle) {
        for (const QString &s : job.sources) dirs.insert(FastDirModel::normalizePath(QFileInfo(s).absolutePath()));
        allOk = recycleListWin32(job.sources);
        summary = allOk ? QStringLiteral("Recycled %1 item(s)").arg(job.sources.size())
                        : QStringLiteral("Recycle failed");
    } else if (job.kind == JobKind::PermanentDelete) {
        for (int i = 0; i < job.sources.size(); ++i) {
            if (m_cancelFlag.load()) { allOk = false; break; }
            const QString p = FastDirModel::normalizePath(job.sources[i]);
            dirs.insert(FastDirModel::normalizePath(QFileInfo(p).absolutePath()));
            emitProgress(true, job.label, QFileInfo(p).fileName(), i, totalItems, double(i) / std::max(1, totalItems), QString());
            const DWORD attrs = GetFileAttributesW(reinterpret_cast<const wchar_t *>(p.utf16()));
            if (attrs == INVALID_FILE_ATTRIBUTES) continue;
            if (attrs & FILE_ATTRIBUTE_READONLY) {
                SetFileAttributesW(reinterpret_cast<const wchar_t *>(p.utf16()), attrs & ~FILE_ATTRIBUTE_READONLY);
            }
            if ((attrs & FILE_ATTRIBUTE_DIRECTORY) && !(attrs & FILE_ATTRIBUTE_REPARSE_POINT)) {
                if (!deleteDirectoryRecursiveWin32(p, m_cancelFlag)) allOk = false;
            } else if (attrs & FILE_ATTRIBUTE_DIRECTORY) {
                if (!RemoveDirectoryW(reinterpret_cast<const wchar_t *>(p.utf16()))) allOk = false;
            } else {
                if (!DeleteFileW(reinterpret_cast<const wchar_t *>(p.utf16()))) allOk = false;
            }
        }
        summary = allOk ? QStringLiteral("Permanently deleted %1 item(s)").arg(job.sources.size())
                        : QStringLiteral("Permanent delete finished with errors");
    } else if (job.kind == JobKind::CompressZip) {
        const QString baseDir = QFileInfo(job.sources.first()).absolutePath();
        dirs.insert(FastDirModel::normalizePath(QFileInfo(job.destDir).absolutePath()));
        QStringList args = {QStringLiteral("-a"), QStringLiteral("-c"), QStringLiteral("-f"), job.destDir, QStringLiteral("-C"), baseDir};
        for (const QString &s : job.sources) {
            args.push_back(QFileInfo(s).fileName());
        }
        emitProgress(true, job.label, QFileInfo(job.destDir).fileName(), 0, 1, 0.45, QStringLiteral("ZIP"));
        QProcess proc;
        proc.start(QStringLiteral("tar.exe"), args);
        allOk = proc.waitForFinished(180000) && proc.exitCode() == 0;
        if (allOk) {
            undoSteps.push_back(UndoStep{UndoStep::Kind::DeleteCreated, job.destDir, QString()});
            summary = QStringLiteral("Created %1").arg(QFileInfo(job.destDir).fileName());
        } else {
            summary = QStringLiteral("ZIP compression failed");
        }
    } else if (job.kind == JobKind::ExtractArchive) {
        const QString arc = job.sources.first();
        CreateDirectoryW(reinterpret_cast<const wchar_t *>(job.destDir.utf16()), nullptr);
        dirs.insert(FastDirModel::normalizePath(job.destDir));
        dirs.insert(FastDirModel::normalizePath(QFileInfo(arc).absolutePath()));
        emitProgress(true, job.label, QFileInfo(arc).fileName(), 0, 1, 0.45, QStringLiteral("EXTRACT"));
        QProcess proc;
        proc.start(QStringLiteral("tar.exe"), {QStringLiteral("-xf"), arc, QStringLiteral("-C"), job.destDir});
        allOk = proc.waitForFinished(180000) && proc.exitCode() == 0;
        summary = allOk ? QStringLiteral("Extracted %1").arg(QFileInfo(arc).fileName())
                        : QStringLiteral("Archive extraction failed");
    } else if (job.kind == JobKind::BatchRename) {
        int done = 0;
        for (int i = 0; i < job.renamePairs.size(); ++i) {
            if (m_cancelFlag.load()) { allOk = false; break; }
            const QVariantMap m = job.renamePairs[i].toMap();
            const QString oldP = FastDirModel::normalizePath(m.value(QStringLiteral("oldPath")).toString());
            const QString newP = FastDirModel::normalizePath(m.value(QStringLiteral("newPath")).toString());
            if (oldP.isEmpty() || newP.isEmpty() || oldP == newP) continue;
            dirs.insert(FastDirModel::normalizePath(QFileInfo(oldP).absolutePath()));
            if (MoveFileExW(reinterpret_cast<const wchar_t *>(oldP.utf16()),
                            reinterpret_cast<const wchar_t *>(newP.utf16()), 0)) {
                undoSteps.push_back(UndoStep{UndoStep::Kind::RenameBack, newP, oldP});
                ++done;
            } else {
                allOk = false;
            }
            emitProgress(true, job.label, QFileInfo(newP).fileName(), i + 1, totalItems, double(i + 1) / std::max(1, totalItems), QString());
        }
        summary = QStringLiteral("Batch renamed %1 item(s)").arg(done);
    } else if (job.kind == JobKind::Undo) {
        const auto &rec = job.undoRecord;
        for (const QString &d : rec.affectedDirs) dirs.insert(d);
        for (auto it = rec.steps.rbegin(); it != rec.steps.rend(); ++it) {
            if (it->kind == UndoStep::Kind::MoveBack || it->kind == UndoStep::Kind::RenameBack) {
                if (!MoveFileExW(reinterpret_cast<const wchar_t *>(it->a.utf16()),
                                 reinterpret_cast<const wchar_t *>(it->b.utf16()), 0)) {
                    allOk = false;
                }
            } else if (it->kind == UndoStep::Kind::DeleteCreated) {
                if (!recycleListWin32({it->a})) allOk = false;
            } else if (it->kind == UndoStep::Kind::RemoveEmptyDir) {
                if (!RemoveDirectoryW(reinterpret_cast<const wchar_t *>(it->a.utf16()))) allOk = false;
            }
        }
        summary = allOk ? QStringLiteral("Undid: %1").arg(rec.description)
                        : QStringLiteral("Undo partially completed");
    }

    const QStringList affectedList(dirs.begin(), dirs.end());

    // Push reversible undo record onto UI-owned undo stack
    if (!undoSteps.empty() && job.kind != JobKind::Undo) {
        UndoRecord rec;
        rec.description = summary;
        rec.steps = std::move(undoSteps);
        rec.affectedDirs = affectedList;
        QMetaObject::invokeMethod(this, [this, rec = std::move(rec)]() mutable {
            m_undoStack.push_back(std::move(rec));
            if (m_undoStack.size() > 30) m_undoStack.erase(m_undoStack.begin());
            emit undoChanged();
        }, Qt::QueuedConnection);
    }

    emitProgress(false, QString(), QString(), totalItems, totalItems, 1.0, QString());
    QMetaObject::invokeMethod(this, [this, allOk, summary, affectedList]() {
        emit operationFinished(allOk, summary, affectedList);
    }, Qt::QueuedConnection);
}
