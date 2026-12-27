# KotoneShell

> **A native Windows 11 (*Persona 3 Reload: Episode Kotone*) desktop shell built with Qt6 QML (D3D11) & Python.**  
> Zero-bloatware **2-Tier Hybrid Architecture** (`<12 ms` hot overlay opens, **`~6–26 MB` idle RAM**, **`0.0%` idle CPU/GPU**) replacing the Windows Start Menu, Taskbar, Alt+Tab, Search, Action Center, Volume Mixer, Network Flyout, and Snipping Tool with authentic Persona 3 Reload kinetic UI & tactile sound design.

---

## Highlights & Keybinds

All primary hotkeys are **live-rebindable** inside `CONFIG` without restarting the shell.

| Trigger / Hotkey | Module | Description |
|---|---|---|
| **`Win`** *(solo tap)* / **`Alt+Q`** | **Fuuka & Kotone Dialogue Hub** | Storytelling RPG hub featuring SEES Fuuka (left) + Kotone (right) with shifted pink/emerald silhouettes, opaque matte plum dialogue & choice boxes, top-left **ATLUS Clock HUD**, right-side **P3R Battle Party HUD**, **Walkman Media Blade**, and top-right **`Switch Windows`** button. |
| **`Alt+Space`** *(or type in Hub)* | **Universal Search (`SELECT`)** | Instant Windows Search replacement: Start Menu / UWP apps, `ms-settings:`, native `SYSTEMINDEX` files & folders, calculator, and web fallback over a borderless animated D3D11 liquid wave shader. |
| **`Alt+Tab`** *(left)* / **Bottom-Edge Mouse Bump** *(up)* | **FeMC Shop Window Switcher + Hidden Tray Icons** | Toggle-mode window switcher with animated Kotone silhouette, sharp zero-radius skewed P3R taskbar action blades (`New Window`, `Maximize/Restore`, `Minimize`, `File Location`, `Close`, `End Task`), and synchronized **`Q`/`E`** mode-whip into **Hidden Tray Icons** (Electric Violet theme). Swipes from the left on keyboard or up from the bottom edge on mouse bump. |
| **Window Min / Max / Drag / Switch** | **P5X Bidirectional Diagonal Curtain Wipe** | Event-driven Win32 `SetWinEventHook` (`0%` idle CPU) sweeping pink/emerald diagonal curtains across screen or window bounds on minimize, maximize, un-maximize, drag-and-drop, and focus switch. |
| **`Alt+N`** or **Top-Right `MAIL` Badge** | **P3R FeMC `MAIL` Notification Center** | Event-driven WinRT `UserNotificationListener` pulsing top-right `MAIL` badge whenever Windows Action Center has unread notifications; opens the tilted `TODAY'S New Message` inbox (`Up`/`Down` select, `F`/`Enter` dismiss, `X` clear all, `C`/`Esc` close). |
| **`Alt+T`** *(4s peek)* / **`Alt+Q`** | **ATLUS Clock HUD & P3R Battle Party HUD** | Top-left official 30-moon phase Clock with compiled D3D11 underwater wave & S-wave letter refraction (`clock_wave.frag.qsb`), paired with a right-side **Kris Full-Color Kotone Battle Party HUD**: 3-layer animated **Theurgy Wing = Battery %** (on-battery drift, charging sweep, maxxed overdrive glow), **Cyan HP = CPU %**, **Yellow SP = RAM %**. |
| **`Alt+C`** → **`Enter`** | **4-Stage Kotone Calendar & Monthly Calendar** | Authentic 4-stage Atlus calendar cutscene expanding into the full FeMC Monthly Calendar with GPU rising bubbles, gliding weekday badges, and persistent local day notes (`calendar_notes.json`). |
| **`Alt+S`** / **`PrintScreen`** | **Native P3R Kotone Snip** | `<15 ms` zero-disk-I/O screen freeze via `QScreen.grabWindow(0)` with Kotone Pink/Emerald razor crosshair, live `W × H` badge, instant clipboard copy + auto-save PNG to `Pictures\Screenshots`, freeing back to `0 MB` on close. |
| **`Alt+M`** | **Walkman Media Blade & NWZ-B173F Dock** | Live Windows GSMTC Now Playing + playback controls; auto-detects connected **Sony WALKMAN NWZ-B173F** MTP battery % and 1-click music transfer. |
| **Hub → `Audio & Display`** | **FeMC `CONFIG` Screen** | Master Volume/Mute, **Per-App Volume Mixer** (`pycaw`), Laptop WMI Brightness, Output/Input audio switcher, **Hide Windows Taskbar** (auto-restores on quit), **Configurable Dark Hour Schedule**, UI SFX toggle, Diagonal Slash speed, and live keybind recorder. |
| **Hub → `Network & Bluetooth`** | **Fuuka's Wireless, LAN & WARP Terminal** | 100% keyboard-navigable 2-polarity P3R panel with native zero-UAC WinRT **Wi-Fi & Bluetooth hardware `ON/OFF`** switches, **Cloudflare WARP** toggle, inline WPA2 password connect/reveal/forget, and live **Wired LAN / Ethernet** status. |

---

## Architecture (Zero-Bloatware 2-Tier Hybrid)

