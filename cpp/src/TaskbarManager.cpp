#include "TaskbarManager.h"

#include <QDebug>
#include <vector>

TaskbarManager::TaskbarManager() = default;

TaskbarManager::~TaskbarManager() {
    restore();
}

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

void TaskbarManager::setHidden(bool hide) {
    if (hide) {
        if (!m_hasOrigWorkArea) {
            if (SystemParametersInfoW(SPI_GETWORKAREA, 0, &m_origWorkArea, 0)) {
                m_hasOrigWorkArea = true;
            }
        }
        for (HWND h : findTaskbars()) {
            ShowWindow(h, SW_HIDE);
        }
        const int sw = GetSystemMetrics(SM_CXSCREEN);
        const int sh = GetSystemMetrics(SM_CYSCREEN);
        if (sw > 0 && sh > 0) {
            RECT full{0, 0, sw, sh};
            SystemParametersInfoW(SPI_SETWORKAREA, 0, &full, SPIF_SENDCHANGE);
        }
        m_hidden = true;
        qInfo() << "Windows taskbar hidden cleanly (" << sw << "x" << sh << ")";
    } else {
        restore();
    }
}

void TaskbarManager::restore() {
    if (!m_hidden) return;
    for (HWND h : findTaskbars()) {
        ShowWindow(h, SW_SHOW);
    }
    if (m_hasOrigWorkArea) {
        SystemParametersInfoW(SPI_SETWORKAREA, 0, &m_origWorkArea, SPIF_SENDCHANGE);
    }
    m_hidden = false;
    qInfo() << "Windows taskbar restored cleanly";
}
