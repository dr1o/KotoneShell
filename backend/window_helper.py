"""
Win32 window activation & click-through OSD helpers for borderless Qt6 QML overlays.
"""
from __future__ import annotations

import ctypes
from PySide6.QtCore import QObject, Slot
from PySide6.QtGui import QCursor, QGuiApplication

user32 = ctypes.windll.user32
kernel32 = ctypes.windll.kernel32

ASFW_ANY = -1
SW_SHOW = 5
SW_SHOWNOACTIVATE = 4
HWND_TOP = 0
HWND_TOPMOST = -1
GWL_EXSTYLE = -20
WS_EX_TOOLWINDOW = 0x00000080
WS_EX_APPWINDOW = 0x00040000
WS_EX_TRANSPARENT = 0x00000020
WS_EX_LAYERED = 0x00080000
WS_EX_NOACTIVATE = 0x08000000
SWP_NOMOVE = 0x0002
SWP_NOSIZE = 0x0001
SWP_NOZORDER = 0x0004
SWP_NOACTIVATE = 0x0010
SWP_SHOWWINDOW = 0x0040
SWP_FRAMECHANGED = 0x0020


class WindowHelper(QObject):
    """Exposes reliable Win32 overlay activation, click-through OSD display, & monitor geometry to QML."""

    @Slot(QObject)
    def activateOverlay(self, qml_window: QObject) -> None:
        """Reliably bring an interactive frameless QML Window to foreground & give keyboard focus."""
        if qml_window is None:
            return
        try:
            hwnd = int(qml_window.winId())
        except Exception:
            return
        if not hwnd:
            return

        ex_style = user32.GetWindowLongW(hwnd, GWL_EXSTYLE)
        new_ex = (ex_style | WS_EX_TOOLWINDOW) & ~WS_EX_APPWINDOW
        if new_ex != ex_style:
            user32.SetWindowLongW(hwnd, GWL_EXSTYLE, new_ex)
            user32.SetWindowPos(
                hwnd, 0, 0, 0, 0, 0,
                SWP_NOMOVE | SWP_NOSIZE | SWP_NOZORDER | SWP_FRAMECHANGED,
            )

        fg_hwnd = user32.GetForegroundWindow()
        cur_tid = kernel32.GetCurrentThreadId()
        fg_tid = user32.GetWindowThreadProcessId(fg_hwnd, None) if fg_hwnd else 0

        attached = False
        if fg_tid and fg_tid != cur_tid:
            attached = bool(user32.AttachThreadInput(fg_tid, cur_tid, True))
        try:
            user32.AllowSetForegroundWindow(ASFW_ANY)
            user32.ShowWindow(hwnd, SW_SHOW)
            user32.BringWindowToTop(hwnd)
            user32.SetForegroundWindow(hwnd)
        finally:
            if attached:
                user32.AttachThreadInput(fg_tid, cur_tid, False)

    @Slot(QObject)
    def showPassiveOsd(self, qml_window: QObject) -> None:
        """Show a 100% click-through, non-focus-stealing topmost OSD over any app or game."""
        if qml_window is None:
            return
        try:
            hwnd = int(qml_window.winId())
        except Exception:
            return
        if not hwnd:
            return

        ex_style = user32.GetWindowLongW(hwnd, GWL_EXSTYLE)
        new_ex = (
            ex_style
            | WS_EX_TOOLWINDOW
            | WS_EX_TRANSPARENT
            | WS_EX_NOACTIVATE
        ) & ~WS_EX_APPWINDOW
        if new_ex != ex_style:
            user32.SetWindowLongW(hwnd, GWL_EXSTYLE, new_ex)

        user32.SetWindowPos(
            hwnd,
            HWND_TOPMOST,
            0, 0, 0, 0,
            SWP_NOMOVE | SWP_NOSIZE | SWP_NOACTIVATE | SWP_SHOWWINDOW | SWP_FRAMECHANGED,
        )
        # HWND_TOPMOST alone won't reorder an already-topmost window above another topmost window
        # (like DialogueHub); HWND_TOP moves it strictly to the very front of the topmost band.
        user32.SetWindowPos(
            hwnd,
            HWND_TOP,
            0, 0, 0, 0,
            SWP_NOMOVE | SWP_NOSIZE | SWP_NOACTIVATE | SWP_SHOWWINDOW,
        )
        user32.ShowWindow(hwnd, SW_SHOWNOACTIVATE)

    @Slot(QObject)
    def raiseInteractiveNoFocus(self, qml_window: QObject) -> None:
        """Raise a clickable topmost floating widget (e.g. Walkman) above DialogueHub without stealing focus."""
        if qml_window is None:
            return
        try:
            hwnd = int(qml_window.winId())
        except Exception:
            return
        if not hwnd:
            return

        ex_style = user32.GetWindowLongW(hwnd, GWL_EXSTYLE)
        new_ex = (
            (ex_style | WS_EX_TOOLWINDOW | WS_EX_NOACTIVATE)
            & ~WS_EX_APPWINDOW
            & ~WS_EX_TRANSPARENT
        )
        if new_ex != ex_style:
            user32.SetWindowLongW(hwnd, GWL_EXSTYLE, new_ex)

        user32.SetWindowPos(
            hwnd,
            HWND_TOPMOST,
            0, 0, 0, 0,
            SWP_NOMOVE | SWP_NOSIZE | SWP_NOACTIVATE | SWP_SHOWWINDOW | SWP_FRAMECHANGED,
        )
        # HWND_TOPMOST alone won't reorder an already-topmost window above another topmost window
        # (like DialogueHub); HWND_TOP moves it strictly to the very front of the topmost band.
        user32.SetWindowPos(
            hwnd,
            HWND_TOP,
            0, 0, 0, 0,
            SWP_NOMOVE | SWP_NOSIZE | SWP_NOACTIVATE | SWP_SHOWWINDOW,
        )

    @Slot(result="QVariantMap")
    def activeScreenGeometry(self) -> dict[str, int]:
        """Return logical geometry of the screen currently containing the cursor."""
        pos = QCursor.pos()
        screen = QGuiApplication.screenAt(pos) or QGuiApplication.primaryScreen()
        geo = screen.geometry()
        return {
            "x": geo.x(),
            "y": geo.y(),
            "width": geo.width(),
            "height": geo.height(),
        }

    @Slot(result="QVariantMap")
    def primaryScreenGeometry(self) -> dict[str, int]:
        """Return logical geometry of the primary screen."""
        screen = QGuiApplication.primaryScreen()
        geo = screen.geometry()
        return {
            "x": geo.x(),
            "y": geo.y(),
            "width": geo.width(),
            "height": geo.height(),
        }
