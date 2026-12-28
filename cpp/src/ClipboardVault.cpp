#include "ClipboardVault.h"
#include "SettingsStore.h"

#include <QClipboard>
#include <QCryptographicHash>
#include <QDateTime>
#include <QDir>
#include <QFile>
#include <QGuiApplication>
#include <QJsonArray>
#include <QJsonDocument>
#include <QJsonObject>
#include <QMimeData>
#include <QTimer>
#include <windows.h>

ClipboardImageProvider::ClipboardImageProvider() : QQuickImageProvider(QQuickImageProvider::Image) {}

void ClipboardImageProvider::put(const QString &key, const QImage &img) { m_images.insert(key, img); }
void ClipboardImageProvider::remove(const QString &key) { m_images.remove(key); }
QImage ClipboardImageProvider::get(const QString &key) const { return m_images.value(key); }

void ClipboardImageProvider::clearExcept(const QSet<QString> &keep) {
    for (auto it = m_images.begin(); it != m_images.end();) {
        if (!keep.contains(it.key())) it = m_images.erase(it);
        else ++it;
    }
}

QImage ClipboardImageProvider::requestImage(const QString &id, QSize *size, const QSize &) {
    const QString key = id.section('?', 0, 0);
    const QImage img = m_images.value(key);
    if (img.isNull()) {
        QImage fb(1, 1, QImage::Format_ARGB32);
        fb.fill(0);
        if (size) *size = fb.size();
        return fb;
    }
    if (size) *size = img.size();
    return img;
}

ClipboardVaultBackend::ClipboardVaultBackend(ClipboardImageProvider *provider, QObject *parent)
    : QObject(parent), m_provider(provider) {
    loadMemos();
    if (QClipboard *cb = QGuiApplication::clipboard()) {
        connect(cb, &QClipboard::dataChanged, this, &ClipboardVaultBackend::onClipboardChanged);
        captureCurrent();
    }
}

void ClipboardVaultBackend::onClipboardChanged() {
    if (m_ignoreNext) {
        m_ignoreNext = false;
        return;
    }
    captureCurrent();
}

void ClipboardVaultBackend::captureCurrent() {
    QClipboard *cb = QGuiApplication::clipboard();
    if (!cb) return;
    const QMimeData *mime = cb->mimeData();
    if (!mime) return;

    const QString nowStr = QDateTime::currentDateTime().toString(QStringLiteral("HH:mm"));

    if (mime->hasImage()) {
        const QImage img = cb->image();
        if (!img.isNull() && img.width() > 2 && img.height() > 2) {
            const QImage thumb = img.scaled(16, 16);
            QCryptographicHash md5(QCryptographicHash::Md5);
            md5.addData(QStringLiteral("%1x%2").arg(img.width()).arg(img.height()).toUtf8());
            md5.addData(QByteArrayView(reinterpret_cast<const char *>(thumb.constBits()), thumb.sizeInBytes()));
            const QString h = QString::fromLatin1(md5.result().toHex().left(12));

            int found = -1;
            for (int i = 0; i < m_items.size(); ++i) {
                if (m_items[i].toMap().value(QStringLiteral("hash")).toString() == h) { found = i; break; }
            }
            if (found >= 0) {
                QVariantMap m = m_items.takeAt(found).toMap();
                m.insert(QStringLiteral("timeStr"), nowStr);
                m_items.prepend(m);
            } else {
                const QString key = QStringLiteral("img_%1").arg(++m_seq);
                if (m_provider) m_provider->put(key, img.copy());
                m_items.prepend(QVariantMap{
                    {QStringLiteral("id"), key},
                    {QStringLiteral("hash"), h},
                    {QStringLiteral("kind"), QStringLiteral("image")},
                    {QStringLiteral("text"), QStringLiteral("Image (%1 × %2)").arg(img.width()).arg(img.height())},
                    {QStringLiteral("preview"), QStringLiteral("image://clipimg/%1").arg(key)},
                    {QStringLiteral("timeStr"), nowStr},
                    {QStringLiteral("pinned"), false},
                });
            }
            pruneItems();
            emit itemsChanged();
            return;
        }
    }

    if (mime->hasText()) {
        const QString txt = cb->text().trimmed();
        if (txt.isEmpty()) return;
        const QString h = QString::fromLatin1(
            QCryptographicHash::hash(txt.toUtf8(), QCryptographicHash::Md5).toHex().left(12));
        int found = -1;
        for (int i = 0; i < m_items.size(); ++i) {
            if (m_items[i].toMap().value(QStringLiteral("hash")).toString() == h) { found = i; break; }
        }
        if (found >= 0) {
            QVariantMap m = m_items.takeAt(found).toMap();
            m.insert(QStringLiteral("timeStr"), nowStr);
            m_items.prepend(m);
        } else {
            QString prev = txt;
            prev.replace('\r', ' ').replace('\n', ' ');
            m_items.prepend(QVariantMap{
                {QStringLiteral("id"), QStringLiteral("txt_%1").arg(++m_seq)},
                {QStringLiteral("hash"), h},
                {QStringLiteral("kind"), QStringLiteral("text")},
                {QStringLiteral("text"), txt},
                {QStringLiteral("preview"), prev.left(160)},
                {QStringLiteral("timeStr"), nowStr},
                {QStringLiteral("pinned"), false},
            });
        }
        pruneItems();
        emit itemsChanged();
    }
}

