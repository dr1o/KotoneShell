#pragma once

#include <QImage>
#include <QObject>
#include <QQuickImageProvider>
#include <QString>
#include <QVariantList>

class WindowsIconProvider;

class WipeCaptureProvider : public QQuickImageProvider {
public:
    WipeCaptureProvider();
    QImage requestImage(const QString &id, QSize *size, const QSize &requestedSize) override;
};

class ActiveWindowsBackend : public QObject {
    Q_OBJECT
    Q_PROPERTY(QVariantList windows READ windows NOTIFY windowsChanged)
    Q_PROPERTY(QVariantList trayApps READ trayApps NOTIFY trayAppsChanged)
public:
    explicit ActiveWindowsBackend(WindowsIconProvider *icons, WipeCaptureProvider *wipe, QObject *parent = nullptr);

    QVariantList windows() const { return m_windows; }
    QVariantList trayApps() const { return m_trayApps; }

    Q_INVOKABLE void refresh();
    Q_INVOKABLE void refreshTrayApps();
    Q_INVOKABLE void switchWithWipe(qint64 hwnd);
    Q_INVOKABLE void focusWindow(qint64 hwnd);
    Q_INVOKABLE void activateWindow(qint64 hwnd) { focusWindow(hwnd); }
    Q_INVOKABLE void clearWipeCapture() {}
    Q_INVOKABLE void closeWindow(qint64 hwnd);
    Q_INVOKABLE void minimizeWindow(qint64 hwnd);
    Q_INVOKABLE void toggleMaximizeWindow(qint64 hwnd);
    Q_INVOKABLE void endTask(qint64 pid);
    Q_INVOKABLE void launchNewInstance(const QString &exePath);
    Q_INVOKABLE void openFileLocation(const QString &exePath);
    Q_INVOKABLE void openHiddenTrayIcons();

    Q_INVOKABLE void triggerMinimizeWipe(qint64 hwnd);
    Q_INVOKABLE void triggerMaximizeWipe(qint64 hwnd);
    Q_INVOKABLE void triggerUnmaximizeWipe(qint64 hwnd);
    Q_INVOKABLE void triggerWindowBoundsWipe(qint64 hwnd);
    Q_INVOKABLE void triggerFocusSwitchWipe(qint64 prevHwnd, qint64 nextHwnd);

signals:
    void windowsChanged();
    void trayAppsChanged();
    void wipeRequested(qint64 hwnd, int gx, int gy, int gw, int gh, bool hasCap, int seq, bool reverse, qint64 chainHwnd);

private:
    WindowsIconProvider *m_icons = nullptr;
    WipeCaptureProvider *m_wipe = nullptr;
    QVariantList m_windows;
    QVariantList m_trayApps;
    unsigned long m_myPid = 0;
    int m_seq = 0;
};