- **Tier 1 (Hot & Ready, `<12 ms` open, `0.0%` idle CPU/GPU):** `DialogueHub`, `Searchapp`, `AltTabSwitcher`, `WindowWipe`, `WalkmanPlayer`, `ActiveWindowsDock`, `SystemOsd`, `MailBadge`, `BottomEdgeTrigger`.
- **Tier 2 (Cold On-Demand `Loader`, `0 MB` RAM/VRAM idle):** `AudioDisplay` (`CONFIG`), `NetworkPanel`, `MailOverlay`, `Calendar`, `MonthlyCalendar`, `ClockHud`, `PartyBatteryHud`, `WalkmanDeviceDock`, `SnipOverlay`.
- **Automatic Working-Set Trim:** Calls Win32 `EmptyWorkingSet` shortly after overlays close, keeping idle resident RAM around **`6–26 MB`**.
- **Official Tactile UI Sound Design:** Pre-loads 21 curated `.wav` cues via `QSoundEffect` (2-voice pool, 55 ms slider throttle, toggleable in `CONFIG` & tray).

---

## Installation & Asset Setup (Bring Your Own Assets)

> **Copyright Notice:** This repository contains **source code, shaders, and asset-builder scripts only**. No copyrighted *Persona 3 Reload*, *Persona 5: The Phantom X*, or *FeMC Reloaded* textures, fonts, or audio files are redistributed here.

### 1. Clone & Install Python Dependencies
Requires **Windows 11** and **Python 3.11+**:

```powershell
git clone https://github.com/dr1o/KotoneShell.git
cd KotoneShell
python -m venv .venv
.\.venv\Scripts\pip install -r requirements.txt
```

### 2. Prepare Assets from Your Legally Owned Game & Mods
Use **FModel** + **UE4SS** (`.usmap`) with your own copy of *Persona 3 Reload* and the *FeMC Reloaded* mod to extract textures/audio/fonts into `assets/`, then run the included builder scripts in `tools/`:
- `tools/build_atlus_dialogue.py` — Opaque matte FeMC dialogue/choice boxes & nameplates
- `tools/build_fuuka_bustup.py` — Composited SEES Fuuka portrait + shifted FeMC silhouette
- `tools/build_atlus_hud.py` — Official 30-moon phase sprites & Clock HUD assets
- `tools/build_shop_kotone.py` — FeMC Shop `PLG` vector silhouette sprites
- `tools/build_atlus_search.py` — `SELECT` word-art & search assets
- Place your curated UI `.wav` cues in `assets/sfx/UI audio/` and `Amrys-Medium.otf` in `assets/fonts/`.

### 3. Launch
- **Interactive / Debug:** `.\.venv\Scripts\python.exe main.py`
- **Silent Background Daemon:** Double-click `launch_kotone_shell.vbs` (or place a shortcut to `wscript.exe "path\to\launch_kotone_shell.vbs"` in `shell:startup`).

---

## Unfinished / Future Work

- [ ] **P3R Party Battery HUD (Full Hardware Expansion):**
  - Core Battle Party HUD is live (`backend/battery_party.py` + `qml/layers/PartyBatteryHud.qml`) with **Kotone = Laptop Battery + CPU/RAM**, **Fuuka = Sony WALKMAN NWZ-B173F**, and standard Windows Bluetooth PnP battery devices.
  - **Still TODO:** Direct proprietary 2.4 GHz USB-dongle HID battery polling for wireless gaming mice (e.g., **Fantech Helios XD3**) that do not expose standard Bluetooth GATT battery descriptors, custom party portrait assignments per peripheral, and a **Power Mode** switcher (`Balanced` / `Best Performance` / `Power Saver`) inside `CONFIG`.

---

## Credits & Acknowledgments

This fan project stands on the shoulders of incredible artists, game designers, and modding communities:

- **ATLUS / P-Studio** — Original *Persona 3 Reload* UI art direction, typography, choreography, and sound design.
- **FeMC Reloaded Project** — The community mod bringing Kotone Shiomi (*Episode Kotone*) to *Persona 3 Reload*, whose color palette (`Config.json`) and UI re-themes inspired this shell.
- **Kris ([@rabbitgirlkris](https://x.com/rabbitgirlkris))** — Creator of the full-color Kotone Battle Party Panel portraits used as the visual reference & sprite format for the Battle Party HUD.
- **Esa** — Party panel & camp UI mod references.
- **Perfect World Games / Black Wings Audio Visual Studio (*Persona 5: The Phantom X*)** — Inspiration for the Kotone P5X bustup framing and bidirectional diagonal curtain wipe.
- **Linux P3R Quickshell Community** — Original desktop rice inspiration that sparked this native Windows 11 port.
- **FModel, UE4SS, & Reloaded-II Teams** — Open-source Unreal Engine 4 inspection and modding tooling.

---

## AI Transparency Statement

In the interest of full transparency: **KotoneShell was co-developed iteratively with AI coding assistance (Google Antigravity / Gemini)** under continuous human art direction, visual critique, asset extraction, hardware testing, and architectural decisions.

- **Human Role:** Creative vision, Persona 3 Reload / FeMC aesthetic direction, frame-by-frame visual QA & iteration, legal game/mod asset extraction & audio curation, and real-world Windows 11 daily-driver testing.
- **AI Role:** Python/PySide6 backend engineering, Qt6 QML & GLSL shader implementation, Win32/WinRT API integration, debugging, and documentation.
- **Zero AI-Generated Art:** No AI-generated character art, textures, or sound effects are used in the shell; all visuals are either pure mathematical vectors/shaders or user-supplied assets from legally owned game/mod files.

---

## License

Code in this repository is provided for personal, non-commercial, educational, and desktop-customization use. All *Persona 3 Reload* / *Persona 5* trademarks, characters, and assets belong solely to **ATLUS / SEGA**.
