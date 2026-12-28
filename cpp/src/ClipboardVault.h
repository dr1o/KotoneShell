#pragma once

#include <QHash>
#include <QImage>
#include <QObject>
#include <QQuickImageProvider>
#include <QSet>
#include <QString>
#include <QVariantList>

class ClipboardImageProvider : public QQuickImageProvider {
public:
    ClipboardImageProvider();
    void put(const QString &key, const QImage &img);
    void remove(const QString &key);
    void clearExcept(const QSet<QString> &keep);
    QImage get(const QString &key) const;
    QImage requestImage(const QString &id, QSize *size, const QSize &requestedSize) override;

private:
    QHash<QString, QImage> m_images;
};

class ClipboardVaultBackend : public QObject {
    Q_OBJECT
    Q_PROPERTY(QVariantList items READ items NOTIFY itemsChanged)
    Q_PROPERTY(QVariantList memos READ memos NOTIFY memosChanged)
public:
    explicit ClipboardVaultBackend(ClipboardImageProvider *provider, QObject *parent = nullptr);

    QVariantList items() const { return m_items; }
    QVariantList memos() const { return m_memos; }

    Q_INVOKABLE void pasteItem(const QString &itemId, bool autoPaste = true);
    Q_INVOKABLE void togglePin(const QString &itemId);
    Q_INVOKABLE void deleteItem(const QString &itemId);
    Q_INVOKABLE void clearUnpinned();

    Q_INVOKABLE void addMemo(const QString &text);
    Q_INVOKABLE void deleteMemo(const QString &memoId);
    Q_INVOKABLE void copyMemo(const QString &memoId);

signals:
    void itemsChanged();
    void memosChanged();

private:
    void onClipboardChanged();
    void captureCurrent();
    void pruneItems();
    QString memosPath() const;
    void loadMemos();
    void saveMemos() const;

    ClipboardImageProvider *m_provider = nullptr;
    QVariantList m_items;
    QVariantList m_memos;
    bool m_ignoreNext = false;
    int m_seq = 0;
};
