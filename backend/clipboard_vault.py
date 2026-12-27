"""
P3R Clipboard Vault & Quick Memos backend (Alt+V).
- Event-driven QClipboard.dataChanged listener (0.0% idle CPU, zero polling!)
- Stores up to 40 recent text snippets & 8 recent images (with live QQuickImageProvider)
- Supports Pin, Delete, Clear Unpinned, & instant auto-paste (sets clipboard + sends Ctrl+V)
- Persistent local P3R Quick Memos (memos.json)
"""
from __future__ import annotations

import ctypes
import hashlib
import json
import logging
import time
from datetime import datetime
from pathlib import Path

from PySide6.QtCore import Property, QObject, QTimer, Signal, Slot
from PySide6.QtGui import QGuiApplication, QImage
from PySide6.QtQuick import QQuickImageProvider

log = logging.getLogger("kotone_shell.clipboard")
MEMOS_PATH = Path(__file__).resolve().parent.parent / "memos.json"

user32 = ctypes.windll.user32
VK_CONTROL = 0x11
VK_V = 0x56
KEYEVENTF_KEYUP = 0x0002


class ClipboardImageProvider(QQuickImageProvider):
    def __init__(self) -> None:
        super().__init__(QQuickImageProvider.ImageType.Image)
        self._images: dict[str, QImage] = {}

    def put(self, key: str, img: QImage) -> None:
        self._images[key] = img

    def remove(self, key: str) -> None:
        self._images.pop(key, None)

    def clear_except(self, keep_keys: set[str]) -> None:
        for k in list(self._images.keys()):
            if k not in keep_keys:
                self._images.pop(k, None)

    def requestImage(self, img_id: str, size, requestedSize):
        key = img_id.split("?")[0]
        img = self._images.get(key)
        if img is None or img.isNull():
            fb = QImage(1, 1, QImage.Format.Format_ARGB32)
            fb.fill(0)
            return fb
        return img