void ClipboardVaultBackend::pruneItems() {
    QVariantList pinned, unpinned;
    for (const QVariant &v : m_items) {
        if (v.toMap().value(QStringLiteral("pinned")).toBool()) pinned.push_back(v);
        else unpinned.push_back(v);
    }
    int imgCount = 0;
    QVariantList kept;
    for (const QVariant &v : unpinned) {
        const auto m = v.toMap();
        if (m.value(QStringLiteral("kind")).toString() == QLatin1String("image")) {
            if (imgCount >= 8) continue;
            ++imgCount;
        }
        if (kept.size() < 40) kept.push_back(v);
    }
    m_items = pinned + kept;
    QSet<QString> keepImgs;
    for (const QVariant &v : m_items) {
        const auto m = v.toMap();
        if (m.value(QStringLiteral("kind")).toString() == QLatin1String("image")) {
            keepImgs.insert(m.value(QStringLiteral("id")).toString());
        }
    }
    if (m_provider) m_provider->clearExcept(keepImgs);
}

void ClipboardVaultBackend::pasteItem(const QString &itemId, bool autoPaste) {
    QClipboard *cb = QGuiApplication::clipboard();
    if (!cb) return;
    for (const QVariant &v : m_items) {
        const auto m = v.toMap();
        if (m.value(QStringLiteral("id")).toString() == itemId) {
            m_ignoreNext = true;
            if (m.value(QStringLiteral("kind")).toString() == QLatin1String("image")) {
                if (m_provider) {
                    const QImage img = m_provider->get(itemId);
                    if (!img.isNull()) cb->setImage(img);
                }
            } else {
                cb->setText(m.value(QStringLiteral("text")).toString());
            }
            if (autoPaste) {
                QTimer::singleShot(110, []() {
                    keybd_event(VK_CONTROL, 0, 0, 0);
                    keybd_event('V', 0, 0, 0);
                    keybd_event('V', 0, KEYEVENTF_KEYUP, 0);
                    keybd_event(VK_CONTROL, 0, KEYEVENTF_KEYUP, 0);
                });
            }
            return;
        }
    }
}

void ClipboardVaultBackend::togglePin(const QString &itemId) {
    for (int i = 0; i < m_items.size(); ++i) {
        QVariantMap m = m_items[i].toMap();
        if (m.value(QStringLiteral("id")).toString() == itemId) {
            m.insert(QStringLiteral("pinned"), !m.value(QStringLiteral("pinned")).toBool());
            m_items[i] = m;
            break;
        }
    }
    pruneItems();
    emit itemsChanged();
}

void ClipboardVaultBackend::deleteItem(const QString &itemId) {
    for (int i = 0; i < m_items.size(); ++i) {
        if (m_items[i].toMap().value(QStringLiteral("id")).toString() == itemId) {
            m_items.removeAt(i);
            break;
        }
    }
    if (m_provider) m_provider->remove(itemId);
    emit itemsChanged();
}

void ClipboardVaultBackend::clearUnpinned() {
    QVariantList pinned;
    QSet<QString> keepImgs;
    for (const QVariant &v : m_items) {
        const auto m = v.toMap();
        if (m.value(QStringLiteral("pinned")).toBool()) {
            pinned.push_back(v);
            if (m.value(QStringLiteral("kind")).toString() == QLatin1String("image")) {
                keepImgs.insert(m.value(QStringLiteral("id")).toString());
            }
        }
    }
    m_items = pinned;
    if (m_provider) m_provider->clearExcept(keepImgs);
    emit itemsChanged();
}

QString ClipboardVaultBackend::memosPath() const {
    return QDir(SettingsStore::rootDir()).filePath(QStringLiteral("memos.json"));
}

void ClipboardVaultBackend::loadMemos() {
    m_memos.clear();
    QFile f(memosPath());
    if (!f.open(QIODevice::ReadOnly)) return;
    const auto doc = QJsonDocument::fromJson(f.readAll());
    if (!doc.isArray()) return;
    for (const auto &v : doc.array()) {
        if (v.isObject()) m_memos.push_back(v.toObject().toVariantMap());
    }
}

void ClipboardVaultBackend::saveMemos() const {
    QJsonArray arr;
    for (const QVariant &v : m_memos) arr.push_back(QJsonObject::fromVariantMap(v.toMap()));
    QFile f(memosPath());
    if (f.open(QIODevice::WriteOnly | QIODevice::Truncate)) {
        f.write(QJsonDocument(arr).toJson(QJsonDocument::Indented));
    }
}

void ClipboardVaultBackend::addMemo(const QString &text) {
    const QString clean = text.trimmed();
    if (clean.isEmpty()) return;
    m_memos.prepend(QVariantMap{
        {QStringLiteral("id"), QStringLiteral("m_%1").arg(QDateTime::currentMSecsSinceEpoch())},
        {QStringLiteral("text"), clean},
        {QStringLiteral("timeStr"), QDateTime::currentDateTime().toString(QStringLiteral("MM/dd HH:mm"))},
    });
    saveMemos();
    emit memosChanged();
}

void ClipboardVaultBackend::deleteMemo(const QString &memoId) {
    for (int i = 0; i < m_memos.size(); ++i) {
        if (m_memos[i].toMap().value(QStringLiteral("id")).toString() == memoId) {
            m_memos.removeAt(i);
            break;
        }
    }
    saveMemos();
    emit memosChanged();
}

void ClipboardVaultBackend::copyMemo(const QString &memoId) {
    for (const QVariant &v : m_memos) {
        const auto m = v.toMap();
        if (m.value(QStringLiteral("id")).toString() == memoId) {
            if (QClipboard *cb = QGuiApplication::clipboard()) {
                m_ignoreNext = true;
                cb->setText(m.value(QStringLiteral("text")).toString());
            }
            return;
        }
    }
}
