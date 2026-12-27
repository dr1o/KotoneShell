"""
Fuuka's System Analysis Task Manager backend.
Zero idle CPU: polling timer ONLY runs while TaskManager.qml is open.
Samples CPU, RAM, RTX GPU (nvidia-smi), & running processes off the UI thread.
"""
from __future__ import annotations

import logging
import os
import subprocess
import threading
import time

import psutil
from PySide6.QtCore import Property, QObject, QTimer, Signal, Slot

log = logging.getLogger("kotone_shell.task_manager")
CREATE_NO_WINDOW = 0x08000000


class TaskManagerBackend(QObject):
    snapshotReady = Signal()
    statusChanged = Signal()

    def __init__(self) -> None:
        super().__init__()
        self._cpu_pct = 0
        self._ram_pct = 0
        self._ram_text = "0.0 / 0.0 GB"
        self._gpu_name = "GPU"
        self._gpu_temp = 0
        self._gpu_util = 0
        self._gpu_vram_text = ""
        self._has_gpu = False
        self._proc_count = 0
        self._uptime_text = ""
        self._sort_mode = "ram"  # "cpu" | "ram" | "name"
        self._filter_text = ""
        self._processes: list[dict] = []
        self._status_msg = ""
        self._busy = False
        self._active = False
        self._my_pid = os.getpid()

        self._timer = QTimer(self)
        self._timer.setInterval(1800)
        self._timer.timeout.connect(self.refresh)

    @Property(int, notify=snapshotReady)
    def cpuPercent(self) -> int:
        return self._cpu_pct

    @Property(int, notify=snapshotReady)
    def ramPercent(self) -> int:
        return self._ram_pct

    @Property(str, notify=snapshotReady)
    def ramText(self) -> str:
        return self._ram_text

    @Property(bool, notify=snapshotReady)
    def hasGpu(self) -> bool:
        return self._has_gpu

    @Property(str, notify=snapshotReady)
    def gpuName(self) -> str:
        return self._gpu_name

    @Property(int, notify=snapshotReady)
    def gpuTemp(self) -> int:
        return self._gpu_temp

    @Property(int, notify=snapshotReady)
    def gpuUtil(self) -> int:
        return self._gpu_util

    @Property(str, notify=snapshotReady)
    def gpuVramText(self) -> str:
        return self._gpu_vram_text

    @Property(int, notify=snapshotReady)
    def processCount(self) -> int:
        return self._proc_count

    @Property(str, notify=snapshotReady)
    def uptimeText(self) -> str:
        return self._uptime_text

    @Property(str, notify=snapshotReady)
    def sortMode(self) -> str:
        return self._sort_mode

    @Property("QVariantList", notify=snapshotReady)
    def processes(self) -> list[dict]:
        return self._processes

    @Property(str, notify=statusChanged)
    def statusMsg(self) -> str:
        return self._status_msg

    def _set_status(self, msg: str) -> None:
        if self._status_msg != msg:
            self._status_msg = msg
            self.statusChanged.emit()

    @Slot(bool)
    def setActive(self, active: bool) -> None:
        self._active = bool(active)
        if self._active:
            self._set_status("")
            self.refresh()
            if not self._timer.isActive():
                self._timer.start()
        else:
            if self._timer.isActive():
                self._timer.stop()

    @Slot(str)
    def setSortMode(self, mode: str) -> None:
        m = mode.strip().lower()
        if m in ("cpu", "ram", "name") and m != self._sort_mode:
            self._sort_mode = m
            self.refresh()

    @Slot(str)
    def setFilterText(self, query: str) -> None:
        q = query.strip().lower()
        if q != self._filter_text:
            self._filter_text = q
            self.refresh()

    @Slot()
    def refresh(self) -> None:
        if self._busy:
            return
        self._busy = True
        threading.Thread(target=self._sample_worker, daemon=True).start()

    def _sample_worker(self) -> None:
        try:
            cpu_total = max(0, min(100, int(round(psutil.cpu_percent(interval=None)))))
            vm = psutil.virtual_memory()
            ram_pct = max(0, min(100, int(round(vm.percent))))
            ram_used_gb = vm.used / (1024 ** 3)
            ram_tot_gb = vm.total / (1024 ** 3)
            ram_txt = f"{ram_used_gb:.1f} / {ram_tot_gb:.1f} GB"

            # Uptime
            up_secs = max(0, int(time.time() - psutil.boot_time()))
            hrs = up_secs // 3600
            mins = (up_secs % 3600) // 60
            up_txt = f"{hrs}h {mins:02d}m"

            # RTX GPU telemetry (fast single CSV line)
            try:
                res = subprocess.run(
                    [
                        "nvidia-smi",
                        "--query-gpu=name,temperature.gpu,utilization.gpu,memory.used,memory.total",
                        "--format=csv,noheader,nounits",
                    ],
                    capture_output=True,
                    text=True,
                    timeout=1.5,
                    creationflags=CREATE_NO_WINDOW,
                )
                line = (res.stdout or "").strip().splitlines()[0] if (res.stdout or "").strip() else ""
                if line:
                    parts = [p.strip() for p in line.split(",")]
                    if len(parts) >= 5:
                        self._has_gpu = True
                        self._gpu_name = parts[0].replace("NVIDIA GeForce ", "").replace(" Laptop GPU", "")
                        self._gpu_temp = int(round(float(parts[1])))
                        self._gpu_util = int(round(float(parts[2])))
                        self._gpu_vram_text = f"{int(round(float(parts[3])))} / {int(round(float(parts[4])))} MB"
            except Exception:
                pass

            # Enumerate processes
            ncpu = max(1, psutil.cpu_count(logical=True) or 1)
            q = self._filter_text
            rows: list[dict] = []
            total_procs = 0

            for p in psutil.process_iter(["pid", "name", "cpu_percent", "memory_info", "exe"]):
                total_procs += 1
                info = p.info
                pid = int(info.get("pid") or 0)
                if pid <= 4:
                    continue
                name = (info.get("name") or "").strip()
                if not name:
                    continue
                if q and q not in name.lower():
                    continue
                mem_info = info.get("memory_info")
                ram_mb = round((mem_info.rss / (1024 * 1024)), 1) if mem_info else 0.0
                cpu_val = round(min(100.0, float(info.get("cpu_percent") or 0.0) / ncpu), 1)
                exe_path = info.get("exe") or ""
                rows.append({
                    "pid": pid,
                    "name": name,
                    "cpu": cpu_val,
                    "ramMb": ram_mb,
                    "exePath": exe_path,
                    "isSelf": pid == self._my_pid,
                })

            if self._sort_mode == "cpu":
                rows.sort(key=lambda x: (-x["cpu"], -x["ramMb"]))
            elif self._sort_mode == "name":
                rows.sort(key=lambda x: x["name"].lower())
            else:
                rows.sort(key=lambda x: (-x["ramMb"], -x["cpu"]))

            self._cpu_pct = cpu_total
            self._ram_pct = ram_pct
            self._ram_text = ram_txt
            self._proc_count = total_procs
            self._uptime_text = up_txt
            self._processes = rows[:60]
            self.snapshotReady.emit()
        except Exception as exc:
            log.debug("TaskManager sample failed: %s", exc)
        finally:
            self._busy = False

    @Slot(int)
    def endTask(self, pid: int) -> None:
        if pid <= 4 or pid == self._my_pid:
            self._set_status("Protected system process")
            return

        def _worker():
            try:
                p = psutil.Process(int(pid))
                nm = p.name()
                p.terminate()
                try:
                    p.wait(timeout=1.5)
                except psutil.TimeoutExpired:
                    p.kill()
                self._set_status(f"Terminated {nm} (PID {pid})")
                log.info("TaskManager ended %s (PID=%d)", nm, pid)
            except Exception as exc:
                self._set_status(f"Could not end PID {pid}: access denied")
                log.warning("endTask(%d) failed: %s", pid, exc)
            self.refresh()

        threading.Thread(target=_worker, daemon=True).start()

    @Slot(str)
    def openFileLocation(self, exe_path: str) -> None:
        if not exe_path or not os.path.exists(exe_path):
            self._set_status("Executable path unavailable")
            return
        threading.Thread(
            target=lambda: subprocess.Popen(["explorer.exe", f"/select,{exe_path}"]),
            daemon=True,
        ).start()

    @Slot()
    def restartExplorer(self) -> None:
        def _worker():
            try:
                self._set_status("Restarting Windows Explorer...")
                subprocess.run(["taskkill", "/f", "/im", "explorer.exe"], creationflags=CREATE_NO_WINDOW, timeout=3)
                subprocess.Popen(["explorer.exe"])
                self._set_status("Windows Explorer restarted!")
            except Exception as exc:
                self._set_status("Explorer restart failed")
                log.warning("restartExplorer failed: %s", exc)

        threading.Thread(target=_worker, daemon=True).start()
