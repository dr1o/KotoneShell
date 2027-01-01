#include "FastSearchEngine.h"
#include "FastDirModel.h"

#include <QElapsedTimer>
#include <QMetaObject>
#include <QMutex>
#include <QWaitCondition>
#include <algorithm>
#include <deque>
#include <thread>
#include <vector>
#include <windows.h>

namespace {

bool wildcardMatchCI(const QString &textLower, const QString &patternLower) {
    if (!patternLower.contains(QLatin1Char('*')) && !patternLower.contains(QLatin1Char('?'))) {
        return textLower.contains(patternLower);
    }
    int ti = 0, pi = 0, starIdx = -1, matchIdx = 0;
    const int tLen = textLower.size();
    const int pLen = patternLower.size();
    while (ti < tLen) {
        if (pi < pLen && (patternLower[pi] == QLatin1Char('?') || patternLower[pi] == textLower[ti])) {
            ++ti;
            ++pi;
        } else if (pi < pLen && patternLower[pi] == QLatin1Char('*')) {
            starIdx = pi++;
            matchIdx = ti;
        } else if (starIdx != -1) {
            pi = starIdx + 1;
            ti = ++matchIdx;
        } else {
            return false;
        }
    }
    while (pi < pLen && patternLower[pi] == QLatin1Char('*')) ++pi;
    return pi == pLen;
}

QString quickCatForExt(const QString &name, bool isDir) {
    if (isDir) return QStringLiteral("folder");
    const int dot = name.lastIndexOf(QLatin1Char('.'));
    if (dot <= 0) return QStringLiteral("other");
    const QString e = name.mid(dot + 1).toLower();
    if (e == QLatin1String("png") || e == QLatin1String("jpg") || e == QLatin1String("jpeg") ||
        e == QLatin1String("webp") || e == QLatin1String("gif") || e == QLatin1String("bmp")) return QStringLiteral("image");
    if (e == QLatin1String("mp4") || e == QLatin1String("mkv") || e == QLatin1String("webm") || e == QLatin1String("mov")) return QStringLiteral("video");
    if (e == QLatin1String("mp3") || e == QLatin1String("wav") || e == QLatin1String("flac")) return QStringLiteral("audio");
    if (e == QLatin1String("zip") || e == QLatin1String("7z") || e == QLatin1String("rar") || e == QLatin1String("tar")) return QStringLiteral("archive");
    if (e == QLatin1String("cpp") || e == QLatin1String("h") || e == QLatin1String("qml") ||
        e == QLatin1String("py") || e == QLatin1String("js") || e == QLatin1String("json")) return QStringLiteral("code");
    if (e == QLatin1String("exe") || e == QLatin1String("msi")) return QStringLiteral("exe");
    return QStringLiteral("other");
}

} // namespace

FastSearchEngine::FastSearchEngine(QObject *parent)
    : QAbstractListModel(parent) {}

FastSearchEngine::~FastSearchEngine() {
    m_gen.fetch_add(1);
}

int FastSearchEngine::rowCount(const QModelIndex &parent) const {
    if (parent.isValid()) return 0;
    return m_hits.size();
}

QVariant FastSearchEngine::data(const QModelIndex &index, int role) const {
    if (!index.isValid() || index.row() < 0 || index.row() >= m_hits.size()) return {};
    const SearchHit &h = m_hits[index.row()];
    switch (role) {
    case NameRole:      return h.name;
    case PathRole:      return h.path;
    case ParentDirRole: return h.parentDir;
    case RelDirRole:    return h.relDir;
    case SizeTextRole:  return h.sizeText;
    case CategoryRole:  return h.category;
    case IsDirRole:     return h.isDir;
    default:            return {};
    }
}

QHash<int, QByteArray> FastSearchEngine::roleNames() const {
    return {
        {NameRole, "name"},
        {PathRole, "path"},
        {ParentDirRole, "parentDir"},
        {RelDirRole, "relDir"},
        {SizeTextRole, "sizeText"},
        {CategoryRole, "category"},
        {IsDirRole, "isDir"},
    };
}

