"""
P3R Battle Party HUD backend:
  - Kotone (Laptop): Theurgy Wing = Battery %, HP (Cyan) = CPU %, SP (Yellow) = RAM %
  - Fuuka (Sony WALKMAN NWZ-B173F when plugged in): Theurgy Wing = Walkman Battery %
  - Aigis (Wireless peripherals like Helios XD3 / BT headsets reporting battery): Theurgy Wing = Device Battery %
Zero idle CPU: live CPU/RAM timer ONLY runs while PartyBatteryHud is visible.
"""
from __future__ import annotations

import json
import logging
import subprocess
import threading
from PySide6.QtCore import Property, QObject, QTimer, Signal, Slot

log = logging.getLogger("kotone_shell.battery_party")
CREATE_NO_WINDOW = 0x08000000


class BatteryPartyBackend(QObject):
    devicesChanged = Signal()
    vitalsChanged = Signal()

    def __init__(self, walkman_device=None) -> None:
        super().__init__()
        self._walkman = walkman_device
        self._devices: list[dict] = []
        self._cpu_pct: int = 0
        self._ram_pct: int = 0
        self._busy = False

        # Live CPU/RAM timer — strictly STOPPED when HUD is hidden (0.0% idle CPU)
        self._vitals_timer = QTimer(self)
        self._vitals_timer.setInterval(1200)
        self._vitals_timer.timeout.connect(self._sample_vitals)

        # Prime psutil cpu_percent once so first read isn't 0
        try:
            import psutil
            psutil.cpu_percent(interval=None)
        except Exception:
            pass

        self._sample_vitals()
        self._refresh_sync_fast()
        if self._walkman is not None:
            try:
                self._walkman.deviceChanged.connect(self._on_walkman_changed)
            except Exception:
                pass

    @Property("QVariantList", notify=devicesChanged)
    def devices(self) -> list[dict]:
        return self._devices

    @Property(int, notify=vitalsChanged)
    def cpuPercent(self) -> int:
        return self._cpu_pct

    @Property(int, notify=vitalsChanged)
    def ramPercent(self) -> int:
        return self._ram_pct

    @Slot(bool)
    def setLivePolling(self, active: bool) -> None:
        if active:
            self._sample_vitals()
            if not self._vitals_timer.isActive():
                self._vitals_timer.start()
        else:
            if self._vitals_timer.isActive():
                self._vitals_timer.stop()

    def _sample_vitals(self) -> None:
        try:
            import psutil
            cpu = int(round(psutil.cpu_percent(interval=None)))
            ram = int(round(psutil.virtual_memory().percent))
            cpu = max(0, min(100, cpu))
            ram = max(0, min(100, ram))
            if cpu != self._cpu_pct or ram != self._ram_pct:
                self._cpu_pct = cpu
                self._ram_pct = ram
                self.vitalsChanged.emit()
        except Exception as exc:
            log.debug("Vitals sample failed: %s", exc)

    def _on_walkman_changed(self) -> None:
        self._refresh_sync_fast()

    def _build_laptop_entry(self) -> dict:
        pct = 100
        plugged = True
        sub = "MAX"
        try:
            import psutil

            b = psutil.sensors_battery()
            if b is not None:
                pct = max(0, min(100, int(round(b.percent))))
                plugged = bool(b.power_plugged)
                if plugged:
                    sub = "MAX" if pct >= 99 else "CHG"
                elif b.secsleft and 0 < b.secsleft < 86400 * 3:
                    hrs = b.secsleft // 3600
                    mins = (b.secsleft % 3600) // 60
                    sub = f"{hrs}h{mins:02d}m" if hrs > 0 else f"{mins}m"
                else:
                    sub = "BAT"
        except Exception as exc:
            log.debug("Laptop battery read failed: %s", exc)

        return {
            "id": "laptop",
            "isLaptop": True,
            "name": "KOTONE",
            "sub": sub,
            "percent": pct,
            "charging": plugged,
            "avatar": "kotone",
        }

    def _build_walkman_entry(self) -> dict | None:
        if self._walkman is None or not getattr(self._walkman, "connected", False):
            return None
        pct = int(getattr(self._walkman, "batteryPercent", -1))
        name = str(getattr(self._walkman, "deviceName", "WALKMAN")) or "WALKMAN"
        return {
            "id": "walkman",
            "isLaptop": False,
            "name": name.upper()[:14],
            "sub": "USB",
            "percent": max(0, min(100, pct)) if pct >= 0 else 100,
            "charging": True,
            "avatar": "fuuka",
        }

    def _refresh_sync_fast(self) -> None:
        items = [self._build_laptop_entry()]
        wm = self._build_walkman_entry()
        if wm:
            items.append(wm)
        for old in self._devices:
            if old.get("id", "").startswith("bt_"):
                items.append(old)
        self._devices = items
        self.devicesChanged.emit()

    @Slot()
    def refresh(self) -> None:
        self._sample_vitals()
        self._refresh_sync_fast()
        if self._busy:
            return
        self._busy = True
        threading.Thread(target=self._scan_peripherals_worker, daemon=True).start()

    def _scan_peripherals_worker(self) -> None:
        try:
            ps_script = (
                "$out = @(); "
                "Get-PnpDevice -Status OK -ErrorAction SilentlyContinue | Where-Object { "
                "  $_.InstanceId -like 'BTHENUM*' -or $_.InstanceId -like 'BTHLE*' -or $_.FriendlyName -match 'Helios|Mouse|Headset|Controller|Buds|AirPods' "
                "} | ForEach-Object { "
                "  $p = Get-PnpDeviceProperty -InstanceId $_.InstanceId -KeyName '{104EA319-6EE2-4701-BD47-8DDBF425BBE5} 2' -ErrorAction SilentlyContinue; "
                "  if ($p -and $null -ne $p.Data) { "
                "    $out += [PSCustomObject]@{ name = $_.FriendlyName; pct = [int]$p.Data } "
                "  } "
                "}; "
                "$out | ConvertTo-Json -Compress"
            )
            res = subprocess.run(
                ["powershell", "-NoProfile", "-WindowStyle", "Hidden", "-Command", ps_script],
                capture_output=True,
                text=True,
                timeout=4.0,
                creationflags=CREATE_NO_WINDOW,
            )
            raw = (res.stdout or "").strip()
            bt_items: list[dict] = []
            seen: set[str] = set()
            if raw:
                data = json.loads(raw)
                if isinstance(data, dict):
                    data = [data]
                for entry in data:
                    nm = str(entry.get("name", "")).strip()
                    pct = int(entry.get("pct", -1))
                    if not nm or pct < 0 or pct > 100:
                        continue
                    low = nm.lower()
                    if low in seen:
                        continue
                    seen.add(low)
                    bt_items.append({
                        "id": f"bt_{len(bt_items)}",
                        "isLaptop": False,
                        "name": nm.upper()[:14],
                        "sub": "BT",
                        "percent": pct,
                        "charging": False,
                        "avatar": "aigis",
                    })

            items = [self._build_laptop_entry()]
            wm = self._build_walkman_entry()
            if wm:
                items.append(wm)
            items.extend(bt_items[:3])
            self._devices = items
            self.devicesChanged.emit()
        except Exception as exc:
            log.debug("Peripheral battery scan skipped: %s", exc)
        finally:
            self._busy = False
