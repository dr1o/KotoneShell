#include "PreviewInspector.h"
#include "FastDirModel.h"

#include <QDateTime>
#include <QFile>
#include <QFileInfo>
#include <QImageReader>
#include <QMetaObject>
#include <QUrl>
#include <algorithm>
#include <cstdint>
#include <cstring>
#include <thread>
#include <windows.h>

namespace {

struct ZipPeekResult {
    bool ok = false;
    int totalEntries = 0;
    qint64 totalUncompressed = 0;
    qint64 totalCompressed = 0;
    QVariantList entries;
};

inline uint16_t rd16(const uchar *p) {
    return static_cast<uint16_t>(p[0]) | (static_cast<uint16_t>(p[1]) << 8);
}

inline uint32_t rd32(const uchar *p) {
    return static_cast<uint32_t>(p[0]) |
           (static_cast<uint32_t>(p[1]) << 8) |
           (static_cast<uint32_t>(p[2]) << 16) |
           (static_cast<uint32_t>(p[3]) << 24);
}

// Fast native C++ ZIP Central Directory parser (0 external tools, < 1 ms even on huge archives!)
ZipPeekResult parseZipCentralDirectory(const QString &filePath, int maxShow = 120) {
    ZipPeekResult res;
    QFile f(filePath);
    if (!f.open(QIODevice::ReadOnly)) return res;

    const qint64 fsize = f.size();
    if (fsize < 22) return res;

    // Scan last min(65557, fsize) bytes for End-of-Central-Directory signature 0x06054B50
    const qint64 tailLen = std::min<qint64>(fsize, 65557);
    if (!f.seek(fsize - tailLen)) return res;
    const QByteArray tail = f.read(tailLen);
    const auto *tb = reinterpret_cast<const uchar *>(tail.constData());

    int eocdOff = -1;
    for (int i = tail.size() - 22; i >= 0; --i) {
        if (tb[i] == 0x50 && tb[i + 1] == 0x4B && tb[i + 2] == 0x05 && tb[i + 3] == 0x06) {
            eocdOff = i;
            break;
        }
    }
    if (eocdOff < 0) return res;

    const uint16_t totalEntries = rd16(tb + eocdOff + 10);
    const uint32_t cdSize = rd32(tb + eocdOff + 12);
    const uint32_t cdOffset = rd32(tb + eocdOff + 16);
    if (cdSize == 0 || static_cast<qint64>(cdOffset) + cdSize > fsize || cdSize > 16 * 1024 * 1024) {
        return res;
    }

    if (!f.seek(cdOffset)) return res;
    const QByteArray cd = f.read(cdSize);
    const auto *cb = reinterpret_cast<const uchar *>(cd.constData());

    res.ok = true;
    res.totalEntries = totalEntries;

    int pos = 0;
    while (pos + 46 <= cd.size()) {
        if (rd32(cb + pos) != 0x02014B50u) break;
        const uint32_t compSize = rd32(cb + pos + 20);
        const uint32_t uncompSize = rd32(cb + pos + 24);
        const uint16_t nameLen = rd16(cb + pos + 28);
        const uint16_t extraLen = rd16(cb + pos + 30);
        const uint16_t commentLen = rd16(cb + pos + 32);

        if (pos + 46 + nameLen > cd.size()) break;
        const QString name = QString::fromUtf8(reinterpret_cast<const char *>(cb + pos + 46), nameLen);
        const bool isDir = name.endsWith(QLatin1Char('/'));

        res.totalCompressed += compSize;
        res.totalUncompressed += uncompSize;

        if (res.entries.size() < maxShow) {
            res.entries.push_back(QVariantMap{
                {QStringLiteral("name"), name},
                {QStringLiteral("isDir"), isDir},
                {QStringLiteral("sizeText"), isDir ? QStringLiteral("DIR") : FastDirModel::formatBytes(uncompSize)}
            });
        }
        pos += 46 + nameLen + extraLen + commentLen;
    }
    return res;
}

bool isPreviewableImageExt(const QString &ext) {
    return ext == QLatin1String("png") || ext == QLatin1String("jpg") ||
           ext == QLatin1String("jpeg") || ext == QLatin1String("bmp") ||
           ext == QLatin1String("gif") || ext == QLatin1String("ico") ||
           ext == QLatin1String("webp") || ext == QLatin1String("svg");
}

bool isTextLikeExt(const QString &ext) {
    static const QStringList kTextExts = {
        QStringLiteral("txt"), QStringLiteral("md"), QStringLiteral("log"), QStringLiteral("json"),
        QStringLiteral("xml"), QStringLiteral("yaml"), QStringLiteral("yml"), QStringLiteral("ini"),
        QStringLiteral("cfg"), QStringLiteral("toml"), QStringLiteral("csv"), QStringLiteral("qml"),
        QStringLiteral("cpp"), QStringLiteral("cc"), QStringLiteral("cxx"), QStringLiteral("c"),
        QStringLiteral("h"), QStringLiteral("hpp"), QStringLiteral("py"), QStringLiteral("js"),
        QStringLiteral("ts"), QStringLiteral("tsx"), QStringLiteral("jsx"), QStringLiteral("html"),
        QStringLiteral("css"), QStringLiteral("scss"), QStringLiteral("rs"), QStringLiteral("go"),
        QStringLiteral("java"), QStringLiteral("cs"), QStringLiteral("ps1"), QStringLiteral("bat"),
        QStringLiteral("cmd"), QStringLiteral("vbs"), QStringLiteral("sh"), QStringLiteral("cmake"),
        QStringLiteral("frag"), QStringLiteral("vert"), QStringLiteral("glsl"), QStringLiteral("hlsl"),
        QStringLiteral("sql"), QStringLiteral("gitignore"), QStringLiteral("env"), QStringLiteral("qmldir")
    };
    return kTextExts.contains(ext);
}

QString makeThumbUrl(const QString &mode, const QString &path) {
    return QStringLiteral("image://thumb/%1/%2")
        .arg(mode, QString::fromUtf8(QUrl::toPercentEncoding(path)));
}

void walkFolderSize(const std::wstring &dir, std::atomic<uint64_t> &genRef, uint64_t myGen,
                    qint64 &totalBytes, int &totalFiles, int depth) {
    if (genRef.load() != myGen || depth > 24) return;
    std::wstring pat = dir;
    if (!pat.empty() && pat.back() != L'\\') pat.push_back(L'\\');
    pat.push_back(L'*');

    WIN32_FIND_DATAW ffd{};
    HANDLE h = FindFirstFileExW(pat.c_str(), FindExInfoBasic, &ffd, FindExSearchNameMatch, nullptr, FIND_FIRST_EX_LARGE_FETCH);
    if (h == INVALID_HANDLE_VALUE) return;

    do {
        if (genRef.load() != myGen) {
            FindClose(h);
            return;
        }
        const wchar_t *fn = ffd.cFileName;
        if (fn[0] == L'.' && (fn[1] == L'\0' || (fn[1] == L'.' && fn[2] == L'\0'))) continue;
        // Skip symlinks / reparse junctions to avoid infinite cycles!
        if (ffd.dwFileAttributes & FILE_ATTRIBUTE_REPARSE_POINT) continue;

        if (ffd.dwFileAttributes & FILE_ATTRIBUTE_DIRECTORY) {
            std::wstring sub = dir;
            if (!sub.empty() && sub.back() != L'\\') sub.push_back(L'\\');
            sub.append(fn);
            walkFolderSize(sub, genRef, myGen, totalBytes, totalFiles, depth + 1);
        } else {
            totalBytes += (static_cast<qint64>(ffd.nFileSizeHigh) << 32) | ffd.nFileSizeLow;
            ++totalFiles;
        }
    } while (FindNextFileW(h, &ffd));

    FindClose(h);
}

} // namespace

