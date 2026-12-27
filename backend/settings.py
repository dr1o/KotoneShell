"""
Persistent JSON settings for P3R Kotone Shell (C:/P3R linux port/settings.json).
Stores theme mode ("schedule" | "pink" | "darkhour"), Dark Hour schedule hours,
Replace Windows Key toggle, and customizable global keybinds.
"""
from __future__ import annotations

import json
from pathlib import Path

SETTINGS_PATH = Path(__file__).resolve().parent.parent / "settings.json"

DEFAULT_HOTKEYS = {
    "dialogue": "Alt+Q",
    "search": "Alt+Space",
    "calendar": "Alt+C",
    "clock": "Alt+T",
    "media": "Alt+M",
}

DEFAULTS = {
    "themeMode": "schedule",
    "darkHourStart": 21,
    "darkHourEnd": 5,
    "replaceWinKey": False,
    "customAltTab": True,
    "wipeDurationMs": 390,
    "sfxEnabled": True,
    "hideTaskbar": True,
    "autoHzOnBattery": True,
    "fuukaCallouts": True,
    "hotkeys": dict(DEFAULT_HOTKEYS),
}


def load_settings() -> dict:
    data = {
        "themeMode": DEFAULTS["themeMode"],
        "darkHourStart": DEFAULTS["darkHourStart"],
        "darkHourEnd": DEFAULTS["darkHourEnd"],
        "replaceWinKey": DEFAULTS["replaceWinKey"],
        "customAltTab": DEFAULTS["customAltTab"],
        "wipeDurationMs": DEFAULTS["wipeDurationMs"],
        "sfxEnabled": DEFAULTS["sfxEnabled"],
        "hideTaskbar": DEFAULTS["hideTaskbar"],
        "autoHzOnBattery": DEFAULTS["autoHzOnBattery"],
        "fuukaCallouts": DEFAULTS["fuukaCallouts"],
        "hotkeys": dict(DEFAULT_HOTKEYS),
    }
    try:
        if SETTINGS_PATH.exists():
            raw = json.loads(SETTINGS_PATH.read_text(encoding="utf-8"))
            if isinstance(raw, dict):
                mode = str(raw.get("themeMode", data["themeMode"])).strip().lower()
                if mode in ("schedule", "pink", "darkhour"):
                    data["themeMode"] = mode
                s = raw.get("darkHourStart")
                e = raw.get("darkHourEnd")
                if isinstance(s, int) and 0 <= s <= 23:
                    data["darkHourStart"] = s
                if isinstance(e, int) and 0 <= e <= 23:
                    data["darkHourEnd"] = e
                if isinstance(raw.get("replaceWinKey"), bool):
                    data["replaceWinKey"] = raw["replaceWinKey"]
                if isinstance(raw.get("customAltTab"), bool):
                    data["customAltTab"] = raw["customAltTab"]
                wd = raw.get("wipeDurationMs")
                if isinstance(wd, int) and 120 <= wd <= 800:
                    data["wipeDurationMs"] = wd
                if isinstance(raw.get("sfxEnabled"), bool):
                    data["sfxEnabled"] = raw["sfxEnabled"]
                if isinstance(raw.get("hideTaskbar"), bool):
                    data["hideTaskbar"] = raw["hideTaskbar"]
                if isinstance(raw.get("autoHzOnBattery"), bool):
                    data["autoHzOnBattery"] = raw["autoHzOnBattery"]
                if isinstance(raw.get("fuukaCallouts"), bool):
                    data["fuukaCallouts"] = raw["fuukaCallouts"]
                hk = raw.get("hotkeys")
                if isinstance(hk, dict):
                    for k in DEFAULT_HOTKEYS:
                        v = hk.get(k)
                        if isinstance(v, str) and v.strip():
                            data["hotkeys"][k] = v.strip()
    except Exception:
        pass
    return data


def save_settings(
    theme_mode: str,
    start_hour: int,
    end_hour: int,
    replace_win_key: bool | None = None,
    hotkeys: dict[str, str] | None = None,
    custom_alt_tab: bool | None = None,
    wipe_duration_ms: int | None = None,
    sfx_enabled: bool | None = None,
    hide_taskbar: bool | None = None,
    auto_hz_on_battery: bool | None = None,
    fuuka_callouts: bool | None = None,
) -> None:
    try:
        current = load_settings()
        payload = {
            "themeMode": theme_mode,
            "darkHourStart": int(start_hour) % 24,
            "darkHourEnd": int(end_hour) % 24,
            "replaceWinKey": current["replaceWinKey"] if replace_win_key is None else bool(replace_win_key),
            "customAltTab": current["customAltTab"] if custom_alt_tab is None else bool(custom_alt_tab),
            "wipeDurationMs": current["wipeDurationMs"] if wipe_duration_ms is None else max(120, min(800, int(wipe_duration_ms))),
            "sfxEnabled": current["sfxEnabled"] if sfx_enabled is None else bool(sfx_enabled),
            "hideTaskbar": current["hideTaskbar"] if hide_taskbar is None else bool(hide_taskbar),
            "autoHzOnBattery": current["autoHzOnBattery"] if auto_hz_on_battery is None else bool(auto_hz_on_battery),
            "fuukaCallouts": current["fuukaCallouts"] if fuuka_callouts is None else bool(fuuka_callouts),
            "hotkeys": current["hotkeys"] if hotkeys is None else dict(hotkeys),
        }
        SETTINGS_PATH.write_text(json.dumps(payload, indent=2) + "\n", encoding="utf-8")
    except Exception:
        pass


def is_hour_in_range(hour: int, start_hour: int, end_hour: int) -> bool:
    """True when `hour` (0..23) falls inside [start_hour, end_hour) with midnight wrap support."""
    if start_hour == end_hour:
        return False
    if start_hour < end_hour:
        return start_hour <= hour < end_hour
    # Wraps across midnight (e.g. 21:00 -> 05:00)
    return hour >= start_hour or hour < end_hour
