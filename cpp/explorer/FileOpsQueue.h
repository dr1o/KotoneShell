#pragma once

#include <QMutex>
#include <QObject>
#include <QString>
#include <QStringList>
#include <QVariantList>
#include <QWaitCondition>
#include <atomic>
#include <deque>
#include <thread>
#include <vector>

class FileOpsQueue : public QObject {
    Q_OBJECT
    Q_PROPERTY(bool busy READ busy NOTIFY progressChanged)
    Q_PROPERTY(QString jobLabel READ jobLabel NOTIFY progressChanged)
    Q_PROPERTY(QString currentItem READ currentItem NOTIFY progressChanged)
    Q_PROPERTY(int doneItems READ doneItems NOTIFY progressChanged)
    Q_PROPERTY(int totalItems READ totalItems NOTIFY progressChanged)
    Q_PROPERTY(qreal percent READ percent NOTIFY progressChanged)
    Q_PROPERTY(QString speedText READ speedText NOTIFY progressChanged)
    Q_PROPERTY(bool conflictActive READ conflictActive NOTIFY conflictChanged)
    Q_PROPERTY(QString conflictSource READ conflictSource NOTIFY conflictChanged)
    Q_PROPERTY(QString conflictDest READ conflictDest NOTIFY conflictChanged)
    Q_PROPERTY(bool canUndo READ canUndo NOTIFY undoChanged)
    Q_PROPERTY(QString undoDescription READ undoDescription NOTIFY undoChanged)
    Q_PROPERTY(bool hasClipboardFiles READ hasClipboardFiles NOTIFY clipboardChanged)
    Q_PROPERTY(bool clipboardIsCut READ clipboardIsCut NOTIFY clipboardChanged)

public:
    enum ConflictChoice {
        ConflictPending = 0,
        ConflictOverwrite = 1,
        ConflictSkip = 2,
        ConflictKeepBoth = 3,
        ConflictCancel = 4
    };
    Q_ENUM(ConflictChoice)

    explicit FileOpsQueue(QObject *parent = nullptr);
    ~FileOpsQueue() override;

    bool busy() const { return m_busy; }
    QString jobLabel() const { return m_jobLabel; }
    QString currentItem() const { return m_currentItem; }
    int doneItems() const { return m_doneItems; }
    int totalItems() const { return m_totalItems; }
    qreal percent() const { return m_percent; }
    QString speedText() const { return m_speedText; }

    bool conflictActive() const { return m_conflictActive; }
    QString conflictSource() const { return m_conflictSource; }
    QString conflictDest() const { return m_conflictDest; }

    bool canUndo() const { return !m_undoStack.empty(); }
    QString undoDescription() const { return m_undoStack.empty() ? QString() : m_undoStack.back().description; }

    bool hasClipboardFiles() const;
    bool clipboardIsCut() const;

    // Native Windows CF_HDROP Clipboard interop
    Q_INVOKABLE bool copyToClipboard(const QStringList &paths);
    Q_INVOKABLE bool cutToClipboard(const QStringList &paths);
    Q_INVOKABLE bool pasteFromClipboard(const QString &destDir);

    // Async File Operations
    Q_INVOKABLE void copyFiles(const QStringList &sources, const QString &destDir);
    Q_INVOKABLE void moveFiles(const QStringList &sources, const QString &destDir);
    Q_INVOKABLE void duplicateFiles(const QStringList &sources);
    Q_INVOKABLE void recycleFiles(const QStringList &paths);
    Q_INVOKABLE void permanentDeleteFiles(const QStringList &paths);
    Q_INVOKABLE void compressToZip(const QStringList &sources, const QString &zipFilePath);
    Q_INVOKABLE void extractArchive(const QString &archivePath, const QString &destDir);
    Q_INVOKABLE void executeBatchRename(const QVariantList &pairs); // [{oldPath, newPath}]

    // Record simple single-op undo entries from FastDirModel (Rename / NewFolder)
    Q_INVOKABLE void recordRenameUndo(const QString &oldPath, const QString &newPath);
    Q_INVOKABLE void recordNewFolderUndo(const QString &folderPath);

    Q_INVOKABLE void resolveConflict(int choice, bool applyToAll);
    Q_INVOKABLE void cancelCurrent();
    Q_INVOKABLE void undo();

signals:
    void progressChanged();
    void conflictChanged();
    void undoChanged();
    void clipboardChanged();
    void operationFinished(bool ok, const QString &summary, const QStringList &affectedDirs);

private:
    enum class JobKind { Copy, Move, Duplicate, Recycle, PermanentDelete, CompressZip, ExtractArchive, BatchRename, Undo };

    struct UndoStep {
        enum class Kind { MoveBack, RenameBack, DeleteCreated, RemoveEmptyDir };
        Kind kind;
        QString a;
        QString b;
    };

    struct UndoRecord {
        QString description;
        std::vector<UndoStep> steps;
        QStringList affectedDirs;
    };

    struct Job {
        JobKind kind = JobKind::Copy;
        QString label;
        QStringList sources;
        QString destDir;
        QVariantList renamePairs;
        UndoRecord undoRecord;
    };

    void enqueueJob(Job job);
    void workerLoop();
    void runJob(const Job &job);
    void emitProgress(bool busy, const QString &label, const QString &item, int done, int total, qreal pct, const QString &speed);

    int askConflict(const QString &src, const QString &dst);
    bool copyEntryRecursive(const QString &src, const QString &dst, bool isMove,
                            qint64 &doneBytes, qint64 totalBytes, qint64 startMs,
                            std::vector<UndoStep> &undoSteps);
    bool copySingleFileWithProgress(const QString &src, const QString &dst,
                                    qint64 &doneBytes, qint64 totalBytes, qint64 startMs);
    static QString makeUniqueTarget(const QString &desiredPath);
    static qint64 measureTotalBytes(const QStringList &paths);

    QMutex m_mtx;
    QWaitCondition m_cv;
    std::deque<Job> m_queue;
    std::thread m_worker;
    std::atomic<bool> m_stop{false};
    std::atomic<bool> m_cancelFlag{false};

    // Conflict handshake
    QMutex m_conflictMtx;
    QWaitCondition m_conflictCv;
    int m_conflictReply = ConflictPending;
    int m_conflictApplyAllChoice = ConflictPending;
    bool m_conflictActive = false;
    QString m_conflictSource;
    QString m_conflictDest;

    // UI-thread cached progress properties
    bool m_busy = false;
    QString m_jobLabel;
    QString m_currentItem;
    int m_doneItems = 0;
    int m_totalItems = 0;
    qreal m_percent = 0.0;
    QString m_speedText;

    std::vector<UndoRecord> m_undoStack;
};
