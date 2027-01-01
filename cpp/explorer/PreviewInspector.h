#pragma once

#include <QObject>
#include <QString>
#include <QTimer>
#include <QVariantList>
#include <atomic>

class PreviewInspector : public QObject {
    Q_OBJECT
    Q_PROPERTY(QString targetPath READ targetPath NOTIFY previewChanged)
    Q_PROPERTY(QString fileName READ fileName NOTIFY previewChanged)
    Q_PROPERTY(QString previewKind READ previewKind NOTIFY previewChanged) // none, image, text, archive, folder, thumb
    Q_PROPERTY(QString category READ category NOTIFY previewChanged)
    Q_PROPERTY(QString typeLabel READ typeLabel NOTIFY previewChanged)
    Q_PROPERTY(QString sizeText READ sizeText NOTIFY previewChanged)
    Q_PROPERTY(QString modifiedText READ modifiedText NOTIFY previewChanged)
    Q_PROPERTY(QString imageUrl READ imageUrl NOTIFY previewChanged)
    Q_PROPERTY(QString imageDimensions READ imageDimensions NOTIFY previewChanged)
    Q_PROPERTY(QString textSnippet READ textSnippet NOTIFY previewChanged)
    Q_PROPERTY(int textLineCount READ textLineCount NOTIFY previewChanged)
    Q_PROPERTY(bool textTruncated READ textTruncated NOTIFY previewChanged)
    Q_PROPERTY(QVariantList archiveEntries READ archiveEntries NOTIFY previewChanged)
    Q_PROPERTY(int archiveTotalEntries READ archiveTotalEntries NOTIFY previewChanged)
    Q_PROPERTY(QString archiveSummary READ archiveSummary NOTIFY previewChanged)
    Q_PROPERTY(QVariantList folderItems READ folderItems NOTIFY previewChanged)
    Q_PROPERTY(int folderChildFolders READ folderChildFolders NOTIFY previewChanged)
    Q_PROPERTY(int folderChildFiles READ folderChildFiles NOTIFY previewChanged)
    Q_PROPERTY(QString folderCalcSizeText READ folderCalcSizeText NOTIFY folderSizeChanged)
    Q_PROPERTY(bool calculatingFolderSize READ calculatingFolderSize NOTIFY folderSizeChanged)
    Q_PROPERTY(bool loading READ loading NOTIFY loadingChanged)

public:
    explicit PreviewInspector(QObject *parent = nullptr);
    ~PreviewInspector() override;

    QString targetPath() const { return m_targetPath; }
    QString fileName() const { return m_fileName; }
    QString previewKind() const { return m_previewKind; }
    QString category() const { return m_category; }
    QString typeLabel() const { return m_typeLabel; }
    QString sizeText() const { return m_sizeText; }
    QString modifiedText() const { return m_modifiedText; }
    QString imageUrl() const { return m_imageUrl; }
    QString imageDimensions() const { return m_imageDimensions; }
    QString textSnippet() const { return m_textSnippet; }
    int textLineCount() const { return m_textLineCount; }
    bool textTruncated() const { return m_textTruncated; }
    QVariantList archiveEntries() const { return m_archiveEntries; }
    int archiveTotalEntries() const { return m_archiveTotalEntries; }
    QString archiveSummary() const { return m_archiveSummary; }
    QVariantList folderItems() const { return m_folderItems; }
    int folderChildFolders() const { return m_folderChildFolders; }
    int folderChildFiles() const { return m_folderChildFiles; }
    QString folderCalcSizeText() const { return m_folderCalcSizeText; }
    bool calculatingFolderSize() const { return m_calculatingFolderSize; }
    bool loading() const { return m_loading; }

    Q_INVOKABLE void inspectPath(const QString &filePath);
    Q_INVOKABLE void clear();
    Q_INVOKABLE void calculateFolderSize();

signals:
    void previewChanged();
    void folderSizeChanged();
    void loadingChanged();

private:
    void runInspect(const QString &filePath);

    QTimer m_debounce;
    QString m_pendingPath;
    std::atomic<uint64_t> m_gen{0};
    std::atomic<uint64_t> m_sizeGen{0};

    QString m_targetPath;
    QString m_fileName;
    QString m_previewKind = QStringLiteral("none");
    QString m_category;
    QString m_typeLabel;
    QString m_sizeText;
    QString m_modifiedText;
    QString m_imageUrl;
    QString m_imageDimensions;
    QString m_textSnippet;
    int m_textLineCount = 0;
    bool m_textTruncated = false;
    QVariantList m_archiveEntries;
    int m_archiveTotalEntries = 0;
    QString m_archiveSummary;
    QVariantList m_folderItems;
    int m_folderChildFolders = 0;
    int m_folderChildFiles = 0;
    QString m_folderCalcSizeText;
    bool m_calculatingFolderSize = false;
    bool m_loading = false;
};