PreviewInspector::PreviewInspector(QObject *parent)
    : QObject(parent) {
    m_debounce.setSingleShot(true);
    m_debounce.setInterval(55);
    connect(&m_debounce, &QTimer::timeout, this, [this]() {
        runInspect(m_pendingPath);
    });
}

PreviewInspector::~PreviewInspector() {
    m_gen.fetch_add(1);
    m_sizeGen.fetch_add(1);
}

void PreviewInspector::inspectPath(const QString &filePath) {
    const QString norm = FastDirModel::normalizePath(filePath);
    if (norm.isEmpty()) {
        clear();
        return;
    }
    if (norm == m_pendingPath && norm == m_targetPath) return;
    m_pendingPath = norm;
    m_debounce.start();
}

void PreviewInspector::clear() {
    m_debounce.stop();
    m_pendingPath.clear();
    m_gen.fetch_add(1);
    m_sizeGen.fetch_add(1);

    m_targetPath.clear();
    m_fileName.clear();
    m_previewKind = QStringLiteral("none");
    m_category.clear();
    m_typeLabel.clear();
    m_sizeText.clear();
    m_modifiedText.clear();
    m_imageUrl.clear();
    m_imageDimensions.clear();
    m_textSnippet.clear();
    m_textLineCount = 0;
    m_textTruncated = false;
    m_archiveEntries.clear();
    m_archiveTotalEntries = 0;
    m_archiveSummary.clear();
    m_folderItems.clear();
    m_folderChildFolders = 0;
    m_folderChildFiles = 0;
    m_folderCalcSizeText.clear();
    m_calculatingFolderSize = false;
    if (m_loading) {
        m_loading = false;
        emit loadingChanged();
    }
    emit folderSizeChanged();
    emit previewChanged();
}

