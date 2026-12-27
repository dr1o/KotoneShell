"""
MSI Thin 15 / Windows 11 Native Hardware Control backend:
  1. Display Refresh Rate switcher (144 Hz <-> 60 Hz) via ChangeDisplaySettings
  2. Event-driven AC/Battery Auto-Hz switching (WM_POWERBROADCAST, 0.0% idle CPU!)
  3. Windows 11 Modern Standby Power Mode (Power Saver / Balanced / Best Performance)
  4. Zero-polling Fullscreen Game Guard (prevents bottom-edge trigger & wipes mid-game)
"""
from __future__ import annotations

import ctypes
import logging
import os
import uuid
from ctypes import wintypes

import psutil
import win32api
import win32con
from PySide6.QtCore import Property, QAbstractNativeEventFilter, QObject, QTimer, Signal, Slot

from backend.settings import load_settings, save_settings

log = logging.getLogger("kotone_shell.hardware")

user32 = ctypes.windll.user32
powrprof = ctypes.windll.powrprof

WM_POWERBROADCAST = 0x0218
PBT_APMPOWERSTATUSCHANGE = 0x000A

WS_CAPTION = 0x00C00000
GWL_STYLE = -16


class GUID(ctypes.Structure):
    _fields_ = [
        ("Data1", wintypes.DWORD),
        ("Data2", wintypes.WORD),
        ("Data3", wintypes.WORD),
        ("Data4", ctypes.c_ubyte * 8),
    ]

    @classmethod
    def from_str(cls, s: str) -> "GUID":
        u = uuid.UUID(s)
        d4 = (ctypes.c_ubyte * 8)(*u.bytes[8:])
        return cls(u.time_low, u.time_mid, u.time_hi_version, d4)

    def to_str(self) -> str:
        raw = (
            self.Data1.to_bytes(4, "big")
            + self.Data2.to_bytes(2, "big")
            + self.Data3.to_bytes(2, "big")
            + bytes(self.Data4)
        )
        return str(uuid.UUID(bytes=raw)).upper()


POWER_MODES = {
    "saver": "961CC777-2547-4F9D-8174-7D86181B8A7A",
    "balanced": "00000000-0000-0000-0000-000000000000",
    "performance": "DED574B5-45A0-4F42-8737-46345C09C238",
}
GUID_TO_MODE = {v: k for k, v in POWER_MODES.items()}


class _PowerBroadcastFilter(QAbstractNativeEventFilter):
    def __init__(self, on_power_change) -> None:
        super().__init__()
        self._cb = on_power_change

    def nativeEventFilter(self, eventType, message):
        try:
            if eventType == b"windows_generic_MSG":
                msg = wintypes.MSG.from_address(int(message))
                if msg.message == WM_POWERBROADCAST and msg.wParam == PBT_APMPOWERSTATUSCHANGE:
                    QTimer.singleShot(150, self._cb)
        except Exception:
            pass
        return False, 0


