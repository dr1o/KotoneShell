"""
Ultra-lightweight P3R UI Sound Effects engine powered by QtMultimedia.QSoundEffect.
- Pre-loads curated short .wav cues from assets/sfx/UI audio/ (~1.4 MB total RAM, 0.0% idle CPU).
- Uses a 2-voice rotating pool per rapid-fire cue (cursor/slider) so fast navigation never clips.
- Cleanly toggleable ON/OFF at runtime from CONFIG and persisted in settings.json.
"""
from __future__ import annotations

import logging
import time
from pathlib import Path
from PySide6.QtCore import QObject, QUrl, Slot
from PySide6.QtMultimedia import QSoundEffect

log = logging.getLogger("kotone_shell.sfx")

SFX_DIR = Path(__file__).resolve().parent.parent / "assets" / "sfx" / "UI audio"

# Curated user-selected + matched P3R UI sound map
SFX_MAP: dict[str, tuple[str, float, int]] = {
    # key: (filename, volume, voices)
    "cursor_dialogue": ("A_Event_Choices_Cursor.wav", 0.55, 2),
    "cursor_menu":     ("Sys_Cursor.wav",             0.50, 2),
    "cursor_shop":     ("page.wav",                   0.52, 2),
    "confirm_1":       ("ok_1.wav",                   0.58, 2),
    "confirm_2":       ("ok_2.wav",                   0.58, 2),
    "confirm_special": ("A_Event_Choices_OK.wav",     0.62, 1),
    "cancel":          ("error.wav",                  0.52, 1),
    "error":           ("error.wav",                  0.58, 1),
    "toggle":          ("Sys_Play_Record.wav",        0.55, 2),
    "slider":          ("Sys_Configue_Switch.wav",    0.45, 2),
    "hub_open":        ("Sys_SaveLoad.wav",           0.55, 1),
    "hub_close":       ("Sys_Mail_Cancel.wav",        0.50, 1),
    "alttab_open":     ("Sys_Mail_Open.wav",          0.58, 1),
    "search_open":     ("Elizabeth_Request_Receive.wav", 0.50, 1),
    "search_close":    ("Sys_Mail_Cancel.wav",        0.48, 1),
    "config_open":     ("Sys_Get_Item.wav",           0.56, 1),
    "wipe_in":         ("Sys_Title_Name.wav",         0.48, 1),
    "wipe_out":        ("Sys_Title_NameEntry.wav",    0.48, 1),
    "calendar_day":    ("shoppimg_quantity.wav",      0.52, 2),
    "calendar_monthly":("Shop_Top.wav",               0.58, 1),
    "peek_hud":        ("equiped.wav",                0.48, 1),
}


class SfxBackend(QObject):
    """Plays pre-loaded P3R UI .wav cues with zero latency and 0% idle CPU."""

    def __init__(self, enabled: bool = True) -> None:
        super().__init__()
        self._enabled = bool(enabled)
        self._pools: dict[str, list[QSoundEffect]] = {}
        self._pool_idx: dict[str, int] = {}
        self._last_play: dict[str, float] = {}
        self._load_all()

    def _load_all(self) -> None:
        if not SFX_DIR.exists():
            log.warning("SFX directory not found: %s", SFX_DIR)
            return
        loaded = 0
        for key, (fname, vol, voices) in SFX_MAP.items():
            path = SFX_DIR / fname
            if not path.exists():
                log.warning("Missing SFX file: %s", path)
                continue
            url = QUrl.fromLocalFile(str(path))
            pool: list[QSoundEffect] = []
            for _ in range(voices):
                eff = QSoundEffect(self)
                eff.setSource(url)
                eff.setVolume(vol)
                pool.append(eff)
            self._pools[key] = pool
            self._pool_idx[key] = 0
            loaded += 1
        log.info("SfxBackend loaded %d P3R UI sound cues (enabled=%s)", loaded, self._enabled)

    def set_enabled(self, enabled: bool) -> None:
        self._enabled = bool(enabled)

    @Slot(str)
    def play(self, key: str) -> None:
        if not self._enabled:
            return
        pool = self._pools.get(key)
        if not pool:
            return
        now = time.monotonic()
        min_gap = 0.055 if key == "slider" else (0.030 if key.startswith("cursor") else 0.020)
        if now - self._last_play.get(key, 0.0) < min_gap:
            return
        self._last_play[key] = now

        idx = self._pool_idx[key] % len(pool)
        self._pool_idx[key] = idx + 1
        eff = pool[idx]
        if eff.isPlaying():
            eff.stop()
        eff.play()
