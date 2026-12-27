"""
Lightweight on-demand Windows SMTC (System Media Transport Controls) backend
for Kotone's Walkman NW-S203F MP3 Player (Phase 5B).

Zero background polling when the Walkman is hidden: only queries Windows SMTC
on demand when the Walkman opens, on a gentle 1.5s timer while visible, or
right after Play/Pause/Prev/Next clicks.
"""
from __future__ import annotations

import asyncio
import base64
import io
import threading
from PySide6.QtCore import Property, QObject, Signal, Slot
from PIL import Image


class MediaPlayerBackend(QObject):
    mediaChanged = Signal()

    def __init__(self) -> None:
        super().__init__()
        self._title = ""
        self._artist = ""
        self._playing = False
        self._has_media = False
        self._cover_data_url = ""
        self._last_thumb_sig = ""
        self._busy = False

    @Property(str, notify=mediaChanged)
    def title(self) -> str:
        return self._title

    @Property(str, notify=mediaChanged)
    def artist(self) -> str:
        return self._artist

    @Property(bool, notify=mediaChanged)
    def playing(self) -> bool:
        return self._playing

    @Property(bool, notify=mediaChanged)
    def hasMedia(self) -> bool:
        return self._has_media

    @Property(str, notify=mediaChanged)
    def coverUrl(self) -> str:
        return self._cover_data_url

    @Slot()
    def refresh(self) -> None:
        if self._busy:
            return
        self._busy = True
        threading.Thread(target=self._run_action, args=("refresh",), daemon=True).start()

    @Slot()
    def togglePlayPause(self) -> None:
        threading.Thread(target=self._run_action, args=("toggle",), daemon=True).start()

    @Slot()
    def nextTrack(self) -> None:
        threading.Thread(target=self._run_action, args=("next",), daemon=True).start()

    @Slot()
    def prevTrack(self) -> None:
        threading.Thread(target=self._run_action, args=("prev",), daemon=True).start()

    def _run_action(self, action: str) -> None:
        try:
            asyncio.run(self._async_action(action))
        except Exception:
            pass
        finally:
            if action == "refresh":
                self._busy = False

    async def _async_action(self, action: str) -> None:
        from winrt.windows.media.control import (
            GlobalSystemMediaTransportControlsSessionManager as SMTC,
            GlobalSystemMediaTransportControlsSessionPlaybackStatus as Status,
        )
        from winrt.windows.storage.streams import DataReader

        mgr = await SMTC.request_async()
        sess = mgr.get_current_session()
        if sess is None:
            changed = self._has_media or self._playing or self._title != ""
            self._title = ""
            self._artist = ""
            self._playing = False
            self._has_media = False
            self._cover_data_url = ""
            self._last_thumb_sig = ""
            if changed:
                self.mediaChanged.emit()
            return

        if action == "toggle":
            await sess.try_toggle_play_pause_async()
            await asyncio.sleep(0.12)
        elif action == "next":
            await sess.try_skip_next_async()
            await asyncio.sleep(0.25)
        elif action == "prev":
            await sess.try_skip_previous_async()
            await asyncio.sleep(0.25)

        props = await sess.try_get_media_properties_async()
        info = sess.get_playback_info()

        title = (props.title or "").strip() if props else ""
        artist = (props.artist or "").strip() if props else ""
        playing = bool(info and info.playback_status == Status.PLAYING)
        has_media = bool(title or artist)

        thumb_sig = f"{title}|{artist}"
        cover_url = self._cover_data_url
        if thumb_sig != self._last_thumb_sig:
            cover_url = ""
            if props and props.thumbnail:
                try:
                    stream = await props.thumbnail.open_read_async()
                    size = int(stream.size)
                    if 0 < size < 6_000_000:
                        reader = DataReader(stream)
                        await reader.load_async(size)
                        raw = bytearray(size)
                        reader.read_bytes(raw)
                        # Shrink to crisp 128x128 square JPEG data URL (~4 KB RAM!)
                        im = Image.open(io.BytesIO(raw)).convert("RGB")
                        side = min(im.width, im.height)
                        left = (im.width - side) // 2
                        top = (im.height - side) // 2
                        im = im.crop((left, top, left + side, top + side)).resize(
                            (128, 128), Image.Resampling.LANCZOS
                        )
                        buf = io.BytesIO()
                        im.save(buf, format="JPEG", quality=86)
                        b64 = base64.b64encode(buf.getvalue()).decode("ascii")
                        cover_url = f"data:image/jpeg;base64,{b64}"
                except Exception:
                    cover_url = ""
            self._last_thumb_sig = thumb_sig

        changed = (
            title != self._title
            or artist != self._artist
            or playing != self._playing
            or has_media != self._has_media
            or cover_url != self._cover_data_url
        )
        self._title = title
        self._artist = artist
        self._playing = playing
        self._has_media = has_media
        self._cover_data_url = cover_url
        if changed:
            self.mediaChanged.emit()
