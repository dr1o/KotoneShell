#include "FramelessWindowHelper.h"

#include <QCoreApplication>
#include <windows.h>
#include <windowsx.h>
#include <dwmapi.h>

FramelessWindowHelper::FramelessWindowHelper(QObject *parent)
    : QObject(parent) {
    QCoreApplication::instance()->installNativeEventFilter(this);
}

FramelessWindowHelper::~FramelessWindowHelper() {
    if (auto *app = QCoreApplication::instance()) {
        app->removeNativeEventFilter(this);
    }
}

void FramelessWindowHelper::setTitleBarHeight(int h) {
    if (m_titleBarHeight == h) return;
    m_titleBarHeight = h;
    emit titleBarHeightChanged();
}

void FramelessWindowHelper::setRightExcludeWidth(int w) {
    if (m_rightExcludeWidth == w) return;
    m_rightExcludeWidth = w;
    emit rightExcludeWidthChanged();
}

void FramelessWindowHelper::setLeftExcludeWidth(int w) {
    if (m_leftExcludeWidth == w) return;
    m_leftExcludeWidth = w;
    emit leftExcludeWidthChanged();
}

void FramelessWindowHelper::attachWindow(QObject *qmlWindow) {
    m_window = qobject_cast<QWindow *>(qmlWindow);
    if (!m_window) return;

    HWND hwnd = reinterpret_cast<HWND>(m_window->winId());
    m_hwnd = hwnd;
    if (!hwnd) return;

    // Enable native Aero Snap, edge resize, and taskbar animations on frameless window
    LONG style = GetWindowLongW(hwnd, GWL_STYLE);
    style |= WS_THICKFRAME | WS_MAXIMIZEBOX | WS_MINIMIZEBOX | WS_CAPTION | WS_SYSMENU;
    SetWindowLongW(hwnd, GWL_STYLE, style);

    // Subtle 1px DWM frame shadow for clean Windows 11 separation
    const MARGINS margins = {1, 1, 1, 1};
    DwmExtendFrameIntoClientArea(hwnd, &margins);

    SetWindowPos(hwnd, nullptr, 0, 0, 0, 0,
                 SWP_FRAMECHANGED | SWP_NOMOVE | SWP_NOSIZE | SWP_NOZORDER | SWP_NOACTIVATE);

    const bool maxNow = IsZoomed(hwnd) != FALSE;
    if (m_isMaximized != maxNow) {
        m_isMaximized = maxNow;
        emit isMaximizedChanged();
    }
}

void FramelessWindowHelper::minimizeWindow() {
    if (m_hwnd) {
        ShowWindow(static_cast<HWND>(m_hwnd), SW_MINIMIZE);
    } else if (m_window) {
        m_window->showMinimized();
    }
}

void FramelessWindowHelper::toggleMaximize() {
    if (m_hwnd) {
        HWND hwnd = static_cast<HWND>(m_hwnd);
        ShowWindow(hwnd, IsZoomed(hwnd) ? SW_RESTORE : SW_MAXIMIZE);
    } else if (m_window) {
        if (m_window->visibility() == QWindow::Maximized) m_window->showNormal();
        else m_window->showMaximized();
    }
}

void FramelessWindowHelper::closeWindow() {
    if (m_window) m_window->close();
}

void FramelessWindowHelper::startSystemDrag() {
    if (m_window) {
        m_window->startSystemMove();
    }
}

bool FramelessWindowHelper::nativeEventFilter(const QByteArray &eventType, void *message, qintptr *result) {
    if (eventType != "windows_generic_MSG" || !m_hwnd || !m_window) {
        return false;
    }

    auto *msg = static_cast<MSG *>(message);
    if (msg->hwnd != static_cast<HWND>(m_hwnd)) {
        return false;
    }

    if (msg->message == WM_NCCALCSIZE && msg->wParam == TRUE) {
        auto *params = reinterpret_cast<NCCALCSIZE_PARAMS *>(msg->lParam);
        if (IsZoomed(msg->hwnd)) {
            const int frameX = GetSystemMetrics(SM_CXSIZEFRAME) + GetSystemMetrics(SM_CXPADDEDBORDER);
            const int frameY = GetSystemMetrics(SM_CYSIZEFRAME) + GetSystemMetrics(SM_CXPADDEDBORDER);
            params->rgrc[0].left += frameX;
            params->rgrc[0].right -= frameX;
            params->rgrc[0].top += frameY;
            params->rgrc[0].bottom -= frameY;
        }
        *result = 0;
        return true;
    }

    if (msg->message == WM_SIZE) {
        const bool maxNow = (msg->wParam == SIZE_MAXIMIZED);
        if (m_isMaximized != maxNow) {
            m_isMaximized = maxNow;
            emit isMaximizedChanged();
        }
        return false;
    }

    if (msg->message == WM_XBUTTONDOWN) {
        const WORD btn = GET_XBUTTON_WPARAM(msg->wParam);
        if (btn == XBUTTON1) {
            emit mouseBackPressed();
            *result = TRUE;
            return true;
        }
        if (btn == XBUTTON2) {
            emit mouseForwardPressed();
            *result = TRUE;
            return true;
        }
        return false;
    }

    if (msg->message == WM_NCHITTEST) {
        RECT winRect{};
        GetWindowRect(msg->hwnd, &winRect);
        const int x = GET_X_LPARAM(msg->lParam);
        const int y = GET_Y_LPARAM(msg->lParam);

        const qreal dpr = m_window->devicePixelRatio();
        const int border = static_cast<int>(7 * dpr);
        const bool zoomed = IsZoomed(msg->hwnd) != FALSE;

        if (!zoomed) {
            const bool left = (x >= winRect.left && x < winRect.left + border);
            const bool right = (x < winRect.right && x >= winRect.right - border);
            const bool top = (y >= winRect.top && y < winRect.top + border);
            const bool bottom = (y < winRect.bottom && y >= winRect.bottom - border);

            if (top && left) { *result = HTTOPLEFT; return true; }
            if (top && right) { *result = HTTOPRIGHT; return true; }
            if (bottom && left) { *result = HTBOTTOMLEFT; return true; }
            if (bottom && right) { *result = HTBOTTOMRIGHT; return true; }
            if (left) { *result = HTLEFT; return true; }
            if (right) { *result = HTRIGHT; return true; }
            if (top) { *result = HTTOP; return true; }
            if (bottom) { *result = HTBOTTOM; return true; }
        }

        const int localX = x - winRect.left;
        const int localY = y - winRect.top;
        const int winW = winRect.right - winRect.left;
        const int titleH = static_cast<int>(m_titleBarHeight * dpr);
        const int exclR = static_cast<int>(m_rightExcludeWidth * dpr);
        const int exclL = static_cast<int>(m_leftExcludeWidth * dpr);

        if (localY >= 0 && localY < titleH && localX >= exclL && localX < (winW - exclR)) {
            *result = HTCAPTION;
            return true;
        }
    }

    return false;
}
