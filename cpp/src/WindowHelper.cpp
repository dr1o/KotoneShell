#include "WindowHelper.h"

#include <QCursor>
#include <QGuiApplication>
#include <QScreen>
#include <QWindow>
#include <windows.h>

WindowHelper::WindowHelper(QObject *parent) : QObject(parent) {}

static HWND toHwnd(QObject *obj) {
    auto *w = qobject_cast<QWindow *>(obj);
    if (!w) return nullptr;
    return reinterpret_cast<HWND>(w->winId());
}

void WindowHelper::activateOverlay(QObject *qmlWindow) {
    HWND hwnd = toHwnd(qmlWindow);
    if (!hwnd) return;

    LONG_PTR exStyle = GetWindowLongPtrW(hwnd, GWL_EXSTYLE);
    LONG_PTR newEx = (exStyle | WS_EX_TOOLWINDOW) & ~WS_EX_APPWINDOW;
    if (newEx != exStyle) {
        SetWindowLongPtrW(hwnd, GWL_EXSTYLE, newEx);
        SetWindowPos(hwnd, nullptr, 0, 0, 0, 0,
                     SWP_NOMOVE | SWP_NOSIZE | SWP_NOZORDER | SWP_FRAMECHANGED);
    }

    HWND fg = GetForegroundWindow();
    DWORD curTid = GetCurrentThreadId();
    DWORD fgTid = fg ? GetWindowThreadProcessId(fg, nullptr) : 0;

    bool attached = false;
    if (fgTid && fgTid != curTid) {
        attached = AttachThreadInput(fgTid, curTid, TRUE) != 0;
    }
    AllowSetForegroundWindow(ASFW_ANY);
    ShowWindow(hwnd, SW_SHOW);
    BringWindowToTop(hwnd);
    SetForegroundWindow(hwnd);
    if (attached) {
        AttachThreadInput(fgTid, curTid, FALSE);
    }
}

void WindowHelper::showPassiveOsd(QObject *qmlWindow) {
    HWND hwnd = toHwnd(qmlWindow);
    if (!hwnd) return;

    LONG_PTR exStyle = GetWindowLongPtrW(hwnd, GWL_EXSTYLE);
    LONG_PTR newEx = (exStyle | WS_EX_TOOLWINDOW | WS_EX_TRANSPARENT | WS_EX_NOACTIVATE) & ~WS_EX_APPWINDOW;
    if (newEx != exStyle) {
        SetWindowLongPtrW(hwnd, GWL_EXSTYLE, newEx);
    }

    SetWindowPos(hwnd, HWND_TOPMOST, 0, 0, 0, 0,
                 SWP_NOMOVE | SWP_NOSIZE | SWP_NOACTIVATE | SWP_SHOWWINDOW | SWP_FRAMECHANGED);
    SetWindowPos(hwnd, HWND_TOP, 0, 0, 0, 0,
                 SWP_NOMOVE | SWP_NOSIZE | SWP_NOACTIVATE | SWP_SHOWWINDOW);
    ShowWindow(hwnd, SW_SHOWNOACTIVATE);
}

void WindowHelper::raiseInteractiveNoFocus(QObject *qmlWindow) {
    HWND hwnd = toHwnd(qmlWindow);
    if (!hwnd) return;

    LONG_PTR exStyle = GetWindowLongPtrW(hwnd, GWL_EXSTYLE);
    LONG_PTR newEx = ((exStyle | WS_EX_TOOLWINDOW | WS_EX_NOACTIVATE) & ~WS_EX_APPWINDOW) & ~WS_EX_TRANSPARENT;
    if (newEx != exStyle) {
        SetWindowLongPtrW(hwnd, GWL_EXSTYLE, newEx);
    }

    SetWindowPos(hwnd, HWND_TOPMOST, 0, 0, 0, 0,
                 SWP_NOMOVE | SWP_NOSIZE | SWP_NOACTIVATE | SWP_SHOWWINDOW | SWP_FRAMECHANGED);
    SetWindowPos(hwnd, HWND_TOP, 0, 0, 0, 0,
                 SWP_NOMOVE | SWP_NOSIZE | SWP_NOACTIVATE | SWP_SHOWWINDOW);
}

QVariantMap WindowHelper::activeScreenGeometry() const {
    const QPoint pos = QCursor::pos();
    QScreen *scr = QGuiApplication::screenAt(pos);
    if (!scr) scr = QGuiApplication::primaryScreen();
    const QRect g = scr ? scr->geometry() : QRect(0, 0, 1920, 1080);
    return {
        {QStringLiteral("x"), g.x()},
        {QStringLiteral("y"), g.y()},
        {QStringLiteral("width"), g.width()},
        {QStringLiteral("height"), g.height()},
    };
}

QVariantMap WindowHelper::primaryScreenGeometry() const {
    QScreen *scr = QGuiApplication::primaryScreen();
    const QRect g = scr ? scr->geometry() : QRect(0, 0, 1920, 1080);
    return {
        {QStringLiteral("x"), g.x()},
        {QStringLiteral("y"), g.y()},
        {QStringLiteral("width"), g.width()},
        {QStringLiteral("height"), g.height()},
    };
}
