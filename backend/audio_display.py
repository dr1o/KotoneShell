"""
On-demand Windows 11 Audio, Brightness, Output/Input Device Switching, & Power backend.
Zero idle CPU/RAM: queries devices only when Audio & Display screen opens.
"""
from __future__ import annotations

import ctypes
import logging
import os
import subprocess
import threading
import warnings
from ctypes.wintypes import DWORD, LPCWSTR

import comtypes
from comtypes import COMMETHOD, GUID, HRESULT, IUnknown
from PySide6.QtCore import QObject, Signal, Slot

log = logging.getLogger("kotone_shell.audio_display")

CLSID_CPolicyConfigClient = GUID("{870af99c-171d-4f9e-af0d-e63df40c2bc9}")


class IPolicyConfig(IUnknown):
    _iid_ = GUID("{f8679f50-850a-41cf-9c72-430f290290c8}")
    _methods_ = [
        COMMETHOD([], HRESULT, "GetMixFormat"),
        COMMETHOD([], HRESULT, "GetDeviceFormat"),
        COMMETHOD([], HRESULT, "ResetDeviceFormat"),
        COMMETHOD([], HRESULT, "SetDeviceFormat"),
        COMMETHOD([], HRESULT, "GetProcessingPeriod"),
        COMMETHOD([], HRESULT, "SetProcessingPeriod"),
        COMMETHOD([], HRESULT, "GetShareMode"),
        COMMETHOD([], HRESULT, "SetShareMode"),
        COMMETHOD([], HRESULT, "GetPropertyValue"),
        COMMETHOD([], HRESULT, "SetPropertyValue"),
        COMMETHOD(
            [],
            HRESULT,
            "SetDefaultEndpoint",
            (["in"], LPCWSTR, "wszDeviceId"),
            (["in"], DWORD, "eRole"),
        ),
        COMMETHOD([], HRESULT, "SetEndpointVisibility"),
    ]