class ClipboardVaultBackend(QObject):
    itemsChanged = Signal()
    memosChanged = Signal()

    def __init__(self, img_provider: ClipboardImageProvider) -> None:
        super().__init__()
        self._img_provider = img_provider
        self._items: list[dict] = []
        self._memos: list[dict] = self._load_memos()
        self._ignore_next = False
        self._seq = 0

        cb = QGuiApplication.clipboard()
        if cb is not None:
            cb.dataChanged.connect(self._on_clipboard_changed)
            # Seed with current clipboard if non-empty
            self._capture_current(cb)

    @Property("QVariantList", notify=itemsChanged)
    def items(self) -> list[dict]:
        return self._items

    @Property("QVariantList", notify=memosChanged)
    def memos(self) -> list[dict]:
        return self._memos

    def _on_clipboard_changed(self) -> None:
        if self._ignore_next:
            self._ignore_next = False
            return
        cb = QGuiApplication.clipboard()
        if cb is not None:
            self._capture_current(cb)

    def _capture_current(self, cb) -> None:
        try:
            mime = cb.mimeData()
            if mime is None:
                return
            now_str = datetime.now().strftime("%H:%M")

            if mime.hasImage():
                img = cb.image()
                if img is not None and not img.isNull() and img.width() > 2 and img.height() > 2:
                    # Lightweight hash from size + scaled 16x16 sample
                    thumb = img.scaled(16, 16)
                    bits = bytes(thumb.constBits())
                    h = hashlib.md5(f"{img.width()}x{img.height()}".encode() + bits).hexdigest()[:12]
                    # Deduplicate
                    existing = next((it for it in self._items if it.get("hash") == h), None)
                    if existing:
                        self._items.remove(existing)
                        existing["timeStr"] = now_str
                        self._items.insert(0, existing)
                    else:
                        self._seq += 1
                        key = f"img_{self._seq}"
                        self._img_provider.put(key, img.copy())
                        self._items.insert(0, {
                            "id": key,
                            "hash": h,
                            "kind": "image",
                            "text": f"Image ({img.width()} × {img.height()})",
                            "preview": f"image://clipimg/{key}",
                            "timeStr": now_str,
                            "pinned": False,
                        })
                    self._prune_items()
                    self.itemsChanged.emit()
                    return

            if mime.hasText():
                txt = (cb.text() or "").strip()
                if not txt:
                    return
                h = hashlib.md5(txt.encode("utf-8", errors="ignore")).hexdigest()[:12]
                existing = next((it for it in self._items if it.get("hash") == h), None)
                if existing:
                    self._items.remove(existing)
                    existing["timeStr"] = now_str
                    self._items.insert(0, existing)
                else:
                    self._seq += 1
                    self._items.insert(0, {
                        "id": f"txt_{self._seq}",
                        "hash": h,
                        "kind": "text",
                        "text": txt,
                        "preview": " ".join(txt.splitlines())[:160],
                        "timeStr": now_str,
                        "pinned": False,
                    })
                self._prune_items()
                self.itemsChanged.emit()
        except Exception as exc:
            log.debug("Clipboard capture skipped: %s", exc)

    def _prune_items(self) -> None:
        # Sort pinned to top while preserving recency order
        pinned = [it for it in self._items if it.get("pinned")]
        unpinned = [it for it in self._items if not it.get("pinned")]

        # Cap unpinned images to 8 & total unpinned to 40
        img_count = 0
        kept_unpinned: list[dict] = []
        for it in unpinned:
            if it["kind"] == "image":
                if img_count >= 8:
                    continue
                img_count += 1
            if len(kept_unpinned) < 40:
                kept_unpinned.append(it)

        self._items = pinned + kept_unpinned
        keep_imgs = {it["id"] for it in self._items if it["kind"] == "image"}
        self._img_provider.clear_except(keep_imgs)

    @Slot(str, bool)
    def pasteItem(self, item_id: str, auto_paste: bool = True) -> None:
        item = next((it for it in self._items if it["id"] == item_id), None)
        if not item:
            return
        cb = QGuiApplication.clipboard()
        if cb is None:
            return
        self._ignore_next = True
        if item["kind"] == "image":
            img = self._img_provider._images.get(item_id)
            if img is not None and not img.isNull():
                cb.setImage(img)
        else:
            cb.setText(item["text"])

        if auto_paste:
            QTimer.singleShot(110, self._send_ctrl_v)

    def _send_ctrl_v(self) -> None:
        try:
            user32.keybd_event(VK_CONTROL, 0, 0, 0)
            user32.keybd_event(VK_V, 0, 0, 0)
            user32.keybd_event(VK_V, 0, KEYEVENTF_KEYUP, 0)
            user32.keybd_event(VK_CONTROL, 0, KEYEVENTF_KEYUP, 0)
        except Exception:
            pass

    @Slot(str)
    def togglePin(self, item_id: str) -> None:
        for it in self._items:
            if it["id"] == item_id:
                it["pinned"] = not bool(it.get("pinned"))
                break
        self._prune_items()
        self.itemsChanged.emit()

    @Slot(str)
    def deleteItem(self, item_id: str) -> None:
        self._items = [it for it in self._items if it["id"] != item_id]
        self._img_provider.remove(item_id)
        self.itemsChanged.emit()

    @Slot()
    def clearUnpinned(self) -> None:
        self._items = [it for it in self._items if it.get("pinned")]
        keep_imgs = {it["id"] for it in self._items if it["kind"] == "image"}
        self._img_provider.clear_except(keep_imgs)
        self.itemsChanged.emit()

    # ── Persistent Quick Memos (Sticky Notes) ──
    def _load_memos(self) -> list[dict]:
        try:
            if MEMOS_PATH.exists():
                raw = json.loads(MEMOS_PATH.read_text(encoding="utf-8"))
                if isinstance(raw, list):
                    return raw
        except Exception:
            pass
        return []

    def _save_memos(self) -> None:
        try:
            MEMOS_PATH.write_text(json.dumps(self._memos, indent=2) + "\n", encoding="utf-8")
        except Exception as exc:
            log.warning("Failed to save memos: %s", exc)

    @Slot(str)
    def addMemo(self, text: str) -> None:
        clean = text.strip()
        if not clean:
            return
        self._memos.insert(0, {
            "id": f"m_{int(time.time() * 1000)}",
            "text": clean,
            "timeStr": datetime.now().strftime("%m/%d %H:%M"),
        })
        self._save_memos()
        self.memosChanged.emit()

    @Slot(str)
    def deleteMemo(self, memo_id: str) -> None:
        self._memos = [m for m in self._memos if m.get("id") != memo_id]
        self._save_memos()
        self.memosChanged.emit()

    @Slot(str)
    def copyMemo(self, memo_id: str) -> None:
        m = next((x for x in self._memos if x.get("id") == memo_id), None)
        if not m:
            return
        cb = QGuiApplication.clipboard()
        if cb is not None:
            self._ignore_next = True
            cb.setText(m["text"])
