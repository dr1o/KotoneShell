"""
True 1-to-1 Windows Universal Search backend (zero bloatware / on-demand):
  1. Live safe Math Calculator (e.g. `24*16`, `(1920/16)*9`)
  2. Installed Windows Apps (delegated to AppScanner in-memory index)
  3. ~40 Native Windows 11 Settings & System Tools (`ms-settings:`, Task Mgr, etc.)
  4. Native Windows `SYSTEMINDEX` File & Folder Search (debounced worker thread, 0% idle RAM)
  5. Direct URL opener & clean Internet Web Search fallback (zero background web requests)
"""
from __future__ import annotations

import ast
import hashlib
import math
import operator
import os
import re
import subprocess
import threading
import urllib.parse
import webbrowser
from pathlib import Path

from PySide6.QtCore import QObject, Signal, Slot
from PySide6.QtGui import QGuiApplication

from backend.app_scanner import AppScanner, WindowsIconProvider, _fuzzy_score

# Curated Windows 11 Settings & System Utilities (instant match like Windows Start Search)
WINDOWS_SETTINGS: list[tuple[str, str, str, str]] = [
    ("Display Settings", "Resolution, scale, night light, refresh rate", "ms-settings:display", "display screen monitor resolution hz night light"),
    ("Sound Settings", "Output, input, volume mixer, spatial audio", "ms-settings:sound", "sound audio speaker mic headphone volume"),
    ("Bluetooth & Devices", "Pair headphones, controllers, mouse, keyboard", "ms-settings:bluetooth", "bluetooth devices mouse keyboard controller"),
    ("Wi-Fi & Network", "Wireless networks, ethernet, proxy, VPN", "ms-settings:network-wifi", "wifi internet network wireless connection"),
    ("Personalization", "Wallpaper, colors, themes, taskbar, fonts", "ms-settings:personalization", "personalization theme color dark mode taskbar"),
    ("Taskbar Settings", "Auto-hide taskbar, system tray icons", "ms-settings:taskbar", "taskbar tray icons auto hide"),
    ("Apps & Installed Apps", "Uninstall or manage installed applications", "ms-settings:appsfeatures", "apps uninstall programs software"),
    ("Startup Apps", "Manage apps that launch at Windows sign-in", "ms-settings:startupapps", "startup boot autostart"),
    ("Windows Update", "Check for Windows 11 system updates", "ms-settings:windowsupdate", "windows update patch security"),
    ("Power & Battery", "Sleep timers, battery saver, power mode", "ms-settings:powersleep", "power battery sleep performance"),
    ("Storage & Disk", "Disk usage, temporary files, cleanup", "ms-settings:storagesense", "storage disk space cleanup drive"),
    ("Date & Time", "Clock, time zone, sync time", "ms-settings:dateandtime", "date time clock timezone"),
    ("Privacy & Security", "Windows Security, camera, mic permissions", "ms-settings:privacy", "privacy security defender firewall"),
    ("System About & Specs", "PC name, CPU, RAM, Windows 11 build", "ms-settings:about", "about specs system info version"),
    ("Default Apps", "Browser, file associations, default programs", "ms-settings:defaultapps", "default apps browser association"),
    ("Gaming & Game Mode", "Game Mode, Xbox Game Bar, captures", "ms-settings:gaming-gamemode", "gaming game mode bar"),
    ("Graphics Settings", "GPU preference per app, hardware scheduling", "ms-settings:display-advancedgraphics", "graphics gpu nvidia directx"),
    ("Notifications", "Do not disturb, app notification toggles", "ms-settings:notifications", "notifications dnd focus"),
    ("Windows Settings", "Open Windows 11 Settings app", "ms-settings:", "settings preferences configuration"),
    ("Task Manager", "Inspect processes, CPU, RAM, GPU, startup", "cmd:taskmgr.exe", "task manager processes cpu ram gpu kill"),
    ("Device Manager", "Hardware drivers, audio, GPU, USB devices", "cmd:devmgmt.msc", "device manager drivers hardware"),
    ("Control Panel", "Classic Windows Control Panel", "cmd:control.exe", "control panel classic settings"),
    ("Environment Variables", "Edit User & System PATH variables", "cmd:rundll32.exe sysdm.cpl,EditEnvironmentVariables", "environment variables path env"),
    ("Services", "Windows background services manager", "cmd:services.msc", "services daemon background"),
    ("Disk Management", "Partitions, drive letters, volumes", "cmd:diskmgmt.msc", "disk management partition format"),
    ("Registry Editor", "Windows Registry Editor (regedit)", "cmd:regedit.exe", "registry regedit"),
    ("Snipping Tool", "Capture screenshot or screen recording", "ms-screenclip:", "screenshot snip capture"),
    ("File Explorer", "Open Windows File Explorer", "cmd:explorer.exe", "explorer files folders"),
    ("Recycle Bin", "Open Windows Recycle Bin", "cmd:explorer.exe shell:RecycleBinFolder", "recycle bin trash deleted"),
]

