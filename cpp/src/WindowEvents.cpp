#include "WindowEvents.h"

#include <QDebug>

WindowEventWatcher *WindowEventWatcher::s_instance = nullptr;

static bool isTopLevelAppWindow(HWND hwnd) {
    if (!hwnd || !IsWindow(hwnd)) return false;
    if (GetWindow(hwnd, GW_OWNER) != nullptr) return false;
    const LONG_PTR ex = GetWindowLongPtrW(hwnd, GWL_EXSTYLE);
    if (ex & WS_EX_TOOLWINDOW) return false;
    return GetWindowTextLengthW(hwnd) > 0;
}

WindowEventWatcher::WindowEventWatcher(QObject *parent) : QObject(parent) {
    s_instance = this;
    m_clock.start();
}

WindowEventWatcher::~WindowEventWatcher() {
    stop();
    if (s_instance == this) s_instance = nullptr;
}

void WindowEventWatcher::setFullscreenGuard(std::function<bool()> guard) {
    m_fullscreenGuard = std::move(guard);
}

void WindowEventWatcher::suppressBriefly(double seconds) {
    const qint64 target = m_clock.elapsed() + static_cast<qint64>(seconds * 1000.0);
    if (target > m_suppressUntilMs) m_suppressUntilMs = target;
}

void WindowEventWatcher::start() {
    if (!m_hooks.empty()) return;
    const DWORD flags = WINEVENT_OUTOFCONTEXT | WINEVENT_SKIPOWNPROCESS;
    const DWORD events[] = {
        EVENT_SYSTEM_FOREGROUND,
        EVENT_SYSTEM_MOVESIZEEND,
        EVENT_SYSTEM_MINIMIZESTART,
        EVENT_OBJECT_LOCATIONCHANGE,
    };
    for (DWORD ev : events) {
        if (HWINEVENTHOOK h = SetWinEventHook(ev, ev, nullptr, &WindowEventWatcher::eventProc, 0, 0, flags)) {
            m_hooks.push_back(h);
        }
    }
    if (HWND fg = GetForegroundWindow(); isTopLevelAppWindow(fg)) {
        const auto key = reinterpret_cast<qint64>(fg);
        m_zoomedState.insert(key, IsZoomed(fg) != 0);
        m_lastFgHwnd = key;
    }
    qInfo() << "Native C++20 WindowEventWatcher attached (" << m_hooks.size() << " hooks, 0% idle CPU)";
}

void WindowEventWatcher::stop() {
    for (HWINEVENTHOOK h : m_hooks) {
        UnhookWinEvent(h);
    }
    m_hooks.clear();
}

void CALLBACK WindowEventWatcher::eventProc(HWINEVENTHOOK, DWORD event, HWND hwnd,
                                            LONG idObject, LONG, DWORD, DWORD) {
    if (s_instance) s_instance->handleEvent(event, hwnd, idObject);
}

void WindowEventWatcher::handleEvent(DWORD event, HWND hwnd, LONG idObject) {
    if (!hwnd) return;
    if (m_fullscreenGuard && m_fullscreenGuard()) return;

    const qint64 now = m_clock.elapsed();
    const auto hInt = reinterpret_cast<qint64>(hwnd);

    if (event == EVENT_SYSTEM_FOREGROUND) {
        if (isTopLevelAppWindow(hwnd)) {
            m_zoomedState.insert(hInt, IsZoomed(hwnd) != 0);
            const qint64 prev = m_lastFgHwnd;
            m_lastFgHwnd = hInt;
            if (prev && prev != hInt && now > m_suppressUntilMs && (now - m_lastFireMs > 250)) {
                m_lastFireMs = now;
                emit windowFocusSwitched(prev, hInt);
            }
        }
        return;
    }

    if (event == EVENT_SYSTEM_MOVESIZEEND) {
        if (now > m_suppressUntilMs && (now - m_lastFireMs > 220) && isTopLevelAppWindow(hwnd)) {
            m_zoomedState.insert(hInt, IsZoomed(hwnd) != 0);
            m_lastFireMs = now;
            emit windowMoveEnded(hInt);
        }
        return;
    }

    if (event == EVENT_SYSTEM_MINIMIZESTART) {
        if (now > m_suppressUntilMs && (now - m_lastFireMs > 250) && isTopLevelAppWindow(hwnd)) {
            m_lastFireMs = now;
            emit windowMinimized(hInt);
        }
        return;
    }

    if (event == EVENT_OBJECT_LOCATIONCHANGE && idObject == OBJID_WINDOW) {
        if (now <= m_suppressUntilMs || (now - m_lastFireMs <= 260)) return;
        if (!isTopLevelAppWindow(hwnd) || IsIconic(hwnd)) return;
        const bool zoomed = IsZoomed(hwnd) != 0;
        const auto it = m_zoomedState.constFind(hInt);
        if (it == m_zoomedState.constEnd()) {
            m_zoomedState.insert(hInt, zoomed);
            return;
        }
        if (zoomed != it.value()) {
            m_zoomedState.insert(hInt, zoomed);
            m_lastFireMs = now;
            if (zoomed) emit windowMaximized(hInt);
            else emit windowUnmaximized(hInt);
        }
    }
}
