"""
Real-time Windows 11 Volume (Core Audio push callback via pycaw) and
Laptop Brightness (WMI WmiMonitorBrightnessEvent) monitor.
Zero high-frequency polling; emits Qt signals cleanly on the main thread.
"""
from __future__ import annotations

import logging
import threading
import time

from PySide6.QtCore import Property, QObject, Signal, Slot

log = logging.getLogger("kotone_shell.osd")


class OsdMonitor(QObject):
    """Bridges live Windows master audio & laptop brightness into QML OSDs."""

    osdTriggered = Signal(str, int, bool)  # kind ("volume"|"brightness"), value (0..100), muted
    volumeChanged = Signal()
    brightnessChanged = Signal()

    def __init__(self) -> None:
        super().__init__()
        self._volume = 50
        self._muted = False
        self._brightness = 100
        self._stop_event = threading.Event()
        self._audio_thread: threading.Thread | None = None
        self._bright_thread: threading.Thread | None = None

    @Property(int, notify=volumeChanged)
    def volume(self) -> int:
        return self._volume

    @Property(bool, notify=volumeChanged)
    def muted(self) -> bool:
        return self._muted

    @Property(int, notify=brightnessChanged)
    def brightness(self) -> int:
        return self._brightness

    def start(self) -> None:
        self._stop_event.clear()
        self._audio_thread = threading.Thread(target=self._run_audio_watcher, daemon=True)
        self._audio_thread.start()
        self._bright_thread = threading.Thread(target=self._run_brightness_watcher, daemon=True)
        self._bright_thread.start()

    def stop(self) -> None:
        self._stop_event.set()

    @Slot(str, int, bool)
    def triggerPreview(self, kind: str, value: int, muted: bool = False) -> None:
        """Manually trigger OSD display (e.g. via CLI/IPC preview)."""
        val = max(0, min(100, int(value)))
        if kind == "brightness":
            self._brightness = val
            self.brightnessChanged.emit()
            self.osdTriggered.emit("brightness", val, False)
        else:
            self._volume = val
            self._muted = bool(muted)
            self.volumeChanged.emit()
            self.osdTriggered.emit("volume", val, bool(muted))

    def _emit_volume(self, vol_pct: int, muted: bool, notify_osd: bool = True) -> None:
        vol_pct = max(0, min(100, int(vol_pct)))
        changed = (vol_pct != self._volume) or (muted != self._muted)
        self._volume = vol_pct
        self._muted = muted
        if changed:
            self.volumeChanged.emit()
            if notify_osd:
                self.osdTriggered.emit("volume", vol_pct, muted)

    def _emit_brightness(self, pct: int, notify_osd: bool = True) -> None:
        pct = max(0, min(100, int(pct)))
        changed = pct != self._brightness
        self._brightness = pct
        if changed:
            self.brightnessChanged.emit()
            if notify_osd:
                self.osdTriggered.emit("brightness", pct, False)

    def _run_audio_watcher(self) -> None:
        """Runs COM push callback on default Windows audio endpoint, auto-reattaching on device swap."""
        try:
            import comtypes
            from pycaw.callbacks import AudioEndpointVolumeCallback
            from pycaw.pycaw import AudioUtilities

            comtypes.CoInitialize()
            monitor = self

            class _Callback(AudioEndpointVolumeCallback):
                def on_notify(self, new_volume, new_mute, event_context, channels, channel_volumes):
                    monitor._emit_volume(round(float(new_volume) * 100), bool(new_mute), notify_osd=True)

            endpoint = None
            callback = None
            current_dev_id = None
            first_init = True

            try:
                while not self._stop_event.is_set():
                    try:
                        dev = AudioUtilities.GetSpeakers()
                        dev_id = getattr(dev, "id", None)
                        if endpoint is None or (dev_id and dev_id != current_dev_id):
                            if endpoint is not None and callback is not None:
                                try:
                                    endpoint.UnregisterControlChangeNotify(callback)
                                except Exception:
                                    pass
                            endpoint = dev.EndpointVolume
                            current_dev_id = dev_id
                            v0 = round(float(endpoint.GetMasterVolumeLevelScalar()) * 100)
                            m0 = bool(endpoint.GetMute())
                            self._emit_volume(v0, m0, notify_osd=not first_init)
                            first_init = False
                            callback = _Callback()
                            endpoint.RegisterControlChangeNotify(callback)
                            log.info("Audio OSD watcher attached (vol=%d%%, muted=%s)", v0, m0)
                    except Exception as e:
                        log.warning("Audio OSD attach retry: %s", e)

                    # Check for default playback device hot-swap every 10s;
                    # actual volume/mute changes arrive instantaneously via COM push callback!
                    self._stop_event.wait(10.0)
            finally:
                if endpoint is not None and callback is not None:
                    try:
                        endpoint.UnregisterControlChangeNotify(callback)
                    except Exception:
                        pass
                comtypes.CoUninitialize()
        except Exception as e:
            log.warning("Audio OSD watcher unavailable: %s", e)

    def _run_brightness_watcher(self) -> None:
        """Watches laptop backlight changes via WMI WmiMonitorBrightnessEvent (0% idle CPU)."""
        try:
            import pythoncom
            import win32com.client

            pythoncom.CoInitialize()
            try:
                wmi = win32com.client.GetObject(r"winmgmts:\\.\root\wmi")
                items = list(wmi.InstancesOf("WmiMonitorBrightness"))
                if not items:
                    log.info("No WmiMonitorBrightness instance found (external desktop monitor)")
                    return

                init_val = int(items[0].CurrentBrightness)
                self._emit_brightness(init_val, notify_osd=False)
                log.info("Brightness OSD watcher attached (brightness=%d%%)", init_val)

                watcher = wmi.ExecNotificationQuery("SELECT * FROM WmiMonitorBrightnessEvent")
                while not self._stop_event.is_set():
                    try:
                        # Long timeout = 0% idle CPU; hardware brightness events still wake instantaneously (<2ms)!
                        ev = watcher.NextEvent(5000)
                        if ev is not None:
                            new_val = int(ev.Brightness)
                            self._emit_brightness(new_val, notify_osd=True)
                    except Exception as e:
                        # WMI NextEvent timeout throws -2147209215 (WBEM_S_TIMEDOUT)
                        if "-2147209215" in str(e) or "timed out" in str(e).lower():
                            continue
                        time.sleep(0.5)
            finally:
                pythoncom.CoUninitialize()
        except Exception as e:
            log.warning("Brightness OSD watcher unavailable: %s", e)
