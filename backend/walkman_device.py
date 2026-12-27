"""
On-demand Sony Walkman / MTP Portable Media Player backend (Phase 5C).
Reads live battery % (WPD_DEVICE_POWER_LEVEL), storage space, and supports
1-click music transfer straight to Storage Media\\MUSIC over Windows MTP.

Zero background polling when DialogueHub (Alt+Q) is closed!
"""
from __future__ import annotations

import logging
import threading
from pathlib import Path
from PySide6.QtCore import Property, QObject, QStandardPaths, Signal, Slot
from PySide6.QtWidgets import QFileDialog

log = logging.getLogger("kotone_shell")


class WalkmanDeviceBackend(QObject):
    deviceChanged = Signal()
    transferStatusChanged = Signal()

    def __init__(self) -> None:
        super().__init__()
        self._connected = False
        self._device_name = ""
        self._device_shell_path = ""
        self._wpd_device_id = ""
        self._battery = -1
        self._total_text = ""
        self._free_text = ""
        self._percent_full = 0
        self._transfer_status = ""
        self._busy = False

    @Property(bool, notify=deviceChanged)
    def connected(self) -> bool:
        return self._connected

    @Property(str, notify=deviceChanged)
    def deviceName(self) -> str:
        return self._device_name

    @Property(int, notify=deviceChanged)
    def battery(self) -> int:
        return self._battery

    @Property(str, notify=deviceChanged)
    def totalText(self) -> str:
        return self._total_text

    @Property(str, notify=deviceChanged)
    def freeText(self) -> str:
        return self._free_text

    @Property(int, notify=deviceChanged)
    def percentFull(self) -> int:
        return self._percent_full

    @Property(str, notify=transferStatusChanged)
    def transferStatus(self) -> str:
        return self._transfer_status

    def _set_status(self, msg: str) -> None:
        if self._transfer_status != msg:
            self._transfer_status = msg
            self.transferStatusChanged.emit()

    @Slot()
    def refresh(self) -> None:
        if self._busy:
            return
        self._busy = True
        threading.Thread(target=self._probe_worker, daemon=True).start()

    def _probe_worker(self) -> None:
        try:
            connected = False
            dev_name = ""
            dev_path = ""
            wpd_id = ""
            battery = -1
            total_text = ""
            free_text = ""
            pct_full = 0

            import comtypes
            import comtypes.client as cc

            comtypes.CoInitialize()
            try:
                shell = cc.CreateObject("Shell.Application")
                pc = shell.NameSpace(17)
                if pc is not None:
                    pc_items = pc.Items()
                    for i in range(pc_items.Count):
                        item = pc_items.Item(i)
                        item_type = str(item.Type or "")
                        item_name = str(item.Name or "")
                        item_path = str(item.Path or "")
                        if (
                            "WALKMAN" in item_name.upper()
                            or "Portable Media Player" in item_type
                        ):
                            connected = True
                            dev_name = item_name
                            dev_path = item_path
                            # Extract WPD device path after ::{GUID}\
                            if "\\\\?\\" in item_path:
                                wpd_id = item_path[item_path.index("\\\\?\\"):]

                            # Read Storage Media details
                            folder = item.GetFolder
                            if folder is not None:
                                st_items = folder.Items()
                                for j in range(st_items.Count):
                                    child = st_items.Item(j)
                                    t = str(folder.GetDetailsOf(child, 2) or "").strip()
                                    f = str(folder.GetDetailsOf(child, 3) or "").strip()
                                    p = str(folder.GetDetailsOf(child, 4) or "").strip()
                                    if t or f:
                                        total_text = t.replace(",", ".")
                                        free_text = f.replace(",", ".")
                                        digits = "".join(ch for ch in p if ch.isdigit())
                                        pct_full = int(digits) if digits else 0
                                        break
                            break

                # Query live battery % via WPD COM (WPD_DEVICE_POWER_LEVEL)
                if connected and wpd_id:
                    try:
                        wpd = cc.GetModule("PortableDeviceApi.dll")
                        pt = cc.GetModule("PortableDeviceTypes.dll")
                        dev = cc.CreateObject(wpd.PortableDevice, interface=wpd.IPortableDevice)
                        ci = cc.CreateObject(pt.PortableDeviceValues, interface=wpd.IPortableDeviceValues)
                        dev.Open(wpd_id, ci)
                        try:
                            props = dev.Content().Properties()
                            keys = cc.CreateObject(
                                pt.PortableDeviceKeyCollection,
                                interface=wpd.IPortableDeviceKeyCollection,
                            )
                            pk = wpd._tagpropertykey()
                            pk.fmtid = comtypes.GUID("{26D4979A-E643-4626-9E2B-736DC0C92FDC}")
                            pk.pid = 4  # WPD_DEVICE_POWER_LEVEL
                            keys.Add(pk)
                            vals = props.GetValues("DEVICE", keys)
                            battery = int(vals.GetUnsignedIntegerValue(pk))
                        finally:
                            dev.Close()
                    except Exception as exc:
                        log.debug("WPD battery read skipped: %s", exc)
            finally:
                comtypes.CoUninitialize()

            changed = (
                connected != self._connected
                or dev_name != self._device_name
                or battery != self._battery
                or total_text != self._total_text
                or free_text != self._free_text
                or pct_full != self._percent_full
            )
            self._connected = connected
            self._device_name = dev_name
            self._device_shell_path = dev_path
            self._wpd_device_id = wpd_id
            self._battery = battery
            self._total_text = total_text
            self._free_text = free_text
            self._percent_full = pct_full
            if not connected:
                self._set_status("")
            if changed:
                self.deviceChanged.emit()
        except Exception as exc:
            log.debug("Walkman probe error: %s", exc)
        finally:
            self._busy = False

    @Slot()
    def openMusicFolder(self) -> None:
        if not self._connected or not self._device_name:
            return
        dev_name = self._device_name

        def _open() -> None:
            try:
                import comtypes
                import comtypes.client as cc

                comtypes.CoInitialize()
                try:
                    shell = cc.CreateObject("Shell.Application")
                    pc = shell.NameSpace(17)
                    target_item = None
                    if pc is not None:
                        pc_items = pc.Items()
                        for i in range(pc_items.Count):
                            item = pc_items.Item(i)
                            if str(item.Name or "") == dev_name:
                                target_item = item
                                folder = item.GetFolder
                                if folder is not None:
                                    st_items = folder.Items()
                                    if st_items.Count > 0:
                                        storage = st_items.Item(0)
                                        target_item = storage
                                        sub = storage.GetFolder
                                        if sub is not None:
                                            sub_items = sub.Items()
                                            for k in range(sub_items.Count):
                                                sub_item = sub_items.Item(k)
                                                if str(sub_item.Name or "").upper() == "MUSIC":
                                                    target_item = sub_item
                                                    break
                                break
                    if target_item is not None:
                        # Native Shell MTP open (explorer.exe CLI cannot open raw WPD SID paths!)
                        target_item.InvokeVerb("open")
                finally:
                    comtypes.CoUninitialize()
            except Exception as exc:
                log.warning("Failed to open Walkman MUSIC folder: %s", exc)

        threading.Thread(target=_open, daemon=True).start()

    @Slot()
    def transferMusic(self) -> None:
        if not self._connected or not self._device_name:
            return

        start_dir = (
            QStandardPaths.writableLocation(QStandardPaths.StandardLocation.MusicLocation)
            or str(Path.home() / "Music")
        )
        files, _ = QFileDialog.getOpenFileNames(
            None,
            f"Transfer Music to {self._device_name}",
            start_dir,
            "Audio Files (*.mp3 *.wma *.wav *.aac *.flac *.m4a);;All Files (*.*)",
        )
        if not files:
            return

        dev_name = self._device_name
        count = len(files)
        self._set_status(f"Transferring {count} track{'s' if count != 1 else ''}...")

        def _copy() -> None:
            try:
                import comtypes
                import comtypes.client as cc

                comtypes.CoInitialize()
                try:
                    shell = cc.CreateObject("Shell.Application")
                    pc = shell.NameSpace(17)
                    music_folder = None
                    if pc is not None:
                        pc_items = pc.Items()
                        for i in range(pc_items.Count):
                            item = pc_items.Item(i)
                            if str(item.Name or "") == dev_name:
                                folder = item.GetFolder
                                if folder is not None:
                                    st_items = folder.Items()
                                    if st_items.Count > 0:
                                        storage = st_items.Item(0)
                                        sub = storage.GetFolder
                                        if sub is not None:
                                            sub_items = sub.Items()
                                            for k in range(sub_items.Count):
                                                sub_item = sub_items.Item(k)
                                                if str(sub_item.Name or "").upper() == "MUSIC":
                                                    music_folder = sub_item.GetFolder
                                                    break
                                            if music_folder is None:
                                                music_folder = sub
                                break

                    if music_folder is None:
                        self._set_status("MUSIC folder not found")
                        return

                    for fp in files:
                        music_folder.CopyHere(fp, 0)

                    self._set_status(f"Sent {count} track{'s' if count != 1 else ''}!")
                finally:
                    comtypes.CoUninitialize()
                # Refresh free space & battery right after transfer
                self._busy = False
                self.refresh()
            except Exception as exc:
                log.warning("Walkman transfer failed: %s", exc)
                self._set_status("Transfer failed")

        threading.Thread(target=_copy, daemon=True).start()
