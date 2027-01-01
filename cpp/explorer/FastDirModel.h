#pragma once

#include <QAbstractListModel>
#include <QDateTime>
#include <QSet>
#include <QString>
#include <QStringList>
#include <QTimer>
#include <QVariantList>
#include <QVariantMap>
#include <QVector>
#include <atomic>
#include <thread>

struct FileEntry {
    QString name;
    QString path;
    QString extension;
    QString typeLabel;
    QString category; // folder, image, video, audio, code, text, archive, exe, pdf, doc, other
    QString sizeText;
    QString modifiedText;
    qint64 size = 0;
    qint64 modifiedMs = 0;
    bool isDir = false;
    bool isHidden = false;
    bool isSystem = false;
};

class FastDirModel : public QAbstractListModel {
    Q_OBJECT
    Q_PROPERTY(QString path READ path WRITE setPath NOTIFY pathChanged)
    Q_PROPERTY(QString folderName READ folderName NOTIFY pathChanged)
    Q_PROPERTY(QString driveLetter READ driveLetter NOTIFY pathChanged)
    Q_PROPERTY(int folderDepth READ folderDepth NOTIFY pathChanged)
    Q_PROPERTY(int lastNavDir READ lastNavDir NOTIFY navTransitioned)
    Q_PROPERTY(bool isHome READ isHome NOTIFY pathChanged)
    Q_PROPERTY(bool loading READ loading NOTIFY loadingChanged)
    Q_PROPERTY(double loadTimeMs READ loadTimeMs NOTIFY loadStatsChanged)
    Q_PROPERTY(int totalCount READ totalCount NOTIFY loadStatsChanged)
    Q_PROPERTY(int visibleCount READ rowCount NOTIFY loadStatsChanged)
    Q_PROPERTY(int folderCount READ folderCount NOTIFY loadStatsChanged)
    Q_PROPERTY(int fileCount READ fileCount NOTIFY loadStatsChanged)
    Q_PROPERTY(QString filterText READ filterText WRITE setFilterText NOTIFY filterTextChanged)
    Q_PROPERTY(QString sortField READ sortField WRITE setSortField NOTIFY sortChanged)
    Q_PROPERTY(bool sortAscending READ sortAscending WRITE setSortAscending NOTIFY sortChanged)
    Q_PROPERTY(QString viewMode READ viewMode WRITE setViewMode NOTIFY viewModeChanged)
    Q_PROPERTY(bool showHidden READ showHidden WRITE setShowHidden NOTIFY showHiddenChanged)
    Q_PROPERTY(bool canGoBack READ canGoBack NOTIFY historyChanged)
    Q_PROPERTY(bool canGoForward READ canGoForward NOTIFY historyChanged)
    Q_PROPERTY(bool canGoUp READ canGoUp NOTIFY pathChanged)
    Q_PROPERTY(QVariantList breadcrumbs READ breadcrumbs NOTIFY breadcrumbsChanged)
    Q_PROPERTY(int activeCrumbIndex READ activeCrumbIndex NOTIFY breadcrumbsChanged)
    Q_PROPERTY(int currentIndex READ currentIndex WRITE setCurrentIndex NOTIFY currentIndexChanged)
    Q_PROPERTY(int selectedCount READ selectedCount NOTIFY selectionChanged)
    Q_PROPERTY(qint64 selectedTotalBytes READ selectedTotalBytes NOTIFY selectionChanged)
    Q_PROPERTY(QString selectedSummary READ selectedSummary NOTIFY selectionChanged)
    Q_PROPERTY(QString driveFreeText READ driveFreeText NOTIFY driveStatsChanged)
    Q_PROPERTY(QString driveTotalText READ driveTotalText NOTIFY driveStatsChanged)
    Q_PROPERTY(qreal driveUsedRatio READ driveUsedRatio NOTIFY driveStatsChanged)
    Q_PROPERTY(QString lastError READ lastError NOTIFY lastErrorChanged)

public:
    enum Roles {
        NameRole = Qt::UserRole + 1,
        PathRole,
        ExtensionRole,
        TypeLabelRole,
        CategoryRole,
        SizeRole,
        SizeTextRole,
        ModifiedMsRole,
        ModifiedTextRole,
        IsDirRole,
        IsHiddenRole,
        IsSelectedRole,
        EncodedPathRole
    };

    explicit FastDirModel(QObject *parent = nullptr);
    ~FastDirModel() override;

    int rowCount(const QModelIndex &parent = QModelIndex()) const override;
    QVariant data(const QModelIndex &index, int role = Qt::DisplayRole) const override;
    QHash<int, QByteArray> roleNames() const override;

    QString path() const { return m_path; }
    void setPath(const QString &newPath);
    QString folderName() const;
    QString driveLetter() const;
    int folderDepth() const { return m_depth; }
    int lastNavDir() const { return m_lastNavDir; }
    bool isHome() const { return m_path.isEmpty(); }
    bool loading() const { return m_loading; }
    double loadTimeMs() const { return m_loadTimeMs; }
    int totalCount() const { return m_allEntries.size(); }
    int folderCount() const { return m_folderCount; }
    int fileCount() const { return m_fileCount; }