class AudioDisplayBackend(QObject):
    """Exposes real Windows volume, mute, brightness, audio device switching, & power controls."""

    snapshotReady = Signal("QVariantMap")

    def __init__(self) -> None:
        super().__init__()
        self._bright_lock = threading.Lock()
        self._pending_bright: int | None = None
        self._bright_busy = False
        self._last_snapshot: dict | None = None

    @Slot()
    def requestSnapshot(self) -> None:
        """Emit cached snapshot immediately if available, then refresh live devices off the UI thread."""
        if self._last_snapshot is not None:
            self.snapshotReady.emit(self._last_snapshot)
        threading.Thread(target=self._snapshot_worker, daemon=True).start()

    def _snapshot_worker(self) -> None:
        snap = {
            "volume": 50,
            "muted": False,
            "brightness": 100,
            "hasBrightness": False,
            "outputs": [],
            "inputs": [],
            "appSessions": [],
        }
        try:
            import pythoncom
            from pycaw.pycaw import AudioUtilities

            pythoncom.CoInitialize()
            try:
                # 1. Master Volume & Default Device IDs
                default_out_id = ""
                default_in_id = ""
                try:
                    spk = AudioUtilities.GetSpeakers()
                    default_out_id = getattr(spk, "id", "") or ""
                    ep = spk.EndpointVolume
                    snap["volume"] = round(float(ep.GetMasterVolumeLevelScalar()) * 100)
                    snap["muted"] = bool(ep.GetMute())
                except Exception as e:
                    log.warning("Default speaker query failed: %s", e)

                try:
                    mic = AudioUtilities.GetMicrophone()
                    default_in_id = getattr(mic, "id", "") or ""
                except Exception:
                    pass

                # 2. Enumerate active playback & capture endpoints cleanly (suppress harmless prop warnings)
                with warnings.catch_warnings():
                    warnings.simplefilter("ignore")
                    devs = AudioUtilities.GetAllDevices()

                outs = []
                ins = []
                for d in devs:
                    if getattr(d.state, "name", "") != "Active":
                        continue
                    did = d.id or ""
                    name = (d.FriendlyName or "").strip()
                    if not did or not name:
                        continue
                    if did.startswith("{0.0.0."):
                        outs.append({"id": did, "name": name, "active": did == default_out_id})
                    elif did.startswith("{0.0.1."):
                        ins.append({"id": did, "name": name, "active": did == default_in_id})

                snap["outputs"] = outs
                snap["inputs"] = ins

                # 2b. Per-App Audio Sessions (Volume Mixer)
                app_sessions = []
                seen_names: set[str] = set()
                try:
                    my_pid = os.getpid()
                    for sess in AudioUtilities.GetAllSessions():
                        proc = getattr(sess, "Process", None)
                        if not proc:
                            continue
                        pid = int(proc.pid)
                        if pid == my_pid:
                            continue
                        raw_name = (proc.name() or "").strip()
                        if not raw_name:
                            continue
                        low = raw_name.lower()
                        if low in ("pythonw.exe", "python.exe", "audiodg.exe", "wallpaper64.exe", "wallpaper32.exe"):
                            continue
                        clean = raw_name[:-4] if low.endswith(".exe") else raw_name
                        key = clean.lower()
                        if key in seen_names:
                            continue
                        seen_names.add(key)
                        sav = sess.SimpleAudioVolume
                        vol_pct = round(float(sav.GetMasterVolume()) * 100)
                        is_m = bool(sav.GetMute())
                        app_sessions.append({
                            "pid": pid,
                            "name": clean[:22],
                            "volume": vol_pct,
                            "muted": is_m,
                        })
                except Exception as e:
                    log.debug("App audio sessions query skipped: %s", e)
                snap["appSessions"] = app_sessions[:10]

                # 3. Laptop WMI Brightness
                try:
                    import win32com.client
                    wmi = win32com.client.GetObject(r"winmgmts:\\.\root\wmi")
                    items = list(wmi.InstancesOf("WmiMonitorBrightness"))
                    if items:
                        snap["brightness"] = int(items[0].CurrentBrightness)
                        snap["hasBrightness"] = True
                except Exception:
                    pass
            finally:
                pythoncom.CoUninitialize()
        except Exception as e:
            log.warning("AudioDisplay snapshot error: %s", e)

        self._last_snapshot = snap
        self.snapshotReady.emit(snap)

    @Slot(int)
    def setVolume(self, pct: int) -> None:
        val = max(0, min(100, int(pct))) / 100.0
        threading.Thread(target=self._set_volume_worker, args=(val,), daemon=True).start()

    def _set_volume_worker(self, scalar: float) -> None:
        try:
            comtypes.CoInitialize()
            try:
                from pycaw.pycaw import AudioUtilities
                ep = AudioUtilities.GetSpeakers().EndpointVolume
                ep.SetMasterVolumeLevelScalar(scalar, None)
                if scalar > 0.0 and ep.GetMute():
                    ep.SetMute(0, None)
            finally:
                comtypes.CoUninitialize()
        except Exception as e:
            log.warning("setVolume failed: %s", e)

    @Slot()
    def toggleMute(self) -> None:
        threading.Thread(target=self._toggle_mute_worker, daemon=True).start()

    def _toggle_mute_worker(self) -> None:
        try:
            comtypes.CoInitialize()
            try:
                from pycaw.pycaw import AudioUtilities
                ep = AudioUtilities.GetSpeakers().EndpointVolume
                ep.SetMute(0 if ep.GetMute() else 1, None)
            finally:
                comtypes.CoUninitialize()
        except Exception as e:
            log.warning("toggleMute failed: %s", e)

    @Slot(int, int)
    def setAppVolume(self, pid: int, pct: int) -> None:
        val = max(0, min(100, int(pct))) / 100.0
        threading.Thread(target=self._set_app_volume_worker, args=(int(pid), val), daemon=True).start()

    def _set_app_volume_worker(self, pid: int, scalar: float) -> None:
        try:
            comtypes.CoInitialize()
            try:
                from pycaw.pycaw import AudioUtilities
                for sess in AudioUtilities.GetAllSessions():
                    proc = getattr(sess, "Process", None)
                    if proc and int(proc.pid) == pid:
                        sav = sess.SimpleAudioVolume
                        sav.SetMasterVolume(scalar, None)
                        if scalar > 0.0 and sav.GetMute():
                            sav.SetMute(0, None)
                        break
            finally:
                comtypes.CoUninitialize()
        except Exception as e:
            log.warning("setAppVolume(%s) failed: %s", pid, e)

    @Slot(int)
    def toggleAppMute(self, pid: int) -> None:
        threading.Thread(target=self._toggle_app_mute_worker, args=(int(pid),), daemon=True).start()

    def _toggle_app_mute_worker(self, pid: int) -> None:
        try:
            comtypes.CoInitialize()
            try:
                from pycaw.pycaw import AudioUtilities
                for sess in AudioUtilities.GetAllSessions():
                    proc = getattr(sess, "Process", None)
                    if proc and int(proc.pid) == pid:
                        sav = sess.SimpleAudioVolume
                        sav.SetMute(0 if sav.GetMute() else 1, None)
                        break
            finally:
                comtypes.CoUninitialize()
        except Exception as e:
            log.warning("toggleAppMute(%s) failed: %s", pid, e)
        self.requestSnapshot()

    @Slot(int)
    def setBrightness(self, pct: int) -> None:
        val = max(0, min(100, int(pct)))
        with self._bright_lock:
            self._pending_bright = val
            if self._bright_busy:
                return
            self._bright_busy = True
        threading.Thread(target=self._brightness_worker, daemon=True).start()

    def _brightness_worker(self) -> None:
        try:
            import pythoncom
            import win32com.client

            pythoncom.CoInitialize()
            try:
                wmi = win32com.client.GetObject(r"winmgmts:\\.\root\wmi")
                methods = list(wmi.InstancesOf("WmiMonitorBrightnessMethods"))
                if not methods:
                    return
                m = methods[0]
                in_proto = m.Methods_("WmiSetBrightness").InParameters
                while True:
                    with self._bright_lock:
                        val = self._pending_bright
                        self._pending_bright = None
                        if val is None:
                            return
                    in_p = in_proto.SpawnInstance_()
                    in_p.Properties_("Timeout").Value = 0
                    in_p.Properties_("Brightness").Value = int(val)
                    m.ExecMethod_("WmiSetBrightness", in_p)
            finally:
                pythoncom.CoUninitialize()
        except Exception as e:
            log.warning("setBrightness failed: %s", e)
        finally:
            with self._bright_lock:
                self._bright_busy = False

    @Slot(str)
    def setDefaultAudioDevice(self, device_id: str) -> None:
        if not device_id:
            return
        threading.Thread(target=self._switch_device_worker, args=(device_id,), daemon=True).start()

    def _switch_device_worker(self, device_id: str) -> None:
        try:
            comtypes.CoInitialize()
            try:
                pc = comtypes.CoCreateInstance(CLSID_CPolicyConfigClient, interface=IPolicyConfig)
                # Switch eConsole (0), eMultimedia (1), and eCommunications (2) together
                for role in (0, 1, 2):
                    pc.SetDefaultEndpoint(device_id, role)
                log.info("Switched default audio device -> %s", device_id)
            finally:
                comtypes.CoUninitialize()
        except Exception as e:
            log.warning("setDefaultAudioDevice failed: %s", e)
        self.requestSnapshot()

    @Slot(str)
    def powerAction(self, action: str) -> None:
        act = action.strip().lower()
        log.info("Executing Windows power action: %s", act)
        try:
            if act == "lock":
                ctypes.windll.user32.LockWorkStation()
            elif act == "sleep":
                ctypes.windll.powrprof.SetSuspendState(False, False, False)
            elif act == "restart":
                subprocess.Popen(["shutdown", "/r", "/t", "0"], creationflags=subprocess.CREATE_NO_WINDOW)
            elif act == "shutdown":
                subprocess.Popen(["shutdown", "/s", "/t", "0"], creationflags=subprocess.CREATE_NO_WINDOW)
            elif act == "signout":
                subprocess.Popen(["shutdown", "/l"], creationflags=subprocess.CREATE_NO_WINDOW)
        except Exception as e:
            log.error("Power action %s failed: %s", act, e)
