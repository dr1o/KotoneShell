"""
Zero-polling Windows SetWinEventHook (WINEVENT_OUTOFCONTEXT) monitor for
Minimize, Maximize, and Un-Maximize P5X diagonal slash transitions.
- 0.0% idle CPU, zero DLL injection, 100% anti-cheat safe.
"""
from __future__ import annotations

import ctypes
from ctypes import wintypes
import logging
import time
from PySide6.QtCore import QObject, Signal

log = logging.getLogger("kotone_shell.winevents")

user32 = ctypes.windll.user32

WINEVENT_OUTOFCONTEXT = 0x0000
WINEVENT_SKIPOWNPROCESS = 0x0002

EVENT_SYSTEM_FOREGROUND = 0x0003
EVENT_SYSTEM_MOVESIZEEND = 0x000B
EVENT_SYSTEM_MINIMIZESTART = 0x0016
EVENT_OBJECT_LOCATIONCHANGE = 0x800B
OBJID_WINDOW = 0
GWL_EXSTYLE = -20
GW_OWNER = 4
WS_EX_TOOLWINDOW = 0x00000080

WINEVENTPROC = ctypes.WINFUNCTYPE(
    None,
    wintypes.HANDLE,
    wintypes.DWORD,
    wintypes.HWND,
    wintypes.LONG,
    wintypes.LONG,
    wintypes.DWORD,
    wintypes.DWORD,
)

user32.SetWinEventHook.argtypes = [
    wintypes.DWORD,
    wintypes.DWORD,
    wintypes.HMODULE,
    WINEVENTPROC,
    wintypes.DWORD,
    wintypes.DWORD,
    wintypes.DWORD,
]
user32.SetWinEventHook.restype = wintypes.HANDLE
user32.UnhookWinEvent.argtypes = [wintypes.HANDLE]
user32.UnhookWinEvent.restype = wintypes.BOOL


def _is_top_level_app_window(hwnd: int) -> bool:
    if not hwnd or not user32.IsWindow(hwnd):
        return False
    if user32.GetWindow(hwnd, GW_OWNER):
        return False
    ex_style = user32.GetWindowLongW(hwnd, GWL_EXSTYLE)
    if ex_style & WS_EX_TOOLWINDOW:
        return False
    return user32.GetWindowTextLengthW(hwnd) > 0


class WindowEventWatcher(QObject):
    """Emits minimize/maximize/unmaximize events for real user app windows."""

    windowMinimized = Signal(int)
    windowMaximized = Signal(int)
    windowUnmaximized = Signal(int)
    windowMoveEnded = Signal(int)
    windowFocusSwitched = Signal(int, int)

    def __init__(self, fullscreen_guard=None) -> None:
        super().__init__()
        self._hooks: list[int] = []
        self._proc = None
        self._fullscreen_guard = fullscreen_guard
        self._zoomed_state: dict[int, bool] = {}
        self._last_fg_hwnd: int = 0
        self._last_fire_ts = 0.0
        self._suppress_until = 0.0

    def suppress_briefly(self, seconds: float = 0.9) -> None:
        self._suppress_until = max(self._suppress_until, time.monotonic() + seconds)

    def start(self) -> None:
        if self._hooks:
            return
        self._proc = WINEVENTPROC(self._on_event)
        flags = WINEVENT_OUTOFCONTEXT | WINEVENT_SKIPOWNPROCESS
        for ev_min, ev_max in (
            (EVENT_SYSTEM_FOREGROUND, EVENT_SYSTEM_FOREGROUND),
            (EVENT_SYSTEM_MOVESIZEEND, EVENT_SYSTEM_MOVESIZEEND),
            (EVENT_SYSTEM_MINIMIZESTART, EVENT_SYSTEM_MINIMIZESTART),
            (EVENT_OBJECT_LOCATIONCHANGE, EVENT_OBJECT_LOCATIONCHANGE),
        ):
            h = user32.SetWinEventHook(ev_min, ev_max, None, self._proc, 0, 0, flags)
            if h:
                self._hooks.append(h)

        # Seed current foreground window's zoomed state
        fg = int(user32.GetForegroundWindow() or 0)
        if _is_top_level_app_window(fg):
            self._zoomed_state[fg] = bool(user32.IsZoomed(fg))
            self._last_fg_hwnd = fg
        log.info("WindowEventWatcher attached (%d hooks, 0%% idle CPU)", len(self._hooks))

    def stop(self) -> None:
        for h in self._hooks:
            user32.UnhookWinEvent(h)
        self._hooks.clear()
        self._proc = None

    def _on_event(
        self,
        _hook,
        event: int,
        hwnd: int,
        id_object: int,
        id_child: int,
        _thread: int,
        _time: int,
    ) -> None:
        if not hwnd:
            return
        if self._fullscreen_guard is not None and self._fullscreen_guard():
            return
        now = time.monotonic()

        if event == EVENT_SYSTEM_FOREGROUND:
            h_int = int(hwnd)
            if _is_top_level_app_window(h_int):
                self._zoomed_state[h_int] = bool(user32.IsZoomed(h_int))
                prev_fg = self._last_fg_hwnd
                self._last_fg_hwnd = h_int
                if (
                    prev_fg
                    and prev_fg != h_int
                    and now > self._suppress_until
                    and (now - self._last_fire_ts > 0.25)
                ):
                    self._last_fire_ts = now
                    self.windowFocusSwitched.emit(prev_fg, h_int)
            return

        if event == EVENT_SYSTEM_MOVESIZEEND:
            if id_object == OBJID_WINDOW and _is_top_level_app_window(hwnd):
                if not user32.IsIconic(hwnd) and (now - self._last_fire_ts > 0.18):
                    self._last_fire_ts = now
                    self._zoomed_state[int(hwnd)] = bool(user32.IsZoomed(hwnd))
                    self.windowMoveEnded.emit(int(hwnd))
            return

        if event == EVENT_SYSTEM_MINIMIZESTART:
            if id_object == OBJID_WINDOW and _is_top_level_app_window(hwnd):
                if now - self._last_fire_ts > 0.18:
                    self._last_fire_ts = now
                    self.windowMinimized.emit(int(hwnd))
            return

        if event == EVENT_OBJECT_LOCATIONCHANGE:
            if id_object != OBJID_WINDOW or id_child != 0:
                return
            h_int = int(hwnd)
            if not user32.IsWindowVisible(h_int) or user32.IsIconic(h_int):
                return
            zoomed = bool(user32.IsZoomed(h_int))
            prev = self._zoomed_state.get(h_int)
            if prev is None:
                if _is_top_level_app_window(h_int):
                    self._zoomed_state[h_int] = zoomed
                return
            if zoomed != prev:
                self._zoomed_state[h_int] = zoomed
                if _is_top_level_app_window(h_int) and (now - self._last_fire_ts > 0.22):
                    self._last_fire_ts = now
                    if zoomed:
                        self.windowMaximized.emit(h_int)
                    else:
                        self.windowUnmaximized.emit(h_int)
