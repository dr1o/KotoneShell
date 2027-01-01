#pragma once

#include <QAbstractListModel>
#include <QString>
#include <QVector>
#include <atomic>

struct SearchHit {
    QString name;
    QString path;
    QString parentDir;
    QString relDir;
    QString sizeText;
    QString category;
    bool isDir = false;
};

class FastSearchEngine : public QAbstractListModel {
    Q_OBJECT
    Q_PROPERTY(bool searching READ searching NOTIFY statusChanged)
    Q_PROPERTY(int matchCount READ rowCount NOTIFY statusChanged)
    Q_PROPERTY(int scannedDirs READ scannedDirs NOTIFY statusChanged)
    Q_PROPERTY(double elapsedMs READ elapsedMs NOTIFY statusChanged)
    Q_PROPERTY(QString rootPath READ rootPath NOTIFY statusChanged)
    Q_PROPERTY(QString query READ query NOTIFY statusChanged)

public:
    enum Roles {
        NameRole = Qt::UserRole + 1,
        PathRole,
        ParentDirRole,
        RelDirRole,
        SizeTextRole,
        CategoryRole,
        IsDirRole
    };

    explicit FastSearchEngine(QObject *parent = nullptr);
    ~FastSearchEngine() override;

    int rowCount(const QModelIndex &parent = QModelIndex()) const override;
    QVariant data(const QModelIndex &index, int role = Qt::DisplayRole) const override;
    QHash<int, QByteArray> roleNames() const override;

    bool searching() const { return m_searching; }
    int scannedDirs() const { return m_scannedDirs; }
    double elapsedMs() const { return m_elapsedMs; }
    QString rootPath() const { return m_rootPath; }
    QString query() const { return m_query; }

    Q_INVOKABLE void startSearch(const QString &rootDir, const QString &queryText, int maxResults = 1200);
    Q_INVOKABLE void stopSearch();
    Q_INVOKABLE void clear();
    Q_INVOKABLE QVariantMap hitAt(int idx) const;

signals:
    void statusChanged();

private:
    QVector<SearchHit> m_hits;
    bool m_searching = false;
    int m_scannedDirs = 0;
    double m_elapsedMs = 0.0;
    QString m_rootPath;
    QString m_query;
    std::atomic<uint64_t> m_gen{0};
};
