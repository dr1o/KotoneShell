"""
On-demand Win32 open-window enumerator & switcher for Top-Right Tucked Folder Tabs (Alt+Q).
Zero background polling: only snapshots visible taskbar windows when DialogueHub opens (~2ms).
"""
from __future__ import annotations

import ctypes
import hashlib
import os
import subprocess
from ctypes import wintypes
from PySide6.QtCore import Property, QObject, QSize, QTimer, Signal, Slot
from PySide6.QtGui import QGuiApplication, QImage
from PySide6.QtQuick import QQuickImageProvider

user32 = ctypes.windll.user32
gdi32 = ctypes.windll.gdi32
kernel32 = ctypes.windll.kernel32
dwmapi = ctypes.windll.dwmapi

GWL_EXSTYLE = -20
GW_OWNER = 4
WS_EX_TOOLWINDOW = 0x00000080
WS_EX_APPWINDOW = 0x00040000
DWMWA_EXTENDED_FRAME_BOUNDS = 9
DWMWA_CLOAKED = 14
PW_RENDERFULLCONTENT = 0x00000002
BI_RGB = 0
DIB_RGB_COLORS = 0
PROCESS_QUERY_LIMITED_INFORMATION = 0x1000
PROCESS_TERMINATE = 0x0001
SW_MINIMIZE = 6
SW_MAXIMIZE = 3
SW_RESTORE = 9
SW_SHOW = 5
WM_CLOSE = 0x0010
ASFW_ANY = -1


class _BITMAPINFOHEADER(ctypes.Structure):
    _fields_ = [
        ("biSize", wintypes.DWORD),
        ("biWidth", wintypes.LONG),
        ("biHeight", wintypes.LONG),
        ("biPlanes", wintypes.WORD),
        ("biBitCount", wintypes.WORD),
        ("biCompression", wintypes.DWORD),
        ("biSizeImage", wintypes.DWORD),
        ("biXPelsPerMeter", wintypes.LONG),
        ("biYPelsPerMeter", wintypes.LONG),
        ("biClrUsed", wintypes.DWORD),
        ("biClrImportant", wintypes.DWORD),
    ]


class _BITMAPINFO(ctypes.Structure):
    _fields_ = [("bmiHeader", _BITMAPINFOHEADER), ("bmiColors", wintypes.DWORD * 3)]


class WipeCaptureProvider(QQuickImageProvider):
    """Zero-disk 1-frame GPU texture provider for P5X Diagonal Window-Wipe Transition."""

    def __init__(self) -> None:
        super().__init__(QQuickImageProvider.ImageType.Image)
        self._img = QImage()

    def set_image(self, img: QImage) -> None:
        self._img = img

    def clear(self) -> None:
        self._img = QImage()

    def requestImage(self, id: str, size: QSize, requestedSize: QSize) -> QImage:  # type: ignore[override]
        if self._img.isNull():
            empty = QImage(2, 2, QImage.Format.Format_RGBA8888)
            empty.fill(0)
            size.setWidth(2)
            size.setHeight(2)
            return empty
        size.setWidth(self._img.width())
        size.setHeight(self._img.height())
        return self._img

_SKIP_TITLES = {
    "Program Manager",
    "Windows Input Experience",
    "Microsoft Text Input Application",
    "Default IME",
    "MSCTFIME UI",
}

_WNDENUMPROC = ctypes.WINFUNCTYPE(wintypes.BOOL, wintypes.HWND, wintypes.LPARAM)


def _get_exe_path(pid: int) -> str:
    hproc = kernel32.OpenProcess(PROCESS_QUERY_LIMITED_INFORMATION, False, pid)
    if not hproc:
        return ""
    try:
        buf = ctypes.create_unicode_buffer(512)
        size = wintypes.DWORD(512)
        if kernel32.QueryFullProcessImageNameW(hproc, 0, buf, ctypes.byref(size)):
            return buf.value
    finally:
        kernel32.CloseHandle(hproc)
    return ""


def _is_cloaked(hwnd: int) -> bool:
    cloaked = ctypes.c_int(0)
    res = dwmapi.DwmGetWindowAttribute(
        hwnd, DWMWA_CLOAKED, ctypes.byref(cloaked), ctypes.sizeof(cloaked)
    )
    return res == 0 and cloaked.value != 0


