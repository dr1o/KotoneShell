#pragma once

#include <QHash>
#include <QObject>
#include <QString>
#include <QVariantList>

class AppScanner;
class WindowsIconProvider;

class UniversalSearch : public QObject {
    Q_OBJECT
public:
    explicit UniversalSearch(AppScanner *scanner, WindowsIconProvider *icons, QObject *parent = nullptr);

    Q_INVOKABLE QVariantList searchInstant(const QString &query);
    Q_INVOKABLE QVariantList instantSearch(const QString &query) { return searchInstant(query); }
    Q_INVOKABLE void searchFilesAsync(const QString &query);
    Q_INVOKABLE bool execute(const QString &itemId, bool revealFolder = false);

signals:
    void fileResultsReady(const QString &query, const QVariantList &items);

private:
    AppScanner *m_scanner = nullptr;
    WindowsIconProvider *m_icons = nullptr;
    QHash<QString, QString> m_filePaths;
};
