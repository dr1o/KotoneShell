#pragma once

#include <QElapsedTimer>
#include <QHash>
#include <QObject>
#include <functional>
#include <vector>
#include <windows.h>

class WindowEventWatcher : public QObject {
    Q_OBJECT
public:
    explicit WindowEventWatcher(QObject *parent = nullptr);
    ~WindowEventWatcher() override;

    void setFullscreenGuard(std::function<bool()> guard);
    void suppressBriefly(double seconds = 0.9);
    void start();
    void stop();

signals:
    void windowMinimized(qint64 hwnd);
    void windowMaximized(qint64 hwnd);
    void windowUnmaximized(qint64 hwnd);
    void windowMoveEnded(qint64 hwnd);
    void windowFocusSwitched(qint64 prevHwnd, qint64 nextHwnd);

private:
    static void CALLBACK eventProc(HWINEVENTHOOK hook, DWORD event, HWND hwnd,
                                   LONG idObject, LONG idChild, DWORD thread, DWORD time);
    void handleEvent(DWORD event, HWND hwnd, LONG idObject);

    static WindowEventWatcher *s_instance;
    std::vector<HWINEVENTHOOK> m_hooks;
    std::function<bool()> m_fullscreenGuard;
    QHash<qint64, bool> m_zoomedState;
    qint64 m_lastFgHwnd = 0;
    QElapsedTimer m_clock;
    qint64 m_lastFireMs = 0;
    qint64 m_suppressUntilMs = 0;
};