    QString filterText() const { return m_filterText; }
    void setFilterText(const QString &text);

    QString sortField() const { return m_sortField; }
    void setSortField(const QString &field);

    bool sortAscending() const { return m_sortAscending; }
    void setSortAscending(bool asc);

    QString viewMode() const { return m_viewMode; }
    void setViewMode(const QString &mode);
    Q_INVOKABLE void toggleViewMode();

    bool showHidden() const { return m_showHidden; }
    void setShowHidden(bool show);

    bool canGoBack() const { return m_historyIndex > 0; }
    bool canGoForward() const { return m_historyIndex >= 0 && m_historyIndex + 1 < m_history.size(); }
    bool canGoUp() const { return !m_path.isEmpty(); }

    QVariantList breadcrumbs() const { return m_breadcrumbs; }
    int activeCrumbIndex() const { return m_activeCrumbIndex; }

    int currentIndex() const { return m_currentIndex; }
    void setCurrentIndex(int idx);

    int selectedCount() const { return m_selectedPaths.size(); }
    qint64 selectedTotalBytes() const { return m_selectedTotalBytes; }
    QString selectedSummary() const;

    QString driveFreeText() const { return m_driveFreeText; }
    QString driveTotalText() const { return m_driveTotalText; }
    qreal driveUsedRatio() const { return m_driveUsedRatio; }
    QString lastError() const { return m_lastError; }

    Q_INVOKABLE void navigateTo(const QString &targetPath, bool recordHistory = true, bool preserveTrail = false);
    Q_INVOKABLE void goHome();
    Q_INVOKABLE void goUp();
    Q_INVOKABLE void goBack();
    Q_INVOKABLE void goForward();
    Q_INVOKABLE bool stepBreadcrumb(int delta); // Q = -1 (parent/left), E = +1 (trail deeper or open hovered dir)
    Q_INVOKABLE void refresh();
    Q_INVOKABLE void openIndex(int idx);
    Q_INVOKABLE void toggleSort(const QString &field);

    Q_INVOKABLE void toggleSelect(int idx);
    Q_INVOKABLE void selectOnly(int idx);
    Q_INVOKABLE void selectRangeTo(int idx);
    Q_INVOKABLE void selectAll();
    Q_INVOKABLE void clearSelection();
    Q_INVOKABLE QStringList selectedPaths() const;
    Q_INVOKABLE QVariantMap itemAt(int idx) const;

    Q_INVOKABLE bool createFolder(const QString &name);
    Q_INVOKABLE bool renameItem(int idx, const QString &newName);
    Q_INVOKABLE bool recycleSelectedOrCurrent();

    static QString formatBytes(qint64 bytes);
    static QString normalizePath(const QString &raw);
    static int computeDepth(const QString &normPath);

signals:
    void pathChanged();
    void navTransitioned(int direction, int depth);
    void loadingChanged();
    void loadStatsChanged();
    void filterTextChanged();
    void sortChanged();
    void viewModeChanged();
    void showHiddenChanged();
    void historyChanged();
    void breadcrumbsChanged();
    void currentIndexChanged();
    void selectionChanged();
    void driveStatsChanged();
    void lastErrorChanged();
    void externalFileOpened(const QString &filePath);

private:
    void startScan(const QString &dirPath, const QString &focusTargetName = QString());
    void applyFilterAndSort(const QString &focusTargetName = QString());
    void rebuildBreadcrumbs();
    void updateDriveStats();
    void recalculateSelectionStats();
    void startWatcher(const QString &dirPath);
    void stopWatcher();
    void setLastError(const QString &err);

    QString m_path;
    QString m_trailPath;
    int m_depth = 0;
    int m_lastNavDir = 0;
    bool m_loading = false;
    double m_loadTimeMs = 0.0;
    int m_folderCount = 0;
    int m_fileCount = 0;

    QVector<FileEntry> m_allEntries;
    QVector<FileEntry> m_visibleEntries;

    QString m_filterText;
    QString m_sortField = QStringLiteral("name");
    bool m_sortAscending = true;
    QString m_viewMode = QStringLiteral("list");
    bool m_showHidden = false;

    QStringList m_history;
    int m_historyIndex = -1;

    QVariantList m_breadcrumbs;
    int m_activeCrumbIndex = 0;

    int m_currentIndex = -1;
    int m_selectionAnchor = -1;
    QSet<QString> m_selectedPaths;
    qint64 m_selectedTotalBytes = 0;

    QString m_driveFreeText;
    QString m_driveTotalText;
    qreal m_driveUsedRatio = 0.0;
    QString m_lastError;

    std::atomic<uint64_t> m_scanGen{0};

    // Win32 ReadDirectoryChangesW background watcher
    std::thread m_watcherThread;
    void *m_watcherStopEvent = nullptr; // HANDLE
    QTimer m_watchDebounce;
};
