"""
Zero-polling Windows keyboard interceptor (WH_KEYBOARD_LL):
1. Solo Left-Windows key tap -> summons Kotone Dialogue Hub (optional, toggleable).
2. Alt+Tab / Alt+Shift+Tab -> summons FeMC Shop-style Window Switcher (optional, toggleable).
   - Alt key-up ALWAYS passes through to Windows so Alt can never stick!
   - Win+E/D/L/Shift+S/etc. and Ctrl+Alt+Tab pass through 100% natively.
"""
from __future__ import annotations

import ctypes
from ctypes import wintypes
import logging
import threading
from PySide6.QtCore import QObject, Signal

log = logging.getLogger("kotone_shell.winkey")

user32 = ctypes.windll.user32
kernel32 = ctypes.windll.kernel32

WH_KEYBOARD_LL = 13
WM_KEYDOWN = 0x0100
WM_KEYUP = 0x0101
WM_SYSKEYDOWN = 0x0104
WM_SYSKEYUP = 0x0105
WM_QUIT = 0x0012

VK_TAB = 0x09
VK_SHIFT = 0x10
VK_CONTROL = 0x11
VK_ESCAPE = 0x1B
VK_LWIN = 0x5B
VK_RWIN = 0x5C
VK_F24 = 0x87
VK_LMENU = 0xA4
VK_RMENU = 0xA5
LLKHF_ALTDOWN = 0x20

INPUT_KEYBOARD = 1
KEYEVENTF_KEYUP = 0x0002
OUR_EXTRA_INFO = 0x5033524B  # "P3RK"

ULONG_PTR = ctypes.c_uint64 if ctypes.sizeof(ctypes.c_void_p) == 8 else ctypes.c_uint32


class KBDLLHOOKSTRUCT(ctypes.Structure):
    _fields_ = [
        ("vkCode", wintypes.DWORD),
        ("scanCode", wintypes.DWORD),
        ("flags", wintypes.DWORD),
        ("time", wintypes.DWORD),
        ("dwExtraInfo", ULONG_PTR),
    ]


class KEYBDINPUT(ctypes.Structure):
    _fields_ = [
        ("wVk", wintypes.WORD),
        ("wScan", wintypes.WORD),
        ("dwFlags", wintypes.DWORD),
        ("time", wintypes.DWORD),
        ("dwExtraInfo", ULONG_PTR),
    ]


class _INPUT_UNION(ctypes.Union):
    _fields_ = [("ki", KEYBDINPUT), ("_pad", ctypes.c_byte * 32)]


class INPUT(ctypes.Structure):
    _fields_ = [("type", wintypes.DWORD), ("u", _INPUT_UNION)]


HOOKPROC = ctypes.WINFUNCTYPE(ctypes.c_ssize_t, ctypes.c_int, wintypes.WPARAM, wintypes.LPARAM)

user32.SetWindowsHookExW.argtypes = [ctypes.c_int, HOOKPROC, wintypes.HINSTANCE, wintypes.DWORD]
user32.SetWindowsHookExW.restype = wintypes.HANDLE
user32.CallNextHookEx.argtypes = [wintypes.HANDLE, ctypes.c_int, wintypes.WPARAM, wintypes.LPARAM]
user32.CallNextHookEx.restype = ctypes.c_ssize_t
user32.UnhookWindowsHookEx.argtypes = [wintypes.HANDLE]
user32.UnhookWindowsHookEx.restype = wintypes.BOOL
user32.SendInput.argtypes = [wintypes.UINT, ctypes.POINTER(INPUT), ctypes.c_int]
user32.SendInput.restype = wintypes.UINT
user32.PostThreadMessageW.argtypes = [wintypes.DWORD, wintypes.UINT, wintypes.WPARAM, wintypes.LPARAM]


def _send_dummy_f24() -> None:
    """Suppress Windows Start Menu activation cleanly without sticking LWin."""
    arr = (INPUT * 2)()
    arr[0].type = INPUT_KEYBOARD
    arr[0].u.ki = KEYBDINPUT(VK_F24, 0, 0, 0, OUR_EXTRA_INFO)
    arr[1].type = INPUT_KEYBOARD
    arr[1].u.ki = KEYBDINPUT(VK_F24, 0, KEYEVENTF_KEYUP, 0, OUR_EXTRA_INFO)
    user32.SendInput(2, arr, ctypes.sizeof(INPUT))


