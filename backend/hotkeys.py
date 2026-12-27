"""
Win32 Global Hotkey Manager using Qt's native event filter (WM_HOTKEY).
Zero polling threads, zero keyboard hooks. Supports live re-binding from CONFIG!
"""
from __future__ import annotations

import ctypes
from ctypes import wintypes
from typing import Callable

from PySide6.QtCore import QAbstractNativeEventFilter, QObject, Signal

user32 = ctypes.windll.user32

WM_HOTKEY = 0x0312
MOD_ALT = 0x0001
MOD_CONTROL = 0x0002
MOD_SHIFT = 0x0004
MOD_WIN = 0x0008
MOD_NOREPEAT = 0x4000

VK_SPACE = 0x20
VK_C = 0x43
VK_M = 0x4D
VK_P = 0x50
VK_Q = 0x51
VK_S = 0x53
VK_T = 0x54
VK_O = 0x4F

_NAMED_VKS: dict[str, int] = {
    "SPACE": 0x20,
    "TAB": 0x09,
    "ENTER": 0x0D,
    "RETURN": 0x0D,
    "BACKSPACE": 0x08,
    "INSERT": 0x2D,
    "DELETE": 0x2E,
    "HOME": 0x24,
    "END": 0x23,
    "PGUP": 0x21,
    "PGDN": 0x22,
    "UP": 0x26,
    "DOWN": 0x28,
    "LEFT": 0x25,
    "RIGHT": 0x27,
    "`": 0xC0,
    "TILDE": 0xC0,
    "-": 0xBD,
    "=": 0xBB,
    "[": 0xDB,
    "]": 0xDD,
    ";": 0xBA,
    "'": 0xDE,
    ",": 0xBC,
    ".": 0xBE,
    "/": 0xBF,
    "\\": 0xDC,
}
for _i in range(1, 13):
    _NAMED_VKS[f"F{_i}"] = 0x6F + _i


def parse_hotkey(combo: str) -> tuple[int, int] | None:
    """Parse strings like 'Alt+Q', 'Ctrl+Shift+Space', 'Ctrl+F1' into (win32_mods, vk)."""
    if not combo or not isinstance(combo, str):
        return None
    parts = [p.strip() for p in combo.split("+") if p.strip()]
    if not parts:
        return None

    mods = 0
    key_token = ""
    for p in parts:
        up = p.upper()
        if up in ("ALT",):
            mods |= MOD_ALT
        elif up in ("CTRL", "CONTROL"):
            mods |= MOD_CONTROL
        elif up in ("SHIFT",):
            mods |= MOD_SHIFT
        elif up in ("WIN", "META", "SUPER"):
            mods |= MOD_WIN
        else:
            key_token = up

    if not key_token:
        return None
    # Require at least one modifier unless it's a function key (F1-F12)
    if mods == 0 and not (key_token.startswith("F") and key_token[1:].isdigit()):
        return None

    if key_token in _NAMED_VKS:
        return mods, _NAMED_VKS[key_token]
    if len(key_token) == 1 and ("A" <= key_token <= "Z" or "0" <= key_token <= "9"):
        return mods, ord(key_token)
    return None


class _MSG(ctypes.Structure):
    _fields_ = [
        ("hwnd", wintypes.HWND),
        ("message", wintypes.UINT),
        ("wParam", wintypes.WPARAM),
        ("lParam", wintypes.LPARAM),
        ("time", wintypes.DWORD),
        ("pt", wintypes.POINT),
    ]


class _HotkeyEventFilter(QAbstractNativeEventFilter):
    def __init__(self, on_hotkey: Callable[[int], None]) -> None:
        super().__init__()
        self._on_hotkey = on_hotkey

    def nativeEventFilter(self, eventType, message):  # type: ignore[override]
        if eventType in (b"windows_generic_MSG", b"windows_dispatcher_MSG"):
            msg = ctypes.cast(int(message), ctypes.POINTER(_MSG)).contents
            if msg.message == WM_HOTKEY:
                self._on_hotkey(int(msg.wParam))
                return True, 0
        return False, 0


class GlobalHotkeyManager(QObject):
    """Registers Win32 global hotkeys and emits `triggered(name)` on press."""

    triggered = Signal(str)

    def __init__(self, app) -> None:
        super().__init__()
        self._app = app
        self._id_to_name: dict[int, str] = {}
        self._next_id = 100
        self._filter = _HotkeyEventFilter(self._handle_id)
        self._app.installNativeEventFilter(self._filter)

    def register(self, name: str, modifiers: int, vk: int) -> bool:
        hk_id = self._next_id
        self._next_id += 1
        ok = bool(user32.RegisterHotKey(None, hk_id, modifiers | MOD_NOREPEAT, vk))
        if ok:
            self._id_to_name[hk_id] = name
        return ok

    def register_combo(self, name: str, combo: str) -> bool:
        parsed = parse_hotkey(combo)
        if not parsed:
            return False
        mods, vk = parsed
        return self.register(name, mods, vk)

    def clear_bindings(self) -> None:
        """Unregister all Win32 hotkeys while keeping the native event filter active."""
        for hk_id in list(self._id_to_name.keys()):
            user32.UnregisterHotKey(None, hk_id)
        self._id_to_name.clear()

    def unregister_all(self) -> None:
        self.clear_bindings()
        self._app.removeNativeEventFilter(self._filter)

    def _handle_id(self, hk_id: int) -> None:
        name = self._id_to_name.get(hk_id)
        if name:
            self.triggered.emit(name)