class HardwareControlBackend(QObject):
    refreshRateChanged = Signal()
    autoHzChanged = Signal()
    powerModeChanged = Signal()
    powerEventNotice = Signal(str, str, str)

    def __init__(self, app=None) -> None:
        super().__init__()
        cfg = load_settings()
        self._app = app
        self._my_pid = os.getpid()
        self._available_rates: list[int] = self._query_available_rates()
        self._refresh_rate: int = self._query_current_rate()
        self._auto_hz: bool = bool(cfg.get("autoHzOnBattery", False))
        self._power_mode: str = self._query_power_mode()
        self._last_plugged: bool | None = self._is_plugged_in()
        self._filter: _PowerBroadcastFilter | None = None

        if self._app is not None:
            self._filter = _PowerBroadcastFilter(self._on_power_status_changed)
            self._app.installNativeEventFilter(self._filter)

        if self._auto_hz:
            self._apply_auto_hz_for_power()

    def stop(self) -> None:
        if self._app is not None and self._filter is not None:
            try:
                self._app.removeNativeEventFilter(self._filter)
            except Exception:
                pass
            self._filter = None

    def _is_plugged_in(self) -> bool | None:
        try:
            b = psutil.sensors_battery()
            return bool(b.power_plugged) if b is not None else None
        except Exception:
            return None

    def _query_current_rate(self) -> int:
        try:
            dm = win32api.EnumDisplaySettings(None, win32con.ENUM_CURRENT_SETTINGS)
            return int(dm.DisplayFrequency)
        except Exception:
            return 60

    def _query_available_rates(self) -> list[int]:
        try:
            cur = win32api.EnumDisplaySettings(None, win32con.ENUM_CURRENT_SETTINGS)
            rates: set[int] = set()
            i = 0
            while True:
                try:
                    dm = win32api.EnumDisplaySettings(None, i)
                    if (
                        dm.PelsWidth == cur.PelsWidth
                        and dm.PelsHeight == cur.PelsHeight
                        and dm.BitsPerPel == cur.BitsPerPel
                    ):
                        hz = int(dm.DisplayFrequency)
                        if hz >= 48:
                            rates.add(hz)
                    i += 1
                except Exception:
                    break
            return sorted(rates) if rates else [int(cur.DisplayFrequency)]
        except Exception:
            return [60]

    def _query_power_mode(self) -> str:
        try:
            g = GUID()
            res = powrprof.PowerGetEffectiveOverlayScheme(ctypes.byref(g))
            if res == 0:
                return GUID_TO_MODE.get(g.to_str(), "balanced")
        except Exception:
            pass
        return "balanced"

    @Property(int, notify=refreshRateChanged)
    def refreshRate(self) -> int:
        return self._refresh_rate

    @Property("QVariantList", notify=refreshRateChanged)
    def availableRates(self) -> list[int]:
        return self._available_rates

    @Property(bool, notify=autoHzChanged)
    def autoHzOnBattery(self) -> bool:
        return self._auto_hz

    @Property(str, notify=powerModeChanged)
    def powerMode(self) -> str:
        return self._power_mode

    @Slot()
    def refresh(self) -> None:
        hz = self._query_current_rate()
        if hz != self._refresh_rate:
            self._refresh_rate = hz
            self.refreshRateChanged.emit()
        pm = self._query_power_mode()
        if pm != self._power_mode:
            self._power_mode = pm
            self.powerModeChanged.emit()

    @Slot(int)
    def setRefreshRate(self, target_hz: int) -> None:
        hz = int(target_hz)
        if hz not in self._available_rates:
            return
        try:
            dm = win32api.EnumDisplaySettings(None, win32con.ENUM_CURRENT_SETTINGS)
            if int(dm.DisplayFrequency) == hz:
                self._refresh_rate = hz
                self.refreshRateChanged.emit()
                return
            dm.DisplayFrequency = hz
            dm.Fields = win32con.DM_DISPLAYFREQUENCY
            rc = win32api.ChangeDisplaySettings(dm, 0)
            if rc == win32con.DISP_CHANGE_SUCCESSFUL:
                self._refresh_rate = hz
                self.refreshRateChanged.emit()
                log.info("Display refresh rate switched -> %d Hz", hz)
            else:
                log.warning("ChangeDisplaySettings(%d Hz) returned %s", hz, rc)
        except Exception as exc:
            log.warning("setRefreshRate(%d) failed: %s", hz, exc)

    @Slot(int)
    def cycleRefreshRate(self, delta: int = 1) -> None:
        if len(self._available_rates) <= 1:
            return
        try:
            idx = self._available_rates.index(self._refresh_rate)
        except ValueError:
            idx = 0
        nxt = self._available_rates[(idx + delta) % len(self._available_rates)]
        self.setRefreshRate(nxt)

    @Slot(bool)
    def setAutoHzOnBattery(self, enabled: bool) -> None:
        val = bool(enabled)
        if self._auto_hz != val:
            self._auto_hz = val
            cfg = load_settings()
            save_settings(
                cfg["themeMode"],
                cfg["darkHourStart"],
                cfg["darkHourEnd"],
                auto_hz_on_battery=self._auto_hz,
            )
            self.autoHzChanged.emit()
            if self._auto_hz:
                self._apply_auto_hz_for_power()

    def _on_power_status_changed(self) -> None:
        plugged = self._is_plugged_in()
        if plugged is None or plugged == self._last_plugged:
            return
        self._last_plugged = plugged
        if self._auto_hz:
            self._apply_auto_hz_for_power()
        if plugged:
            msg = (
                f"Power link restored! Switching back to {self._refresh_rate} Hz!"
                if self._auto_hz
                else "Power link restored! AC power is active."
            )
            self.powerEventNotice.emit("FUUKA · POWER", msg, "normal")
        else:
            msg = (
                f"Running on battery — dropping to {self._refresh_rate} Hz to save power!"
                if self._auto_hz
                else "Switched to battery power! I'll keep an eye on your charge."
            )
            self.powerEventNotice.emit("FUUKA · BATTERY", msg, "normal")

    def _apply_auto_hz_for_power(self) -> None:
        if len(self._available_rates) <= 1:
            return
        plugged = self._is_plugged_in()
        if plugged is None:
            return
        target = max(self._available_rates) if plugged else min(self._available_rates)
        if target != self._refresh_rate:
            log.info("Auto-Hz on %s -> switching to %d Hz", "AC" if plugged else "Battery", target)
            self.setRefreshRate(target)

    @Slot(str)
    def setPowerMode(self, mode: str) -> None:
        m = mode.strip().lower()
        guid_str = POWER_MODES.get(m)
        if not guid_str:
            return
        try:
            g = GUID.from_str(guid_str)
            res = powrprof.PowerSetActiveOverlayScheme(ctypes.byref(g))
            if res == 0:
                self._power_mode = m
                self.powerModeChanged.emit()
                log.info("Windows Power Mode switched -> %s", m)
            else:
                log.warning("PowerSetActiveOverlayScheme(%s) returned %s", m, res)
        except Exception as exc:
            log.warning("setPowerMode(%s) failed: %s", m, exc)

    @Slot(int)
    def cyclePowerMode(self, delta: int = 1) -> None:
        order = ["saver", "balanced", "performance"]
        try:
            idx = order.index(self._power_mode)
        except ValueError:
            idx = 1
        self.setPowerMode(order[(idx + delta) % len(order)])

    @Slot(result=bool)
    def isFullscreenGameActive(self) -> bool:
        """
        True when a true borderless or exclusive fullscreen app/game is in the foreground.
        Ignores desktop (Progman/WorkerW), KotoneShell itself, and normal maximized apps with titlebars.
        """
        try:
            hwnd = user32.GetForegroundWindow()
            if not hwnd:
                return False

            pid = wintypes.DWORD()
            user32.GetWindowThreadProcessId(hwnd, ctypes.byref(pid))
            if pid.value == self._my_pid:
                return False

            cls_buf = ctypes.create_unicode_buffer(128)
            user32.GetClassNameW(hwnd, cls_buf, 128)
            cls = cls_buf.value
            if cls in ("Progman", "WorkerW", "Shell_TrayWnd", "Shell_SecondaryTrayWnd"):
                return False

            style = user32.GetWindowLongW(hwnd, GWL_STYLE)
            # Normal desktop apps (Brave, VS Code, Explorer) have WS_CAPTION even when maximized
            if (style & WS_CAPTION) == WS_CAPTION:
                return False

            rect = wintypes.RECT()
            if not user32.GetWindowRect(hwnd, ctypes.byref(rect)):
                return False

            sw = user32.GetSystemMetrics(0)
            sh = user32.GetSystemMetrics(1)
            w = rect.right - rect.left
            h = rect.bottom - rect.top
            return w >= sw and h >= sh and rect.left <= 2 and rect.top <= 2
        except Exception:
            return False
