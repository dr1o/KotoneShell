#pragma once

#include <QFileSystemWatcher>
#include <QObject>
#include <QString>
#include <QTimer>
#include <QVariantList>

class SfxManager;

class ExplorerController : public QObject {
    Q_OBJECT
    Q_PROPERTY(bool darkHour READ darkHour NOTIFY themeChanged)
    Q_PROPERTY(bool makoto READ makoto NOTIFY themeChanged)
    Q_PROPERTY(QString protagonist READ protagonist NOTIFY themeChanged)
    Q_PROPERTY(bool sfxEnabled READ sfxEnabled WRITE setSfxEnabled NOTIFY sfxEnabledChanged)
    Q_PROPERTY(QVariantList drives READ drives NOTIFY drivesChanged)
    Q_PROPERTY(QVariantList quickPins READ quickPins NOTIFY quickPinsChanged)
    Q_PROPERTY(QString rootDir READ rootDir CONSTANT)
    Q_PROPERTY(QString userName READ userName CONSTANT)
    Q_PROPERTY(QString computerName READ computerName CONSTANT)

public:
    explicit ExplorerController(SfxManager *sfx, QObject *parent = nullptr);
    ~ExplorerController() override = default;

    bool darkHour() const { return m_darkHour; }
    bool makoto() const { return m_makoto; }
    QString protagonist() const { return m_protagonist; }
    bool sfxEnabled() const { return m_sfxEnabled; }
    void setSfxEnabled(bool enabled);

    QVariantList drives() const { return m_drives; }
    QVariantList quickPins() const { return m_quickPins; }
    QString rootDir() const;
    QString userName() const { return m_userName; }
    QString computerName() const { return m_computerName; }

    Q_INVOKABLE void refreshDrives();
    Q_INVOKABLE void refreshTheme();
    Q_INVOKABLE bool pinFolder(const QString &path, const QString &label = QString());
    Q_INVOKABLE bool unpinFolder(const QString &path);
    Q_INVOKABLE bool isPinned(const QString &path) const;
    Q_INVOKABLE void openExternal(const QString &path);
    Q_INVOKABLE void openInTerminal(const QString &dirPath);
    Q_INVOKABLE void openInCode(const QString &path);
    Q_INVOKABLE void openNewWindow(const QString &initialPath = QString());
    Q_INVOKABLE void copyText(const QString &text);
    Q_INVOKABLE QString formatSize(qint64 bytes) const;
    Q_INVOKABLE QString resolvePathInput(const QString &input) const;
    Q_INVOKABLE bool pathExists(const QString &path) const;

signals:
    void themeChanged();
    void sfxEnabledChanged();
    void drivesChanged();
    void quickPinsChanged();

private:
    void loadPins();
    void savePins() const;
    QString pinsFilePath() const;

    SfxManager *m_sfx = nullptr;
    QFileSystemWatcher m_settingsWatcher;
    QTimer m_themeClock;

    bool m_darkHour = false;
    bool m_makoto = false;
    QString m_protagonist = QStringLiteral("kotone");
    bool m_sfxEnabled = true;

    QString m_userName;
    QString m_computerName;
    QVariantList m_drives;
    QVariantList m_quickPins;
};
