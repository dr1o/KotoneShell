#include "WinKeyHook.h"

#include <QDebug>

SoloWinKeyHook *SoloWinKeyHook::s_instance = nullptr;
static constexpr ULONG_PTR OUR_EXTRA_INFO = 0x5033524B; // "P3RK"

static void sendDummyF24() {
    INPUT arr[2]{};
    arr[0].type = INPUT_KEYBOARD;
    arr[0].ki.wVk = VK_F24;
    arr[0].ki.dwExtraInfo = OUR_EXTRA_INFO;
    arr[1].type = INPUT_KEYBOARD;
    arr[1].ki.wVk = VK_F24;
    arr[1].ki.dwFlags = KEYEVENTF_KEYUP;
    arr[1].ki.dwExtraInfo = OUR_EXTRA_INFO;
    SendInput(2, arr, sizeof(INPUT));
}

SoloWinKeyHook::SoloWinKeyHook(QObject *parent) : QObject(parent) {
    s_instance = this;
}

SoloWinKeyHook::~SoloWinKeyHook() {
    stop();
    if (s_instance == this) s_instance = nullptr;
}

void SoloWinKeyHook::configure(bool winEnabled, bool altTabEnabled) {
    m_winEnabled.store(winEnabled);
    m_altTabEnabled.store(altTabEnabled);
    if (!altTabEnabled) m_altTabActive = false;
    if (winEnabled || altTabEnabled) start();
    else stop();
}

void SoloWinKeyHook::start() {
    if (m_thread.joinable()) return;
    m_thread = std::thread(&SoloWinKeyHook::runLoop, this);
}

void SoloWinKeyHook::stop() {
    const DWORD tid = m_threadId.load();
    if (tid != 0) {
        PostThreadMessageW(tid, WM_QUIT, 0, 0);
    }
    if (m_thread.joinable()) {
        m_thread.join();
    }
    m_threadId.store(0);
}

LRESULT CALLBACK SoloWinKeyHook::hookProc(int nCode, WPARAM wParam, LPARAM lParam) {
    auto *self = s_instance;
    if (nCode >= 0 && self) {
        const auto *kb = reinterpret_cast<const KBDLLHOOKSTRUCT *>(lParam);
        if (kb->dwExtraInfo != OUR_EXTRA_INFO) {
            const DWORD vk = kb->vkCode;
            const DWORD flags = kb->flags;
            const bool isDown = (wParam == WM_KEYDOWN || wParam == WM_SYSKEYDOWN);
            const bool isUp = (wParam == WM_KEYUP || wParam == WM_SYSKEYUP);

            // 1. P3R Shop Alt+Tab Switcher (zero GIL, microsecond C++ hook!)
            if (self->m_altTabEnabled.load()) {
                const bool altHeld = (flags & LLKHF_ALTDOWN) != 0;
                if (vk == VK_TAB && isDown && altHeld) {
                    const bool ctrlHeld = (GetAsyncKeyState(VK_CONTROL) & 0x8000) != 0;
                    if (!ctrlHeld) {
                        const bool shiftHeld = (GetAsyncKeyState(VK_SHIFT) & 0x8000) != 0;
                        self->m_altTabActive = true;
                        emit self->altTabStep(shiftHeld ? -1 : 1);
                        return 1;
                    }
                } else if (self->m_altTabActive && vk == VK_TAB && isUp) {
                    self->m_altTabActive = false;
                    return 1;
                }
            }

            // 1b. Hijack Win+Shift+S / Ctrl+Win+S -> Native P3R Kotone Snip
            if (vk == 'S' && isDown) {
                const bool winHeld = ((GetAsyncKeyState(VK_LWIN) & 0x8000) != 0) ||
                                     ((GetAsyncKeyState(VK_RWIN) & 0x8000) != 0);
                if (winHeld) {
                    const bool shiftHeld = (GetAsyncKeyState(VK_SHIFT) & 0x8000) != 0;
                    const bool ctrlHeld = (GetAsyncKeyState(VK_CONTROL) & 0x8000) != 0;
                    if (shiftHeld || ctrlHeld) {
                        self->m_otherPressed = true;
                        sendDummyF24();
                        emit self->snipRequested();
                        return 1;
                    }
                }
            }

            // 2. Solo Left-Windows Key Tap
            if (self->m_winEnabled.load()) {
                if (vk == VK_LWIN) {
                    if (isDown) {
                        if (!self->m_winDown) {
                            self->m_winDown = true;
                            self->m_otherPressed = false;
                        }
                    } else if (isUp) {
                        if (self->m_winDown && !self->m_otherPressed) {
                            self->m_winDown = false;
                            // Dummy F24 suppresses Start Menu while letting VK_LWIN key-up pass through so Win never sticks!
                            sendDummyF24();
                            emit self->soloWinPressed();
                        } else {
                            self->m_winDown = false;
                            self->m_otherPressed = false;
                        }
                    }
                } else if (self->m_winDown && isDown) {
                    self->m_otherPressed = true;
                }
            }
        }
    }
    return CallNextHookEx(nullptr, nCode, wParam, lParam);
}

void SoloWinKeyHook::runLoop() {
    m_threadId.store(GetCurrentThreadId());
    m_winDown = false;
    m_otherPressed = false;
    m_altTabActive = false;

    HHOOK hook = SetWindowsHookExW(WH_KEYBOARD_LL, &SoloWinKeyHook::hookProc, nullptr, 0);
    if (!hook) {
        qWarning() << "SetWindowsHookExW failed:" << GetLastError();
        return;
    }
    qInfo() << "Native C++20 Keyboard hook installed (win=" << m_winEnabled.load()
            << ", altTab=" << m_altTabEnabled.load() << ")";

    MSG msg;
    while (GetMessageW(&msg, nullptr, 0, 0) > 0) {
        TranslateMessage(&msg);
        DispatchMessageW(&msg);
    }
    UnhookWindowsHookEx(hook);
    qInfo() << "Native C++20 Keyboard hook removed";
}
