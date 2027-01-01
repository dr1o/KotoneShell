#include "TaskbarManager.h"

#include <QDebug>
#include <vector>

static std::vector<HWND> findTaskbars() {
    std::vector<HWND> out;
    if (HWND primary = FindWindowW(L"Shell_TrayWnd", nullptr)) {
        out.push_back(primary);
    }
    HWND sec = FindWindowExW(nullptr, nullptr, L"Shell_SecondaryTrayWnd", nullptr);
    while (sec) {
        out.push_back(sec);
        sec = FindWindowExW(nullptr, sec, L"Shell_SecondaryTrayWnd", nullptr);
    }
    return out;
}

TaskbarManager::TaskbarManager() {
    // Lightweight Win11 guard: explorer.exe un-hides Shell_TrayWnd on WM_SETTINGCHANGE,
    // refresh-rate switches, tray alerts, or bottom-edge auto-hide hover.
    m_guardTimer.setInterval(350);
    m_guardTimer.setTimerType(Qt::CoarseTimer);
    QObject::connect(&m_guardTimer, &QTimer::timeout, [this]() {
        if (m_hidden) enforceHidden();
    });
}

TaskbarManager::~TaskbarManager() {
    restore();
}

void TaskbarManager::enforceHidden() {
    for (HWND h : findTaskbars()) {
        if (IsWindowVisible(h)) {
            ShowWindow(h, SW_HIDE);
            SetWindowPos(h, nullptr, 0, 0, 0, 0,
                         SWP_HIDEWINDOW | SWP_NOMOVE | SWP_NOSIZE | SWP_NOZORDER | SWP_NOACTIVATE);
        }
    }
}

void TaskbarManager::setHidden(bool hide) {
    if (hide) {
        if (!m_hasOrigWorkArea) {
            if (SystemParametersInfoW(SPI_GETWORKAREA, 0, &m_origWorkArea, 0)) {
                m_hasOrigWorkArea = true;
            }
        }
        // Apply work area FIRST so explorer.exe's WM_SETTINGCHANGE handling doesn't immediately un-hide the taskbar.
        const int sw = GetSystemMetrics(SM_CXSCREEN);
        const int sh = GetSystemMetrics(SM_CYSCREEN);
        if (sw > 0 && sh > 0) {
            RECT full{0, 0, sw, sh};
            SystemParametersInfoW(SPI_SETWORKAREA, 0, &full, SPIF_SENDCHANGE);
        }
        m_hidden = true;
        enforceHidden();
        // Catch explorer.exe's async WM_SETTINGCHANGE un-hide right after SPI_SETWORKAREA
        QTimer::singleShot(120, [this]() {
            if (m_hidden) enforceHidden();
        });
        if (!m_guardTimer.isActive()) {
            m_guardTimer.start();
        }
        qInfo() << "Windows taskbar hidden cleanly (" << sw << "x" << sh << ")";
    } else {
        restore();
    }
}

void TaskbarManager::restore() {
    m_guardTimer.stop();
    if (!m_hidden) return;
    m_hidden = false;
    for (HWND h : findTaskbars()) {
        ShowWindow(h, SW_SHOW);
        SetWindowPos(h, nullptr, 0, 0, 0, 0,
                     SWP_SHOWWINDOW | SWP_NOMOVE | SWP_NOSIZE | SWP_NOZORDER | SWP_NOACTIVATE);
    }
    if (m_hasOrigWorkArea) {
        SystemParametersInfoW(SPI_SETWORKAREA, 0, &m_origWorkArea, SPIF_SENDCHANGE);
    }
    qInfo() << "Windows taskbar restored cleanly";
}
