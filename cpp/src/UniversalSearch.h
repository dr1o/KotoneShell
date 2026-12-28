#pragma once

#include <QHash>
#include <QObject>
#include <QString>
#include <QVariantList>
#include <QVariantMap>

class AppScanner;
class WindowsIconProvider;

class UniversalSearch : public QObject {
    Q_OBJECT
public:
    explicit UniversalSearch(AppScanner *scanner, WindowsIconProvider *icons, QObject *parent = nullptr);

    Q_INVOKABLE QVariantList searchInstant(const QString &query);
    Q_INVOKABLE QVariantList instantSearch(const QString &query) { return searchInstant(query); }
    Q_INVOKABLE QVariantList itemsForTab(int tabIndex); // 0=Pinned, 1=Apps, 2=Frequent, 3=Files, 4=Settings
    Q_INVOKABLE bool togglePin(const QVariantMap &item);
    Q_INVOKABLE bool isPinned(const QString &itemId) const;
    Q_INVOKABLE int launchCount(const QString &itemId) const;
    Q_INVOKABLE void searchFilesAsync(const QString &query);
    Q_INVOKABLE bool execute(const QString &itemId, bool revealFolder = false);

signals:
    void fileResultsReady(const QString &query, const QVariantList &items);
    void pinsChanged();
    void usageChanged();

private:
    void loadPins();
    void savePins() const;
    void loadUsage();
    void saveUsage() const;
    void recordUsage(const QString &itemId, const QVariantMap &meta = {});
    QVariantList settingsCatalog(const QString &query) const;
    QVariantList recentFilesCatalog();

    AppScanner *m_scanner = nullptr;
    WindowsIconProvider *m_icons = nullptr;
    QHash<QString, QString> m_filePaths;
    QVariantList m_pins;
    QHash<QString, QVariantMap> m_usage; // itemId -> {count, lastUsed, name, subtitle, category, hasIcon, iconId, glyph}
};