class SoloWinKeyHook(QObject):
    """Lightweight WH_KEYBOARD_LL monitor for Solo-Win and P3R Shop Alt+Tab."""

    soloWinPressed = Signal()
    altTabStep = Signal(int)
    altTabCommit = Signal()
    altTabCancel = Signal()
    snipRequested = Signal()

    def __init__(self) -> None:
        super().__init__()
        self._win_enabled = False
        self._alttab_enabled = False
        self._thread: threading.Thread | None = None
        self._thread_id: int = 0
        self._hook_handle = None
        self._win_down = False
        self._other_pressed = False
        self._alttab_active = False
        self._proc = None

    def configure(self, win_enabled: bool, alttab_enabled: bool) -> None:
        self._win_enabled = bool(win_enabled)
        self._alttab_enabled = bool(alttab_enabled)
        if not self._alttab_enabled:
            self._alttab_active = False
        if self._win_enabled or self._alttab_enabled:
            self.start()
        else:
            self.stop()

    def start(self) -> None:
        if self._thread is not None and self._thread.is_alive():
            return
        self._thread = threading.Thread(target=self._run_loop, daemon=True)
        self._thread.start()

    def stop(self) -> None:
        self._win_enabled = False
        self._alttab_enabled = False
        self._alttab_active = False
        if self._thread_id:
            user32.PostThreadMessageW(self._thread_id, WM_QUIT, 0, 0)
        if self._thread is not None and self._thread.is_alive():
            self._thread.join(timeout=1.0)
        self._thread = None
        self._thread_id = 0

    def set_enabled(self, enabled: bool) -> None:
        self.configure(enabled, self._alttab_enabled)

    def _run_loop(self) -> None:
        self._thread_id = kernel32.GetCurrentThreadId()
        self._win_down = False
        self._other_pressed = False
        self._alttab_active = False

        def _callback(nCode: int, wParam: int, lParam: int) -> int:
            if nCode >= 0:
                kb = ctypes.cast(lParam, ctypes.POINTER(KBDLLHOOKSTRUCT)).contents
                if kb.dwExtraInfo != OUR_EXTRA_INFO:
                    vk = int(kb.vkCode)
                    flags = int(kb.flags)
                    is_down = wParam in (WM_KEYDOWN, WM_SYSKEYDOWN)
                    is_up = wParam in (WM_KEYUP, WM_SYSKEYUP)

                    # ── 1. P3R Shop Alt+Tab Switcher (toggle/menu mode: Alt+Tab opens & steps, Arrows+Enter picks!) ──
                    if self._alttab_enabled:
                        alt_held = bool(flags & LLKHF_ALTDOWN)
                        if vk == VK_TAB and is_down and alt_held:
                            ctrl_held = bool(user32.GetAsyncKeyState(VK_CONTROL) & 0x8000)
                            if not ctrl_held:
                                shift_held = bool(user32.GetAsyncKeyState(VK_SHIFT) & 0x8000)
                                self._alttab_active = True
                                self.altTabStep.emit(-1 if shift_held else 1)
                                return 1
                        elif self._alttab_active and vk == VK_TAB and is_up:
                            self._alttab_active = False
                            return 1

                    # ── 1b. Hijack Win+Shift+S / Ctrl+Win+S -> Native P3R Kotone Snip (kills Windows Snipping Tool!) ──
                    if vk == 0x53 and is_down:  # 'S'
                        win_held = bool(
                            (user32.GetAsyncKeyState(VK_LWIN) & 0x8000)
                            or (user32.GetAsyncKeyState(VK_RWIN) & 0x8000)
                        )
                        if win_held:
                            shift_held = bool(user32.GetAsyncKeyState(VK_SHIFT) & 0x8000)
                            ctrl_held = bool(user32.GetAsyncKeyState(VK_CONTROL) & 0x8000)
                            if shift_held or ctrl_held:
                                self._other_pressed = True
                                _send_dummy_f24()
                                self.snipRequested.emit()
                                return 1

                    # ── 2. Solo Left-Windows Key Tap ──
                    if self._win_enabled:
                        if vk == VK_LWIN:
                            if is_down:
                                if not self._win_down:
                                    self._win_down = True
                                    self._other_pressed = False
                            elif is_up:
                                if self._win_down and not self._other_pressed:
                                    self._win_down = False
                                    _send_dummy_f24()
                                    self.soloWinPressed.emit()
                                else:
                                    self._win_down = False
                                self._other_pressed = False
                        elif vk != VK_RWIN:
                            if self._win_down and is_down:
                                self._other_pressed = True

            return user32.CallNextHookEx(self._hook_handle, nCode, wParam, lParam)

        self._proc = HOOKPROC(_callback)
        self._hook_handle = user32.SetWindowsHookExW(WH_KEYBOARD_LL, self._proc, None, 0)
        if not self._hook_handle:
            log.warning("Failed to install keyboard hook")
            return

        log.info(
            "Keyboard hook installed (replaceWinKey=%s, customAltTab=%s)",
            self._win_enabled,
            self._alttab_enabled,
        )
        msg = wintypes.MSG()
        while user32.GetMessageW(ctypes.byref(msg), None, 0, 0) > 0:
            user32.TranslateMessage(ctypes.byref(msg))
            user32.DispatchMessageW(ctypes.byref(msg))

        if self._hook_handle:
            user32.UnhookWindowsHookEx(self._hook_handle)
            self._hook_handle = None
        log.info("Keyboard hook removed")