void PreviewInspector::runInspect(const QString &filePath) {
    const uint64_t gen = m_gen.fetch_add(1) + 1;
    m_sizeGen.fetch_add(1);
    m_folderCalcSizeText.clear();
    m_calculatingFolderSize = false;
    emit folderSizeChanged();

    if (!m_loading) {
        m_loading = true;
        emit loadingChanged();
    }

    std::thread([this, filePath, gen]() {
        const QFileInfo fi(filePath);
        QString fileName = fi.fileName();
        if (fileName.isEmpty()) fileName = filePath;

        const bool isDir = fi.isDir();
        const QString ext = isDir ? QString() : fi.suffix().toLower();
        const QString modifiedText = fi.lastModified().isValid()
            ? fi.lastModified().toString(QStringLiteral("yyyy-MM-dd HH:mm"))
            : QStringLiteral("--");

        QString previewKind = QStringLiteral("thumb");
        QString category = isDir ? QStringLiteral("folder") : QStringLiteral("other");
        QString typeLabel = isDir ? QStringLiteral("FOLDER") : (ext.isEmpty() ? QStringLiteral("FILE") : ext.toUpper());
        QString sizeText = isDir ? QStringLiteral("DIRECTORY") : FastDirModel::formatBytes(fi.size());
        QString imageUrl = makeThumbUrl(QStringLiteral("preview"), filePath);
        QString imageDimensions;
        QString textSnippet;
        int textLineCount = 0;
        bool textTruncated = false;
        QVariantList archiveEntries;
        int archiveTotalEntries = 0;
        QString archiveSummary;
        QVariantList folderItems;
        int childFolders = 0;
        int childFiles = 0;

        if (!fi.exists()) {
            previewKind = QStringLiteral("none");
        } else if (isDir) {
            previewKind = QStringLiteral("folder");
            QString pat = filePath;
            if (!pat.endsWith(QLatin1Char('\\'))) pat.append(QLatin1Char('\\'));
            pat.append(QLatin1Char('*'));

            WIN32_FIND_DATAW ffd{};
            HANDLE h = FindFirstFileExW(reinterpret_cast<const wchar_t *>(pat.utf16()),
                                        FindExInfoBasic, &ffd, FindExSearchNameMatch, nullptr, FIND_FIRST_EX_LARGE_FETCH);
            if (h != INVALID_HANDLE_VALUE) {
                do {
                    if (m_gen.load() != gen) {
                        FindClose(h);
                        return;
                    }
                    const wchar_t *fn = ffd.cFileName;
                    if (fn[0] == L'.' && (fn[1] == L'\0' || (fn[1] == L'.' && fn[2] == L'\0'))) continue;
                    const bool subDir = (ffd.dwFileAttributes & FILE_ATTRIBUTE_DIRECTORY) != 0;
                    if (subDir) ++childFolders;
                    else ++childFiles;

                    if (folderItems.size() < 16) {
                        const qint64 sz = subDir ? -1 : ((static_cast<qint64>(ffd.nFileSizeHigh) << 32) | ffd.nFileSizeLow);
                        folderItems.push_back(QVariantMap{
                            {QStringLiteral("name"), QString::fromWCharArray(fn)},
                            {QStringLiteral("isDir"), subDir},
                            {QStringLiteral("sizeText"), subDir ? QStringLiteral("DIR") : FastDirModel::formatBytes(sz)}
                        });
                    }
                } while (FindNextFileW(h, &ffd));
                FindClose(h);
            }
            sizeText = QStringLiteral("%1 folders · %2 files").arg(childFolders).arg(childFiles);
        } else if (isPreviewableImageExt(ext)) {
            previewKind = QStringLiteral("image");
            category = QStringLiteral("image");
            typeLabel = ext.toUpper() + QStringLiteral(" IMAGE");
            QImageReader r(filePath);
            r.setAutoTransform(true);
            const QSize dim = r.size();
            if (dim.isValid() && dim.width() > 0 && dim.height() > 0) {
                imageDimensions = QStringLiteral("%1 × %2 px").arg(dim.width()).arg(dim.height());
            }
        } else if (ext == QLatin1String("zip")) {
            category = QStringLiteral("archive");
            typeLabel = QStringLiteral("ZIP ARCHIVE");
            const ZipPeekResult zr = parseZipCentralDirectory(filePath, 120);
            if (zr.ok) {
                previewKind = QStringLiteral("archive");
                archiveEntries = zr.entries;
                archiveTotalEntries = zr.totalEntries;
                archiveSummary = QStringLiteral("%1 entries · %2 uncompressed")
                    .arg(zr.totalEntries)
                    .arg(FastDirModel::formatBytes(zr.totalUncompressed));
            }
        } else if (isTextLikeExt(ext) || fi.fileName().compare(QStringLiteral("CMakeLists.txt"), Qt::CaseInsensitive) == 0 ||
                   fi.fileName().compare(QStringLiteral("LICENSE"), Qt::CaseInsensitive) == 0 ||
                   fi.fileName().compare(QStringLiteral("Makefile"), Qt::CaseInsensitive) == 0) {
            category = QStringLiteral("code");
            typeLabel = ext.isEmpty() ? QStringLiteral("TEXT FILE") : (ext.toUpper() + QStringLiteral(" SOURCE"));
            QFile f(filePath);
            if (f.open(QIODevice::ReadOnly)) {
                constexpr qint64 kMaxRead = 20 * 1024;
                const QByteArray raw = f.read(kMaxRead);
                textTruncated = (fi.size() > kMaxRead);

                // Quick binary guard (allow UTF-16 BOM, reject random NULs)
                bool isUtf16Le = (raw.size() >= 2 && static_cast<uchar>(raw[0]) == 0xFF && static_cast<uchar>(raw[1]) == 0xFE);
                bool looksBinary = false;
                if (!isUtf16Le) {
                    const int checkLen = std::min<int>(raw.size(), 1024);
                    for (int i = 0; i < checkLen; ++i) {
                        if (raw[i] == '\0') {
                            looksBinary = true;
                            break;
                        }
                    }
                }

                if (!looksBinary) {
                    previewKind = QStringLiteral("text");
                    if (isUtf16Le) {
                        textSnippet = QString::fromUtf16(
                            reinterpret_cast<const char16_t *>(raw.constData() + 2),
                            (raw.size() - 2) / 2);
                    } else {
                        textSnippet = QString::fromUtf8(raw);
                    }
                    textSnippet.replace(QStringLiteral("\r\n"), QStringLiteral("\n"));
                    textLineCount = textSnippet.count(QLatin1Char('\n')) + 1;
                    // Keep snippet fast to render in QML Text (< 90 lines)
                    const QStringList lines = textSnippet.split(QLatin1Char('\n'));
                    if (lines.size() > 80) {
                        textSnippet = lines.mid(0, 80).join(QLatin1Char('\n'));
                        textTruncated = true;
                    }
                }
            }
        } else {
            // Native shell thumbnail for video / audio / pdf / exe / etc.
            previewKind = QStringLiteral("thumb");
            if (ext == QLatin1String("mp4") || ext == QLatin1String("mkv") || ext == QLatin1String("webm") || ext == QLatin1String("mov")) {
                category = QStringLiteral("video");
                typeLabel = ext.toUpper() + QStringLiteral(" VIDEO");
            } else if (ext == QLatin1String("mp3") || ext == QLatin1String("wav") || ext == QLatin1String("flac") || ext == QLatin1String("ogg")) {
                category = QStringLiteral("audio");
                typeLabel = ext.toUpper() + QStringLiteral(" AUDIO");
            } else if (ext == QLatin1String("pdf")) {
                category = QStringLiteral("pdf");
                typeLabel = QStringLiteral("PDF DOCUMENT");
            } else if (ext == QLatin1String("7z") || ext == QLatin1String("rar") || ext == QLatin1String("tar") || ext == QLatin1String("gz")) {
                category = QStringLiteral("archive");
                typeLabel = ext.toUpper() + QStringLiteral(" ARCHIVE");
            } else if (ext == QLatin1String("exe") || ext == QLatin1String("msi")) {
                category = QStringLiteral("exe");
                typeLabel = ext.toUpper() + QStringLiteral(" APPLICATION");
            }
        }

        QMetaObject::invokeMethod(this, [=, this]() {
            if (m_gen.load() != gen) return;
            m_targetPath = filePath;
            m_fileName = fileName;
            m_previewKind = previewKind;
            m_category = category;
            m_typeLabel = typeLabel;
            m_sizeText = sizeText;
            m_modifiedText = modifiedText;
            m_imageUrl = imageUrl;
            m_imageDimensions = imageDimensions;
            m_textSnippet = textSnippet;
            m_textLineCount = textLineCount;
            m_textTruncated = textTruncated;
            m_archiveEntries = archiveEntries;
            m_archiveTotalEntries = archiveTotalEntries;
            m_archiveSummary = archiveSummary;
            m_folderItems = folderItems;
            m_folderChildFolders = childFolders;
            m_folderChildFiles = childFiles;
            if (m_loading) {
                m_loading = false;
                emit loadingChanged();
            }
            emit previewChanged();
        }, Qt::QueuedConnection);
    }).detach();
}

void PreviewInspector::calculateFolderSize() {
    if (m_targetPath.isEmpty() || m_previewKind != QLatin1String("folder")) return;
    const uint64_t sgen = m_sizeGen.fetch_add(1) + 1;
    const QString path = m_targetPath;

    m_calculatingFolderSize = true;
    m_folderCalcSizeText = QStringLiteral("Scanning...");
    emit folderSizeChanged();

    std::thread([this, path, sgen]() {
        qint64 bytes = 0;
        int files = 0;
        const std::wstring wpath(reinterpret_cast<const wchar_t *>(path.utf16()), path.size());
        walkFolderSize(wpath, m_sizeGen, sgen, bytes, files, 0);

        QMetaObject::invokeMethod(this, [this, sgen, bytes, files]() {
            if (m_sizeGen.load() != sgen) return;
            m_calculatingFolderSize = false;
            m_folderCalcSizeText = QStringLiteral("%1 (%2 files)")
                .arg(FastDirModel::formatBytes(bytes))
                .arg(files);
            emit folderSizeChanged();
        }, Qt::QueuedConnection);
    }).detach();
}
