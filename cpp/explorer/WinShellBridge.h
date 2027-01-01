#pragma once

#include <QObject>
#include <QString>
#include <QStringList>
#include <QVariantList>
#include <atomic>

class WinShellBridge : public QObject {
    Q_OBJECT
    // Deep File/Folder STATS Inspector (powers Stats Shard Kotone screen!)
    Q_PROPERTY(bool statsLoading READ statsLoading NOTIFY statsChanged)
    Q_PROPERTY(QString statsPath READ statsPath NOTIFY statsChanged)
    Q_PROPERTY(QString statsName READ statsName NOTIFY statsChanged)
    Q_PROPERTY(bool statsIsDir READ statsIsDir NOTIFY statsChanged)
    Q_PROPERTY(QString statsTypeLabel READ statsTypeLabel NOTIFY statsChanged)
    Q_PROPERTY(QString statsSizeText READ statsSizeText NOTIFY statsChanged)
    Q_PROPERTY(QString statsExactBytes READ statsExactBytes NOTIFY statsChanged)
    Q_PROPERTY(QString statsCreated READ statsCreated NOTIFY statsChanged)
    Q_PROPERTY(QString statsModified READ statsModified NOTIFY statsChanged)
    Q_PROPERTY(QString statsAccessed READ statsAccessed NOTIFY statsChanged)
    Q_PROPERTY(QStringList statsAttributes READ statsAttributes NOTIFY statsChanged)
    Q_PROPERTY(QString statsSha256 READ statsSha256 NOTIFY statsChanged)
    Q_PROPERTY(bool statsHashing READ statsHashing NOTIFY statsChanged)
    Q_PROPERTY(int statsSubFolders READ statsSubFolders NOTIFY statsChanged)
    Q_PROPERTY(int statsSubFiles READ statsSubFiles NOTIFY statsChanged)
    Q_PROPERTY(QVariantList statsBreakdown READ statsBreakdown NOTIFY statsChanged)
    Q_PROPERTY(QString statsDimensions READ statsDimensions NOTIFY statsChanged)

public:
    explicit WinShellBridge(QObject *parent = nullptr);
    ~WinShellBridge() override;

    bool statsLoading() const { return m_statsLoading; }
    QString statsPath() const { return m_statsPath; }
    QString statsName() const { return m_statsName; }
    bool statsIsDir() const { return m_statsIsDir; }
    QString statsTypeLabel() const { return m_statsTypeLabel; }
    QString statsSizeText() const { return m_statsSizeText; }
    QString statsExactBytes() const { return m_statsExactBytes; }
    QString statsCreated() const { return m_statsCreated; }
    QString statsModified() const { return m_statsModified; }
    QString statsAccessed() const { return m_statsAccessed; }
    QStringList statsAttributes() const { return m_statsAttributes; }
    QString statsSha256() const { return m_statsSha256; }
    bool statsHashing() const { return m_statsHashing; }
    int statsSubFolders() const { return m_statsSubFolders; }
    int statsSubFiles() const { return m_statsSubFiles; }
    QVariantList statsBreakdown() const { return m_statsBreakdown; }
    QString statsDimensions() const { return m_statsDimensions; }

    // OS Shell Interop
    Q_INVOKABLE void startNativeDrag(QObject *sourceItem, const QStringList &paths);
    Q_INVOKABLE QStringList urlsToLocalPaths(const QList<QUrl> &urls) const;
    Q_INVOKABLE bool sameDrive(const QString &pathA, const QString &pathB) const;
    Q_INVOKABLE bool showNativeContextMenu(QObject *qmlWindow, const QStringList &paths, int globalX, int globalY);
    Q_INVOKABLE void showProperties(const QString &path);
    Q_INVOKABLE void showOpenWith(const QString &path);

    // Deep STATS Inspector
    Q_INVOKABLE void inspectDeepStats(const QString &path);
    Q_INVOKABLE void computeSha256();
    Q_INVOKABLE void cancelStats();

signals:
    void statsChanged();

private:
    std::atomic<uint64_t> m_statsGen{0};
    std::atomic<uint64_t> m_hashGen{0};

    bool m_statsLoading = false;
    QString m_statsPath;
    QString m_statsName;
    bool m_statsIsDir = false;
    QString m_statsTypeLabel;
    QString m_statsSizeText;
    QString m_statsExactBytes;
    QString m_statsCreated;
    QString m_statsModified;
    QString m_statsAccessed;
    QStringList m_statsAttributes;
    QString m_statsSha256;
    bool m_statsHashing = false;
    int m_statsSubFolders = 0;
    int m_statsSubFiles = 0;
    QVariantList m_statsBreakdown;
    QString m_statsDimensions;
};