_SAFE_OPS = {
    ast.Add: operator.add,
    ast.Sub: operator.sub,
    ast.Mult: operator.mul,
    ast.Div: operator.truediv,
    ast.FloorDiv: operator.floordiv,
    ast.Mod: operator.mod,
    ast.Pow: operator.pow,
    ast.USub: operator.neg,
    ast.UAdd: operator.pos,
}
_SAFE_FUNCS = {
    "sqrt": math.sqrt,
    "abs": abs,
    "round": round,
    "sin": math.sin,
    "cos": math.cos,
    "tan": math.tan,
    "log": math.log10,
    "ln": math.log,
    "pi": math.pi,
    "e": math.e,
}

_URL_RE = re.compile(r"^(https?://\S+|([a-zA-Z0-9-]+\.)+(com|org|net|io|dev|gg|tv|jp|co|edu|gov)(/\S*)?)$", re.I)


def _eval_math(expr: str) -> str | None:
    s = expr.strip()
    if not s or not any(ch.isdigit() for ch in s):
        return None
    if not any(op in s for op in ("+", "-", "*", "/", "^", "%", "(")) and not s.lower().startswith(("sqrt(", "sin(", "cos(", "tan(", "log(")):
        return None
    s_clean = s.replace("^", "**").replace("×", "*").replace("÷", "/")
    try:
        node = ast.parse(s_clean, mode="eval").body

        def _ev(n):
            if isinstance(n, ast.Constant) and isinstance(n.value, (int, float)):
                return n.value
            if isinstance(n, ast.Name) and n.id.lower() in _SAFE_FUNCS:
                val = _SAFE_FUNCS[n.id.lower()]
                if isinstance(val, (int, float)):
                    return val
                raise ValueError("func")
            if isinstance(n, ast.UnaryOp) and type(n.op) in _SAFE_OPS:
                return _SAFE_OPS[type(n.op)](_ev(n.operand))
            if isinstance(n, ast.BinOp) and type(n.op) in _SAFE_OPS:
                if isinstance(n.op, ast.Pow):
                    r = _ev(n.right)
                    if abs(r) > 1000:
                        raise ValueError("exp too big")
                return _SAFE_OPS[type(n.op)](_ev(n.left), _ev(n.right))
            if isinstance(n, ast.Call) and isinstance(n.func, ast.Name) and n.func.id.lower() in _SAFE_FUNCS:
                fn = _SAFE_FUNCS[n.func.id.lower()]
                if callable(fn):
                    return fn(*[_ev(a) for a in n.args])
            raise ValueError("unsupported")

        res = _ev(node)
        if isinstance(res, float):
            if math.isnan(res) or math.isinf(res):
                return None
            if abs(res - round(res)) < 1e-9:
                return str(int(round(res)))
            return f"{res:.6f}".rstrip("0").rstrip(".")
        return str(res)
    except Exception:
        return None


