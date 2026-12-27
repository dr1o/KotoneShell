"""
Windows 11 Start Menu (.lnk) + UWP (Get-StartApps) application scanner,
fuzzy matcher, and Qt QQuickImageProvider backed by QFileIconProvider.
"""
from __future__ import annotations

import hashlib
import json
import os
import subprocess
import threading
from dataclasses import dataclass
from pathlib import Path

from PySide6.QtCore import QFileInfo, QObject, QSize, Qt, Signal, Slot, Property
from PySide6.QtGui import QImage, QPixmap
from PySide6.QtQuick import QQuickImageProvider
from PySide6.QtWidgets import QFileIconProvider

SKIP_KEYWORDS = (
    "uninstall",
    "readme",
    "release notes",
    "documentation",
    "help",
    "manual",
    "license",
    "website",
    "visit ",
    "support",
    "repair",
    "check for updates",
    "changelog",
    "faq",
)


@dataclass
class AppEntry:
    id: str
    name: str
    subtitle: str
    kind: str  # "lnk", "uwp", "custom"
    target: str
    icon_source: str  # filesystem path for QFileIconProvider, or ""
    args: str = ""


class WindowsIconProvider(QQuickImageProvider):
    """Serves crisp Windows shell icons for `image://appicon/<app_id>`."""

    def __init__(self) -> None:
        super().__init__(QQuickImageProvider.ImageType.Pixmap)
        self._icon_provider = QFileIconProvider()
        self._path_map: dict[str, str] = {}
        self._cache: dict[str, QPixmap] = {}

    def register_path(self, app_id: str, fs_path: str) -> None:
        self._path_map[app_id] = fs_path

    def trim_cache(self, max_items: int = 48) -> None:
        if len(self._cache) > max_items:
            self._cache.clear()

    def requestPixmap(self, id: str, size: QSize, requestedSize: QSize) -> QPixmap:  # type: ignore[override]
        key = id.split("?")[0]
        if key in self._cache:
            pm = self._cache[key]
            size.setWidth(pm.width())
            size.setHeight(pm.height())
            return pm

        fs_path = self._path_map.get(key, "")
        dim = max(48, requestedSize.width() if requestedSize.width() > 0 else 48)
        pm = QPixmap()
        if fs_path and os.path.exists(fs_path):
            qicon = self._icon_provider.icon(QFileInfo(fs_path))
            if not qicon.isNull():
                pm = qicon.pixmap(dim, dim)

        if pm.isNull():
            # Return 1x1 transparent pixmap; QML shows crisp Kotone monogram when width <= 1
            img = QImage(1, 1, QImage.Format.Format_RGBA8888)
            img.fill(Qt.GlobalColor.transparent)
            pm = QPixmap.fromImage(img)

        self._cache[key] = pm
        size.setWidth(pm.width())
        size.setHeight(pm.height())
        return pm


def _resolve_lnk_info(lnk_path: Path) -> tuple[str, str, str]:
    """Resolve .lnk target path, description, and icon location via WScript.Shell COM."""
    try:
        import pythoncom
        import win32com.client

        pythoncom.CoInitialize()
        try:
            shell = win32com.client.Dispatch("WScript.Shell")
            sc = shell.CreateShortCut(str(lnk_path))
            target = (sc.Targetpath or "").strip()
            desc = (sc.Description or "").strip()
            icon_loc = (sc.IconLocation or "").split(",")[0].strip()
            return target, desc, icon_loc
        finally:
            pythoncom.CoUninitialize()
    except Exception:
        return "", "", ""


def _should_skip(name: str) -> bool:
    low = name.lower()
    return any(k in low for k in SKIP_KEYWORDS)


def _fuzzy_score(query: str, name: str, subtitle: str) -> int:
    """Returns match score (>0) or 0 if no match. Strongly favors prefix & word-start."""
    if not query:
        return 1
    q = query.lower().strip()
    n = name.lower()
    s = subtitle.lower()

    if n == q:
        return 10000
    if n.startswith(q):
        return 5000 - len(n)
    idx = n.find(q)
    if idx != -1:
        # Word-boundary bonus
        boundary = 600 if (idx == 0 or n[idx - 1] in " -_./(") else 0
        return 3000 + boundary - idx * 5 - len(n)

    # Subsequence match on name (like Persona-Quickshell's Searchapp.qml)
    ni = 0
    consecutive = 0
    best_consecutive = 0
    first_hit = -1
    for ch in q:
        found = False
        while ni < len(n):
            if n[ni] == ch:
                if first_hit == -1:
                    first_hit = ni
                consecutive += 1
                best_consecutive = max(best_consecutive, consecutive)
                ni += 1
                found = True
                break
            consecutive = 0
            ni += 1
        if not found:
            # Fallback substring check in subtitle
            if q in s:
                return 400 - len(n)
            return 0

    return 1000 + best_consecutive * 120 - first_hit * 10 - len(n)