QVariantMap FastSearchEngine::hitAt(int idx) const {
    if (idx < 0 || idx >= m_hits.size()) return {};
    const SearchHit &h = m_hits[idx];
    return {
        {QStringLiteral("name"), h.name},
        {QStringLiteral("path"), h.path},
        {QStringLiteral("parentDir"), h.parentDir},
        {QStringLiteral("relDir"), h.relDir},
        {QStringLiteral("sizeText"), h.sizeText},
        {QStringLiteral("category"), h.category},
        {QStringLiteral("isDir"), h.isDir},
    };
}

void FastSearchEngine::stopSearch() {
    m_gen.fetch_add(1);
    if (m_searching) {
        m_searching = false;
        emit statusChanged();
    }
}

void FastSearchEngine::clear() {
    m_gen.fetch_add(1);
    beginResetModel();
    m_hits.clear();
    endResetModel();
    m_searching = false;
    m_scannedDirs = 0;
    m_elapsedMs = 0.0;
    m_query.clear();
    emit statusChanged();
}

void FastSearchEngine::startSearch(const QString &rootDir, const QString &queryText, int maxResults) {
    const uint64_t gen = m_gen.fetch_add(1) + 1;
    const QString normRoot = FastDirModel::normalizePath(rootDir);
    const QString needle = queryText.trimmed().toLower();

    beginResetModel();
    m_hits.clear();
    endResetModel();

    m_rootPath = normRoot;
    m_query = queryText.trimmed();
    m_scannedDirs = 0;
    m_elapsedMs = 0.0;

    if (normRoot.isEmpty() || needle.isEmpty()) {
        m_searching = false;
        emit statusChanged();
        return;
    }

    m_searching = true;
    emit statusChanged();

    const int cap = std::clamp(maxResults, 50, 3000);

    std::thread([this, normRoot, needle, cap, gen]() {
        QElapsedTimer timer;
        timer.start();

        QMutex qMtx;
        QWaitCondition qCv;
        std::deque<QString> workQueue;
        workQueue.push_back(normRoot);
        int activeWorkers = 0;
        std::atomic<int> scannedDirs{0};
        std::atomic<int> totalFound{0};
        std::atomic<bool> doneAll{false};

        QMutex batchMtx;
        QVector<SearchHit> pendingBatch;
        qint64 lastFlushMs = 0;

        auto flushBatch = [&](bool force) {
            QVector<SearchHit> take;
            {
                QMutexLocker lk(&batchMtx);
                const qint64 now = timer.elapsed();
                if (!force && (pendingBatch.isEmpty() || (now - lastFlushMs < 55 && pendingBatch.size() < 64))) {
                    return;
                }
                lastFlushMs = now;
                take.swap(pendingBatch);
            }
            const int dirs = scannedDirs.load();
            const double ms = timer.nsecsElapsed() / 1e6;
            QMetaObject::invokeMethod(this, [this, gen, take = std::move(take), dirs, ms]() mutable {
                if (m_gen.load() != gen) return;
                if (!take.isEmpty()) {
                    const int startRow = m_hits.size();
                    beginInsertRows(QModelIndex(), startRow, startRow + take.size() - 1);
                    m_hits.append(std::move(take));
                    endInsertRows();
                }
                m_scannedDirs = dirs;
                m_elapsedMs = ms;
                emit statusChanged();
            }, Qt::QueuedConnection);
        };

        auto workerFn = [&]() {
            const int rootLen = normRoot.endsWith(QLatin1Char('\\')) ? normRoot.size() : (normRoot.size() + 1);
            while (m_gen.load() == gen && !doneAll.load() && totalFound.load() < cap) {
                QString dir;
                {
                    QMutexLocker lk(&qMtx);
                    while (workQueue.empty() && !doneAll.load() && m_gen.load() == gen && totalFound.load() < cap) {
                        if (activeWorkers == 0) {
                            doneAll.store(true);
                            qCv.wakeAll();
                            break;
                        }
                        qCv.wait(&qMtx, 25);
                    }
                    if (doneAll.load() || m_gen.load() != gen || totalFound.load() >= cap || workQueue.empty()) {
                        break;
                    }
                    dir = std::move(workQueue.front());
                    workQueue.pop_front();
                    ++activeWorkers;
                }

                scannedDirs.fetch_add(1);
                QString pat = dir;
                if (!pat.endsWith(QLatin1Char('\\'))) pat.append(QLatin1Char('\\'));
                pat.append(QLatin1Char('*'));

                WIN32_FIND_DATAW ffd{};
                HANDLE h = FindFirstFileExW(reinterpret_cast<const wchar_t *>(pat.utf16()),
                                            FindExInfoBasic, &ffd, FindExSearchNameMatch, nullptr, FIND_FIRST_EX_LARGE_FETCH);
                if (h != INVALID_HANDLE_VALUE) {
                    const QString prefix = dir.endsWith(QLatin1Char('\\')) ? dir : (dir + QLatin1Char('\\'));
                    const QString rel = (dir.size() <= rootLen) ? QStringLiteral(".") : dir.mid(rootLen);
                    QStringList childDirs;

                    do {
                        if (m_gen.load() != gen || totalFound.load() >= cap) break;
                        const wchar_t *fn = ffd.cFileName;
                        if (fn[0] == L'.' && (fn[1] == L'\0' || (fn[1] == L'.' && fn[2] == L'\0'))) continue;

                        const QString name = QString::fromWCharArray(fn);
                        const bool isDir = (ffd.dwFileAttributes & FILE_ATTRIBUTE_DIRECTORY) != 0;
                        const bool isReparse = (ffd.dwFileAttributes & FILE_ATTRIBUTE_REPARSE_POINT) != 0;

                        if (wildcardMatchCI(name.toLower(), needle)) {
                            if (totalFound.fetch_add(1) < cap) {
                                SearchHit hit;
                                hit.name = name;
                                hit.path = prefix + name;
                                hit.parentDir = dir;
                                hit.relDir = rel;
                                hit.isDir = isDir;
                                hit.category = quickCatForExt(name, isDir);
                                if (isDir) {
                                    hit.sizeText = QStringLiteral("DIR");
                                } else {
                                    const qint64 sz = (static_cast<qint64>(ffd.nFileSizeHigh) << 32) | ffd.nFileSizeLow;
                                    hit.sizeText = FastDirModel::formatBytes(sz);
                                }
                                {
                                    QMutexLocker blk(&batchMtx);
                                    pendingBatch.push_back(std::move(hit));
                                }
                                flushBatch(false);
                            }
                        }

                        if (isDir && !isReparse) {
                            childDirs.push_back(prefix + name);
                        }
                    } while (FindNextFileW(h, &ffd));
                    FindClose(h);

                    if (!childDirs.isEmpty() && m_gen.load() == gen && totalFound.load() < cap) {
                        QMutexLocker lk(&qMtx);
                        for (QString &cd : childDirs) {
                            workQueue.push_back(std::move(cd));
                        }
                        qCv.wakeAll();
                    }
                }

                {
                    QMutexLocker lk(&qMtx);
                    --activeWorkers;
                    if (workQueue.empty() && activeWorkers == 0) {
                        doneAll.store(true);
                        qCv.wakeAll();
                    }
                }
            }
        };

        constexpr int kWorkers = 4;
        std::vector<std::thread> threads;
        threads.reserve(kWorkers);
        for (int i = 0; i < kWorkers; ++i) {
            threads.emplace_back(workerFn);
        }
        for (auto &t : threads) {
            if (t.joinable()) t.join();
        }

        flushBatch(true);
        const int finalDirs = scannedDirs.load();
        const double finalMs = timer.nsecsElapsed() / 1e6;
        QMetaObject::invokeMethod(this, [this, gen, finalDirs, finalMs]() {
            if (m_gen.load() != gen) return;
            m_scannedDirs = finalDirs;
            m_elapsedMs = finalMs;
            m_searching = false;
            emit statusChanged();
        }, Qt::QueuedConnection);
    }).detach();
}