class ActiveWindowsBackend(QObject):
    windowsChanged = Signal()
    trayAppsChanged = Signal()
    # (hwnd, x, y, w, h, hasCapture, seq, reverseDir, chainHwnd)
    wipeRequested = Signal(int, int, int, int, int, bool, int, bool, int)

    def __init__(self, icon_provider, wipe_provider: WipeCaptureProvider | None = None) -> None:
        super().__init__()
        self._icon_provider = icon_provider
        self._wipe_provider = wipe_provider
        self._wipe_seq = 0
        self._windows: list[dict] = []
        self._tray_apps: list[dict] = []
        self._my_pid = os.getpid()
        self._last_foreground_hwnd = 0

    @Property("QVariantList", notify=windowsChanged)
    def windows(self) -> list[dict]:
        return self._windows

    @Property("QVariantList", notify=trayAppsChanged)
    def trayApps(self) -> list[dict]:
        return self._tray_apps

    def captureForegroundBeforeShell(self) -> None:
        """Snapshot the active user window right before Alt+Q / Win opens Kotone."""
        hwnd = int(user32.GetForegroundWindow() or 0)
        if not hwnd:
            return
        pid = wintypes.DWORD(0)
        user32.GetWindowThreadProcessId(hwnd, ctypes.byref(pid))
        if pid.value != self._my_pid:
            self._last_foreground_hwnd = hwnd

    @Slot()
    def refresh(self) -> None:
        found: list[dict] = []
        seen_hwnds: set[int] = set()

        def _enum_cb(hwnd: int, _lparam: int) -> bool:
            if not user32.IsWindowVisible(hwnd):
                return True
            if hwnd in seen_hwnds:
                return True

            ex_style = user32.GetWindowLongW(hwnd, GWL_EXSTYLE)
            if (ex_style & WS_EX_TOOLWINDOW) and not (ex_style & WS_EX_APPWINDOW):
                return True
            owner = user32.GetWindow(hwnd, GW_OWNER)
            if owner and not (ex_style & WS_EX_APPWINDOW):
                return True
            if _is_cloaked(hwnd):
                return True

            length = user32.GetWindowTextLengthW(hwnd)
            if length <= 0:
                return True
            buf = ctypes.create_unicode_buffer(length + 1)
            user32.GetWindowTextW(hwnd, buf, length + 1)
            title = buf.value.strip()
            if not title or title in _SKIP_TITLES:
                return True

            pid = wintypes.DWORD(0)
            user32.GetWindowThreadProcessId(hwnd, ctypes.byref(pid))
            if pid.value == self._my_pid:
                return True

            exe_path = _get_exe_path(pid.value)
            app_name = os.path.splitext(os.path.basename(exe_path))[0] if exe_path else ""
            icon_url = ""
            if exe_path:
                icon_id = "win_" + hashlib.md5(exe_path.lower().encode("utf-8")).hexdigest()[:10]
                self._icon_provider.register_path(icon_id, exe_path)
                icon_url = f"image://appicon/{icon_id}"

            seen_hwnds.add(hwnd)
            found.append(
                {
                    "hwnd": int(hwnd),
                    "pid": int(pid.value),
                    "exePath": exe_path,
                    "title": title,
                    "appName": app_name,
                    "icon": icon_url,
                    "isActive": int(hwnd) == self._last_foreground_hwnd,
                    "minimized": bool(user32.IsIconic(hwnd)),
                    "maximized": bool(user32.IsZoomed(hwnd)),
                }
            )
            return len(found) < 12

        user32.EnumWindows(_WNDENUMPROC(_enum_cb), 0)

        # Ensure the last active window sits at index 0 if present
        found.sort(key=lambda w: (not w["isActive"], w["minimized"]))
        self._windows = found
        self.windowsChanged.emit()

    @Slot()
    def refreshTrayApps(self) -> None:
        """Enumerate running user background/tray GUI apps (on demand, 0% idle CPU)."""
        visible_exes = {
            os.path.basename(w.get("exePath", "")).lower()
            for w in self._windows
            if w.get("exePath")
        }
        skip_exes = {
            "explorer.exe", "shellexperiencehost.exe", "startmenuexperiencehost.exe",
            "searchhost.exe", "textinputhost.exe", "applicationframehost.exe",
            "systemsettings.exe", "runtimebroker.exe", "ctfmon.exe", "sihost.exe",
            "taskhostw.exe", "dllhost.exe", "conhost.exe", "svchost.exe", "dwm.exe",
            "fontdrvhost.exe", "audiodg.exe", "smartscreen.exe", "securityhealthsystray.exe",
            "python.exe", "pythonw.exe", "wscript.exe", "cmd.exe", "powershell.exe",
            "widgets.exe", "widgetservice.exe", "phoneexperiencehost.exe", "lockapp.exe",
        }
        seen_exes: dict[str, dict] = {}

        def _tray_cb(hwnd: int, _lparam: int) -> bool:
            pid = wintypes.DWORD(0)
            user32.GetWindowThreadProcessId(hwnd, ctypes.byref(pid))
            p_val = int(pid.value)
            if p_val == self._my_pid or p_val <= 4:
                return True
            exe_path = _get_exe_path(p_val)
            if not exe_path:
                return True
            low_path = exe_path.lower()
            # Filter out core Windows OS directories so only real user tray/background apps appear
            if "\\windows\\system32\\" in low_path or "\\windows\\systemapps\\" in low_path:
                return True
            base = os.path.basename(low_path)
            if base in skip_exes or base in visible_exes or base in seen_exes:
                return True

            app_name = os.path.splitext(os.path.basename(exe_path))[0]
            icon_id = "tray_" + hashlib.md5(low_path.encode("utf-8")).hexdigest()[:10]
            self._icon_provider.register_path(icon_id, exe_path)
            seen_exes[base] = {
                "hwnd": int(hwnd),
                "pid": p_val,
                "exePath": exe_path,
                "title": app_name,
                "appName": base,
                "icon": f"image://appicon/{icon_id}",
                "isActive": False,
                "minimized": True,
                "maximized": False,
            }
            return len(seen_exes) < 14

        user32.EnumWindows(_WNDENUMPROC(_tray_cb), 0)
        self._tray_apps = sorted(seen_exes.values(), key=lambda x: x["title"].lower())
        self.trayAppsChanged.emit()

    @Slot(int)
    def activateWindow(self, hwnd: int) -> None:
        if not hwnd or not user32.IsWindow(hwnd):
            return
        if user32.IsIconic(hwnd):
            user32.ShowWindow(hwnd, SW_RESTORE)
        else:
            user32.ShowWindow(hwnd, SW_SHOW)

        fg_hwnd = user32.GetForegroundWindow()
        cur_tid = kernel32.GetCurrentThreadId()
        fg_tid = user32.GetWindowThreadProcessId(fg_hwnd, None) if fg_hwnd else 0

        attached = False
        if fg_tid and fg_tid != cur_tid:
            attached = bool(user32.AttachThreadInput(fg_tid, cur_tid, True))
        try:
            user32.AllowSetForegroundWindow(ASFW_ANY)
            user32.BringWindowToTop(hwnd)
            user32.SetForegroundWindow(hwnd)
        finally:
            if attached:
                user32.AttachThreadInput(fg_tid, cur_tid, False)
        self._last_foreground_hwnd = int(hwnd)

    @Slot(int)
    def closeWindow(self, hwnd: int) -> None:
        if not hwnd or not user32.IsWindow(hwnd):
            return
        user32.PostMessageW(hwnd, WM_CLOSE, 0, 0)
        QTimer.singleShot(180, self.refresh)

    @Slot(int)
    def endTask(self, pid: int) -> None:
        """Force-terminate a process cleanly (Taskbar 'End task')."""
        if not pid or pid == self._my_pid:
            return
        hproc = kernel32.OpenProcess(PROCESS_TERMINATE, False, int(pid))
        if hproc:
            try:
                kernel32.TerminateProcess(hproc, 1)
            finally:
                kernel32.CloseHandle(hproc)
        else:
            subprocess.Popen(
                ["taskkill", "/F", "/PID", str(int(pid))],
                creationflags=0x08000000,
            )
        QTimer.singleShot(220, self.refresh)

    @Slot(int)
    def minimizeWindow(self, hwnd: int) -> None:
        if hwnd and user32.IsWindow(hwnd):
            user32.ShowWindow(hwnd, SW_MINIMIZE)
            QTimer.singleShot(160, self.refresh)

    @Slot(int)
    def toggleMaximizeWindow(self, hwnd: int) -> None:
        if hwnd and user32.IsWindow(hwnd):
            if user32.IsZoomed(hwnd):
                user32.ShowWindow(hwnd, SW_RESTORE)
            else:
                user32.ShowWindow(hwnd, SW_MAXIMIZE)
            QTimer.singleShot(160, self.refresh)

    @Slot(str)
    def launchNewInstance(self, exe_path: str) -> None:
        if exe_path and os.path.exists(exe_path):
            try:
                subprocess.Popen([exe_path], cwd=os.path.dirname(exe_path) or None)
            except Exception:
                pass

    @Slot(str)
    def openFileLocation(self, exe_path: str) -> None:
        if exe_path and os.path.exists(exe_path):
            subprocess.Popen(["explorer.exe", f"/select,{exe_path}"])

    @Slot()
    def openHiddenTrayIcons(self) -> None:
        """Pop open Windows' native Hidden Tray Icons flyout (Win+B -> Enter / Space)."""
        # Send Win+B cleanly via SendInput, then Space to expand the tray chevron natively!
        VK_LWIN = 0x5B
        VK_B = 0x42
        VK_SPACE = 0x20
        KEYEVENTF_KEYUP = 0x0002

        def _tap_win_b() -> None:
            user32.keybd_event(VK_LWIN, 0, 0, 0)
            user32.keybd_event(VK_B, 0, 0, 0)
            user32.keybd_event(VK_B, 0, KEYEVENTF_KEYUP, 0)
            user32.keybd_event(VK_LWIN, 0, KEYEVENTF_KEYUP, 0)

        def _tap_space() -> None:
            user32.keybd_event(VK_SPACE, 0, 0, 0)
            user32.keybd_event(VK_SPACE, 0, KEYEVENTF_KEYUP, 0)

        QTimer.singleShot(40, _tap_win_b)
        QTimer.singleShot(150, _tap_space)

    @Slot()
    def clearWipeCapture(self) -> None:
        if self._wipe_provider is not None:
            self._wipe_provider.clear()

    def _capture_hwnd_image(self, hwnd: int, pw: int, ph: int) -> QImage | None:
        if pw <= 8 or ph <= 8 or pw > 4096 or ph > 2400:
            return None
        hdc_scr = user32.GetDC(0)
        if not hdc_scr:
            return None
        hdc_mem = gdi32.CreateCompatibleDC(hdc_scr)
        hbmp = gdi32.CreateCompatibleBitmap(hdc_scr, pw, ph)
        old = gdi32.SelectObject(hdc_mem, hbmp)
        try:
            ok = bool(user32.PrintWindow(hwnd, hdc_mem, PW_RENDERFULLCONTENT))
            if not ok:
                return None
            bmi = _BITMAPINFO()
            bmi.bmiHeader.biSize = ctypes.sizeof(_BITMAPINFOHEADER)
            bmi.bmiHeader.biWidth = pw
            bmi.bmiHeader.biHeight = -ph  # top-down
            bmi.bmiHeader.biPlanes = 1
            bmi.bmiHeader.biBitCount = 32
            bmi.bmiHeader.biCompression = BI_RGB
            buf = (ctypes.c_ubyte * (pw * ph * 4))()
            lines = gdi32.GetDIBits(hdc_mem, hbmp, 0, ph, buf, ctypes.byref(bmi), DIB_RGB_COLORS)
            if not lines:
                return None
            # Quick non-black sanity check (sample 16 points across the frame to avoid DRM black flash)
            raw = bytes(buf)
            non_zero = 0
            step = max(4, (pw * ph // 24) * 4)
            for off in range(0, len(raw) - 3, step):
                if raw[off] | raw[off + 1] | raw[off + 2]:
                    non_zero += 1
                    break
            if non_zero == 0:
                return None
            qimg = QImage(raw, pw, ph, pw * 4, QImage.Format.Format_ARGB32).copy()
            return qimg
        finally:
            gdi32.SelectObject(hdc_mem, old)
            gdi32.DeleteObject(hbmp)
            gdi32.DeleteDC(hdc_mem)
            user32.ReleaseDC(0, hdc_scr)

    @Slot(int)
    def switchWithWipe(self, hwnd: int) -> None:
        """Activate target window underneath a solid FeMC pink/emerald curtain, then peel Left->Right (zero black frames!)."""
        if not hwnd or not user32.IsWindow(hwnd):
            return
        screen = QGuiApplication.primaryScreen()
        dpr = float(screen.devicePixelRatio()) if screen else 1.0
        lx, ly, lw, lh = self._screen_logical_rect()

        # Activate/restore real window first so live pixels sit cleanly underneath the peeling curtain
        self.activateWindow(hwnd)

        rect = wintypes.RECT()
        res = dwmapi.DwmGetWindowAttribute(
            hwnd, DWMWA_EXTENDED_FRAME_BOUNDS, ctypes.byref(rect), ctypes.sizeof(rect)
        )
        if res != 0 or (rect.right - rect.left) <= 40:
            user32.GetWindowRect(hwnd, ctypes.byref(rect))
        pw = rect.right - rect.left
        ph = rect.bottom - rect.top
        if pw > 40 and ph > 40:
            lx = int(round(rect.left / dpr))
            ly = int(round(rect.top / dpr))
            lw = int(round(pw / dpr))
            lh = int(round(ph / dpr))

        if self._wipe_provider is not None:
            self._wipe_provider.clear()
        self._wipe_seq += 1
        self.wipeRequested.emit(0, lx, ly, lw, lh, False, self._wipe_seq, False, 0)

    def _screen_logical_rect(self) -> tuple[int, int, int, int]:
        screen = QGuiApplication.primaryScreen()
        geo = screen.geometry() if screen else None
        if geo:
            return geo.x(), geo.y(), geo.width(), geo.height()
        return 0, 0, 1920, 1080

    @Slot(int)
    def triggerMinimizeWipe(self, hwnd: int) -> None:
        """Full-screen Left-to-Right P5X diagonal slash when minimizing/hiding a window."""
        sx, sy, sw, sh = self._screen_logical_rect()
        if self._wipe_provider is not None:
            self._wipe_provider.clear()
        self._wipe_seq += 1
        self.wipeRequested.emit(0, sx, sy, sw, sh, False, self._wipe_seq, False, 0)

    @Slot(int)
    def triggerMaximizeWipe(self, hwnd: int) -> None:
        """Instant full-screen Left-to-Right P5X diagonal slash when maximizing (zero pre-counting!)."""
        sx, sy, sw, sh = self._screen_logical_rect()
        if self._wipe_provider is not None:
            self._wipe_provider.clear()
        self._wipe_seq += 1
        self.wipeRequested.emit(0, sx, sy, sw, sh, False, self._wipe_seq, False, 0)

    @Slot(int)
    def triggerUnmaximizeWipe(self, hwnd: int) -> None:
        """Stage 1 of Un-Maximize: instant full-screen Right-to-Left slash -> chains Stage 2 at new window size!"""
        sx, sy, sw, sh = self._screen_logical_rect()
        if self._wipe_provider is not None:
            self._wipe_provider.clear()
        self._wipe_seq += 1
        self.wipeRequested.emit(0, sx, sy, sw, sh, False, self._wipe_seq, True, int(hwnd))

    @Slot(int)
    def triggerWindowBoundsWipe(self, hwnd: int) -> None:
        """Stage 2 of Un-Maximize: measure the restored window's exact new (x, y, w, h) and wipe Left-to-Right!"""
        if not hwnd or not user32.IsWindow(hwnd) or user32.IsIconic(hwnd):
            return
        screen = QGuiApplication.primaryScreen()
        dpr = float(screen.devicePixelRatio()) if screen else 1.0
        rect = wintypes.RECT()
        res = dwmapi.DwmGetWindowAttribute(
            hwnd, DWMWA_EXTENDED_FRAME_BOUNDS, ctypes.byref(rect), ctypes.sizeof(rect)
        )
        if res != 0 or (rect.right - rect.left) <= 40:
            if not user32.GetWindowRect(hwnd, ctypes.byref(rect)):
                return
        pw = rect.right - rect.left
        ph = rect.bottom - rect.top
        if pw <= 40 or ph <= 40:
            return
        lx = int(round(rect.left / dpr))
        ly = int(round(rect.top / dpr))
        lw = int(round(pw / dpr))
        lh = int(round(ph / dpr))
        if self._wipe_provider is not None:
            self._wipe_provider.clear()
        self._wipe_seq += 1
        self.wipeRequested.emit(0, lx, ly, lw, lh, False, self._wipe_seq, False, 0)

    @Slot(int, int)
    def triggerFocusSwitchWipe(self, old_hwnd: int, new_hwnd: int) -> None:
        """Right-to-Left diagonal slash on old window -> chains Left-to-Right diagonal slash on new window!"""
        screen = QGuiApplication.primaryScreen()
        dpr = float(screen.devicePixelRatio()) if screen else 1.0
        lx, ly, lw, lh = self._screen_logical_rect()
        if old_hwnd and user32.IsWindow(old_hwnd) and not user32.IsIconic(old_hwnd):
            rect = wintypes.RECT()
            res = dwmapi.DwmGetWindowAttribute(
                old_hwnd, DWMWA_EXTENDED_FRAME_BOUNDS, ctypes.byref(rect), ctypes.sizeof(rect)
            )
            if res != 0 or (rect.right - rect.left) <= 40:
                user32.GetWindowRect(old_hwnd, ctypes.byref(rect))
            pw = rect.right - rect.left
            ph = rect.bottom - rect.top
            if pw > 40 and ph > 40:
                lx = int(round(rect.left / dpr))
                ly = int(round(rect.top / dpr))
                lw = int(round(pw / dpr))
                lh = int(round(ph / dpr))
        if self._wipe_provider is not None:
            self._wipe_provider.clear()
        self._wipe_seq += 1
        self.wipeRequested.emit(0, lx, ly, lw, lh, False, self._wipe_seq, True, int(new_hwnd))