class AppScanner(QObject):
    """Scans installed Windows apps & exposes fast filtered results + launching to QML."""

    appsChanged = Signal()
    scanningChanged = Signal()

    def __init__(self, icon_provider: WindowsIconProvider) -> None:
        super().__init__()
        self._icon_provider = icon_provider
        self._entries: list[AppEntry] = []
        self._by_id: dict[str, AppEntry] = {}
        self._scanning = False
        self._lock = threading.Lock()
        self.refresh()

    @Property(bool, notify=scanningChanged)
    def scanning(self) -> bool:
        return self._scanning

    @Property(int, notify=appsChanged)
    def totalCount(self) -> int:
        return len(self._entries)

    @Slot()
    def refresh(self) -> None:
        if self._scanning:
            return
        self._scanning = True
        self.scanningChanged.emit()
        threading.Thread(target=self._scan_worker, daemon=True).start()

    def _scan_worker(self) -> None:
        found: dict[str, AppEntry] = {}

        # 1. Built-in Kotone Suite quick entries
        wt_exe = shutil_which("wt.exe")
        yazi_exe = shutil_which("yazi.exe")
        if yazi_exe:
            eid = "custom_yazi"
            icon_src = wt_exe or yazi_exe
            found["yazi file manager"] = AppEntry(
                id=eid,
                name="Yazi File Manager",
                subtitle="P3R Kotone Terminal File Browser",
                kind="custom",
                target=wt_exe or yazi_exe,
                args="-w 0 new-tab --title \"Yazi [Kotone]\" yazi" if wt_exe else "",
                icon_source=icon_src,
            )

        # 2. Scan Start Menu .lnk shortcuts (All Users + Current User)
        start_dirs = [
            Path(os.environ.get("ProgramData", r"C:\ProgramData"))
            / "Microsoft"
            / "Windows"
            / "Start Menu"
            / "Programs",
            Path(os.environ.get("APPDATA", ""))
            / "Microsoft"
            / "Windows"
            / "Start Menu"
            / "Programs",
        ]

        for base in start_dirs:
            if not base.exists():
                continue
            for lnk in base.rglob("*.lnk"):
                name = lnk.stem.strip()
                if not name or _should_skip(name):
                    continue
                norm = name.lower()
                if norm in found:
                    continue

                target, desc, icon_loc = _resolve_lnk_info(lnk)
                if target and _should_skip(Path(target).name):
                    continue

                # Determine clean category/subtitle
                rel_parent = lnk.parent.relative_to(base)
                folder_label = str(rel_parent) if str(rel_parent) != "." else "Application"
                subtitle = desc if desc and desc.lower() != norm else folder_label

                # Prefer resolved target exe for icon; fallback to .lnk itself
                icon_src = ""
                if icon_loc and os.path.exists(icon_loc):
                    icon_src = icon_loc
                elif target and os.path.exists(target):
                    icon_src = target
                else:
                    icon_src = str(lnk)

                eid = "lnk_" + hashlib.md5(str(lnk).lower().encode("utf-8")).hexdigest()[:12]
                found[norm] = AppEntry(
                    id=eid,
                    name=name,
                    subtitle=subtitle,
                    kind="lnk",
                    target=str(lnk),
                    icon_source=icon_src,
                )

        # 3. Scan Windows Store / UWP / Packaged Start Apps via Get-StartApps
        try:
            ps = subprocess.run(
                [
                    "powershell",
                    "-NoProfile",
                    "-ExecutionPolicy",
                    "Bypass",
                    "-Command",
                    "Get-StartApps | ConvertTo-Json -Compress",
                ],
                capture_output=True,
                text=True,
                timeout=12,
                creationflags=subprocess.CREATE_NO_WINDOW,
            )
            if ps.returncode == 0 and ps.stdout.strip():
                raw = json.loads(ps.stdout)
                if isinstance(raw, dict):
                    raw = [raw]
                for item in raw:
                    name = (item.get("Name") or "").strip()
                    appid = (item.get("AppID") or "").strip()
                    if not name or not appid or _should_skip(name):
                        continue
                    norm = name.lower()
                    if norm in found:
                        continue
                    eid = "uwp_" + hashlib.md5(appid.lower().encode("utf-8")).hexdigest()[:12]
                    # If AppID points directly to an exe path, we can grab its icon too
                    icon_src = appid if os.path.exists(appid) else ""
                    found[norm] = AppEntry(
                        id=eid,
                        name=name,
                        subtitle="Windows App",
                        kind="uwp",
                        target=appid,
                        icon_source=icon_src,
                    )
        except Exception:
            pass

        entries = sorted(found.values(), key=lambda e: e.name.lower())
        for e in entries:
            if e.icon_source:
                self._icon_provider.register_path(e.id, e.icon_source)

        with self._lock:
            self._entries = entries
            self._by_id = {e.id: e for e in entries}

        self._scanning = False
        self.scanningChanged.emit()
        self.appsChanged.emit()

    @Slot(str, result="QVariantList")
    def filterApps(self, query: str) -> list[dict[str, str]]:
        with self._lock:
            entries = list(self._entries)

        if not query.strip():
            result = entries
        else:
            scored = []
            for e in entries:
                sc = _fuzzy_score(query, e.name, e.subtitle)
                if sc > 0:
                    scored.append((sc, e))
            scored.sort(key=lambda t: (-t[0], t[1].name.lower()))
            result = [e for _, e in scored]

        return [
            {
                "id": e.id,
                "name": e.name,
                "subtitle": e.subtitle,
                "kind": e.kind,
                "hasIcon": "1" if e.icon_source else "",
            }
            for e in result[:80]
        ]

    @Slot(str, result=bool)
    def launch(self, app_id: str) -> bool:
        with self._lock:
            entry = self._by_id.get(app_id)
        if not entry:
            return False

        try:
            if entry.kind == "lnk":
                os.startfile(entry.target)
                return True
            if entry.kind == "uwp":
                subprocess.Popen(
                    ["explorer.exe", f"shell:AppsFolder\\{entry.target}"],
                    creationflags=subprocess.CREATE_NO_WINDOW,
                )
                return True
            if entry.kind == "custom":
                cmd = f'"{entry.target}" {entry.args}'.strip()
                subprocess.Popen(cmd, shell=True)
                return True
        except Exception:
            return False
        return False


def shutil_which(cmd: str) -> str:
    import shutil

    return shutil.which(cmd) or ""