class UniversalSearch(QObject):
    """Unified Apps + Settings + Windows SYSTEMINDEX Files + Calculator + Web Search."""

    fileResultsReady = Signal(str, "QVariantList")  # query, list of file items

    def __init__(self, app_scanner: AppScanner, icon_provider: WindowsIconProvider) -> None:
        super().__init__()
        self._scanner = app_scanner
        self._icon_provider = icon_provider
        self._file_seq = 0
        self._file_lock = threading.Lock()
        self._file_paths: dict[str, str] = {}

    @Slot(str, result="QVariantList")
    def instantSearch(self, query: str) -> list[dict[str, str]]:
        """Synchronous <2ms search across Calculator, Installed Apps, Settings, URL, & Web fallback."""
        q = query.strip()
        results: list[dict[str, str]] = []

        # 1. Live Math Calculator
        calc_res = _eval_math(q)
        if calc_res is not None:
            results.append({
                "id": f"calc:{calc_res}",
                "name": f"= {calc_res}",
                "subtitle": f"Calculator  •  Press Enter to copy ({q})",
                "category": "CALC",
                "hasIcon": "",
                "glyph": "\ue8ef",
            })

        # 0. Instant Terminal / Run Command (`> ipconfig`, `> regedit`, `> ping 1.1.1.1`)
        if q.startswith(">"):
            cmd = q[1:].strip()
            if cmd:
                results.append({
                    "id": f"term:{cmd}",
                    "name": f"Run in Terminal: {cmd}",
                    "subtitle": "Execute inside Windows Terminal (PowerShell, stays open)",
                    "category": "CMD",
                    "hasIcon": "",
                    "glyph": "\ue756",
                })
                results.append({
                    "id": f"run:{cmd}",
                    "name": f"Run Directly: {cmd}",
                    "subtitle": "Execute directly like Windows Run (Win+R)",
                    "category": "RUN",
                    "hasIcon": "",
                    "glyph": "\ue768",
                })
                return results
            results.append({
                "id": "term:",
                "name": "Open Windows Terminal",
                "subtitle": "Type any command after > (e.g. > ipconfig, > regedit, > ping 1.1.1.1)",
                "category": "CMD",
                "hasIcon": "",
                "glyph": "\ue756",
            })
            return results

        # 2. Direct URL detection
        if q and _URL_RE.match(q):
            url = q if q.lower().startswith(("http://", "https://")) else f"https://{q}"
            results.append({
                "id": f"url:{url}",
                "name": f"Open {q}",
                "subtitle": f"Open directly in default browser ({url})",
                "category": "WEB",
                "hasIcon": "",
                "glyph": "\ue774",
            })

        # 3. Installed Windows Apps (fast in-memory fuzzy match)
        app_hits = self._scanner.filterApps(q)
        for a in app_hits[: (60 if not q else 16)]:
            results.append({
                "id": f"app:{a['id']}",
                "name": a["name"],
                "subtitle": a["subtitle"],
                "category": "APP",
                "hasIcon": a["hasIcon"],
                "iconId": a["id"],
                "glyph": "",
            })

        # 4. Windows 11 Settings & System Tools
        if q:
            setting_scored = []
            for title, desc, target, kws in WINDOWS_SETTINGS:
                sc = max(_fuzzy_score(q, title, desc), _fuzzy_score(q, kws, title) // 2)
                if sc > 0:
                    setting_scored.append((sc, title, desc, target))
            setting_scored.sort(key=lambda t: (-t[0], t[1]))
            for _, title, desc, target in setting_scored[:8]:
                results.append({
                    "id": f"setting:{target}",
                    "name": title,
                    "subtitle": f"Windows Settings  •  {desc}",
                    "category": "SYS",
                    "hasIcon": "",
                    "glyph": "\ue713",
                })

            # 5. Web Search fallback (always available cleanly; at top if nothing matched locally!)
            web_item = {
                "id": f"web:{q}",
                "name": f'Search the web for "{q}"',
                "subtitle": "Open internet search in your default browser",
                "category": "WEB",
                "hasIcon": "",
                "glyph": "\ue774",
            }
            results.append(web_item)

        return results

    @Slot(str)
    def searchFilesAsync(self, query: str) -> None:
        """Query Windows' native SYSTEMINDEX on a background thread (0% idle RAM/CPU)."""
        q = query.strip()
        with self._file_lock:
            self._file_seq += 1
            seq = self._file_seq
        if len(q) < 2:
            self.fileResultsReady.emit(q, [])
            return
        threading.Thread(target=self._query_systemindex, args=(q, seq), daemon=True).start()

    def _query_systemindex(self, q: str, seq: int) -> None:
        items: list[dict[str, str]] = []
        try:
            import pythoncom
            import win32com.client

            pythoncom.CoInitialize()
            try:
                safe = q.replace("'", "''").replace("%", "").replace("[", "").replace("]", "")
                if not safe:
                    return
                conn = win32com.client.Dispatch("ADODB.Connection")
                conn.ConnectionTimeout = 2
                conn.CommandTimeout = 2
                conn.Open('Provider=Search.CollatorDSO;Extended Properties="Application=Windows";')
                sql = (
                    "SELECT TOP 12 System.ItemNameDisplay, System.ItemPathDisplay "
                    "FROM SYSTEMINDEX "
                    f"WHERE System.ItemNameDisplay LIKE '%{safe}%' "
                    "ORDER BY System.DateModified DESC"
                )
                rs = conn.Execute(sql)[0]
                seen: set[str] = set()
                while not rs.EOF:
                    with self._file_lock:
                        if seq != self._file_seq:
                            break
                    name = str(rs.Fields.Item(0).Value or "").strip()
                    path = str(rs.Fields.Item(1).Value or "").strip()
                    rs.MoveNext()
                    if not name or not path or path.lower() in seen:
                        continue
                    # Skip noisy internal caches / Start Menu .lnk duplicates
                    low = path.lower()
                    if low.endswith(".lnk") or "\\appdata\\local\\temp\\" in low or "\\.git\\" in low:
                        continue
                    if not os.path.exists(path):
                        continue
                    seen.add(path.lower())
                    fid = "file_" + hashlib.md5(low.encode("utf-8")).hexdigest()[:12]
                    self._icon_provider.register_path(fid, path)
                    self._file_paths[fid] = path
                    is_dir = os.path.isdir(path)
                    parent_str = str(Path(path).parent)
                    items.append({
                        "id": f"file:{fid}",
                        "name": name,
                        "subtitle": parent_str,
                        "category": "DIR" if is_dir else "FILE",
                        "hasIcon": "1",
                        "iconId": fid,
                        "glyph": "\ue8b7" if is_dir else "\ue8a5",
                    })
                conn.Close()
            finally:
                pythoncom.CoUninitialize()
        except Exception:
            pass

        with self._file_lock:
            if seq != self._file_seq:
                return
        self.fileResultsReady.emit(q, items)

    @Slot(str, bool, result=bool)
    def execute(self, item_id: str, reveal_folder: bool = False) -> bool:
        if not item_id or ":" not in item_id:
            return False
        kind, payload = item_id.split(":", 1)
        try:
            if kind == "app":
                return self._scanner.launch(payload)
            if kind == "calc":
                cb = QGuiApplication.clipboard()
                if cb:
                    cb.setText(payload)
                return True
            if kind == "setting":
                if payload.startswith("cmd:"):
                    cmd = payload[4:]
                    subprocess.Popen(cmd, shell=True)
                else:
                    os.startfile(payload)
                return True
            if kind == "file":
                path = self._file_paths.get(payload, "")
                if not path or not os.path.exists(path):
                    return False
                if reveal_folder:
                    subprocess.Popen(["explorer.exe", f"/select,{path}"])
                else:
                    os.startfile(path)
                return True
            if kind == "term":
                if payload:
                    subprocess.Popen(["wt.exe", "powershell", "-NoExit", "-Command", payload])
                else:
                    subprocess.Popen(["wt.exe"])
                return True
            if kind == "run":
                subprocess.Popen(payload, shell=True)
                return True
            if kind == "url":
                webbrowser.open(payload)
                return True
            if kind == "web":
                url = "https://www.google.com/search?q=" + urllib.parse.quote_plus(payload)
                webbrowser.open(url)
                return True
        except Exception:
            return False
        return False
