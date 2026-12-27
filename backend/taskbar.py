"""
Clean, 100% reversible Windows 11 Taskbar Hider.
- Hides Shell_TrayWnd (and secondary monitor taskbars) via ShowWindow(SW_HIDE)
- Expands primary monitor work area so maximized apps reclaim the 48px bottom strip
- Automatically restores the Windows taskbar + original work area on toggle OFF or daemon quit
"""
from __future__ import annotations

import atexit
import ctypes
import logging
from ctypes import wintypes

log = logging.getLogger("kotone_shell.taskbar")

user32 = ctypes.windll.user32
SW_HIDE = 0
SW_SHOW = 5
SPI_SETWORKAREA = 0x002F
SPI_GETWORKAREA = 0x0030
SPIF_SENDCHANGE = 0x0002


class TaskbarManager:
    def __init__(self) -> None:
        self._hidden = False
        self._orig_work_area: wintypes.RECT | None = None
        atexit.register(self.restore)

    def _find_taskbars(self) -> list[int]:
        hwnds: list[int] = []
        primary = user32.FindWindowW("Shell_TrayWnd", None)
        if primary:
            hwnds.append(primary)
        # Secondary monitor taskbars
        sec = user32.FindWindowExW(0, 0, "Shell_SecondaryTrayWnd", None)
        while sec:
            hwnds.append(sec)
            sec = user32.FindWindowExW(0, sec, "Shell_SecondaryTrayWnd", None)
        return hwnds

    def set_hidden(self, hide: bool) -> None:
        want = bool(hide)
        try:
            if want:
                if self._orig_work_area is None:
                    r = wintypes.RECT()
                    if user32.SystemParametersInfoW(SPI_GETWORKAREA, 0, ctypes.byref(r), 0):
                        self._orig_work_area = r
                for hwnd in self._find_taskbars():
                    user32.ShowWindow(hwnd, SW_HIDE)
                # Reclaim full primary screen height for maximized windows
                sw = user32.GetSystemMetrics(0)
                sh = user32.GetSystemMetrics(1)
                if sw > 0 and sh > 0:
                    full_rect = wintypes.RECT(0, 0, sw, sh)
                    user32.SystemParametersInfoW(SPI_SETWORKAREA, 0, ctypes.byref(full_rect), SPIF_SENDCHANGE)
                self._hidden = True
                log.info("Windows taskbar hidden cleanly (work area expanded to %dx%d)", sw, sh)
            else:
                self.restore()
        except Exception as exc:
            log.warning("TaskbarManager.set_hidden(%s) failed: %s", want, exc)

    def restore(self) -> None:
        if not self._hidden:
            return
        try:
            for hwnd in self._find_taskbars():
                user32.ShowWindow(hwnd, SW_SHOW)
            if self._orig_work_area is not None:
                user32.SystemParametersInfoW(
                    SPI_SETWORKAREA, 0, ctypes.byref(self._orig_work_area), SPIF_SENDCHANGE
                )
            self._hidden = False
            log.info("Windows taskbar restored cleanly")
        except Exception as exc:
            log.warning("TaskbarManager.restore() failed: %s", exc)
