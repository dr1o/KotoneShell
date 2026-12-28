# KotoneShell v2 — Phase B Master Revision Spec

> **Status:** Spec Gathering (UI-by-UI `/grill-me` pass — **NO code execution until all UIs are locked and user gives greenlight**).  
> **Global Goals:**
> 1. Lighter & cleaner than Windows 11 / ExplorerPatcher, wrapped in authentic *Persona 3 Reload: Episode Kotone* UI/UX.
> 2. **100% Keyboard-Only UX** across every overlay (`WASD`/Arrows, `Q`/`E`, `Tab`, `Enter`, `Esc`/`C`).
> 3. **Style with Substance** — crisp P3R kinetic choreography, zero-radius geometry, tactile SFX, subtle 3D accents / optional PQ2 Kotone.
>
> ### Global Unified SFX Standard (All Modified UIs)
> - **Cursor Move:** `Sys_Cursor.wav` (`cursor_menu`) everywhere
> - **Confirm (Normal):** `ok_1.wav` (`confirm_1`)
> - **Confirm (Important — launching apps, power actions, committing/entering major screens):** `ok_2.wav` (`confirm_2`)
> - **Close / Back / Cancel (all menus):** `error.wav` (`cancel` — same sound currently used when closing Alt+Tab)

---

## UI #1: `Alt+Q` Dialogue Hub + Walkman Blade + NWZ-B173F ✅ LOCKED

**Visual References:** `C:\P3R linux port\revisions\alt q\` (`childish doodle.png`, `current alt q.png`, `inspiration.png`, `INSPIRATION 2.png`)

### 1. New Kinetic Backdrop: Swallowtail Diagonal Ribbon + SEES Pinwheel Circle
- **Position & Layering:** Sits **behind Fuuka, Kotone, and the choice box** (`z` behind portraits & boxes).
- **Color & Tonal Depth:** P3R one-hue bright-pink tonal ramp (`#FF5D9E` face, `#C42466` deep offset underside slab, `#FFA6CA` pale leading-edge strip, `#D62D73` hard-edged cel-shade diagonal hatch stripes on the tail ends; hue-rotated emerald in Dark Hour).
- **Geometry:**
  - Bold diagonal swallowtail (M-notched) ribbons sweeping from **bottom-left** and **top-right**, stopping cleanly with a visible **open gap** (`~0.34×` circle radius) before the circle. Zero idle drift once settled.
  - **Outer Ring:** Crisp White ring with **2 opposite curved bold uppercase `S.E.E.S.` stamps** (per-character tangent arc rotation) that **slowly rotate continuously on idle** (the only idle motion).
  - **Inner 4-Quadrant Circle:** Alternating **Light Pink + Crisp White** quadrants (Emerald + White in Dark Hour). **Stationary on idle** (does NOT spin on its own).
- **Animations & Transitions (`Motion.speed = 3.0` — 3× slower for readable choreography):**
  - **On Open (`Alt+Q`):** Both swallowtail ribbon arms whip in simultaneously from off-screen and lock at the gap, then the SEES circle pops out of the gap between the facing swallowtail notches.
  - **On Navigation (synchronized with Dialogue Choices):**
    - **`Up` / `Esc` (back to parent tree):** Inner 4-quadrant circle briefly pops/enlarges → snaps **45° counter-clockwise (left)** → settles back to original size.
    - **`Down` / `Enter` (enter sub-menu):** Inner 4-quadrant circle briefly pops/enlarges → snaps **45° clockwise (right)** → settles back to original size.

### 2. Compact 4-Item Dialogue Tree (Fixes Bottom Clipping)
- **Root Menu (4 items):**
  1. **`Search & Launch`** → opens `Alt+Space` Universal Search
  2. **`System & Tools`** → sub-menu:
     - `Configs`
     - `Network & Bluetooth`
     - `System Analysis`
     - `Clipboard & Memos`
  3. **`Schedule & Mail`** → sub-menu:
     - `Check Mail & Notifications`
     - `Check the Calendar`
     - *(Phase C: `Ask Fuuka / Hourly Report`)*
  4. **`Power Options`** → sub-menu:
     - `Sleep`
     - `Restart`
     - `Shut Down`
     - `Lock Screen`
- **Navigation:** `Esc` in a sub-menu spins the inner circle 45° left and returns to Root; `Esc` at Root closes `Alt+Q`.

### 3. Walkman / Media Blade (`WalkmanPlayer.qml`)
- **Always visible in `Alt+Q`** (counters the dark magenta of the dialogue & choice boxes).
- **Color Overhaul:** Switch main base color from dark plum to the **same lighter bright pink** used for the `MAIL` badge & diagonal ribbon, with high-contrast crisp white/dark-ink text & controls.

### 4. Sony WALKMAN NWZ-B173F Mass Storage Support (`WalkmanDevice.cpp`)
- Device connects as **USB Mass Storage** (e.g., `D:\`), not only WPD/MTP.
- Update [`WalkmanDevice.cpp`](file:///C:/P3R%20linux%20port/cpp/src/WalkmanDevice.cpp) to detect removable USB Mass Storage drives (`DRIVE_REMOVABLE` matching volume label `WALKMAN`/`NWZ` or `MUSIC` folder / drive `D:\`), open `D:\MUSIC` directly in `openMusicFolder()`, and directly copy selected audio files to `D:\MUSIC` in `transferMusic()`.

---

## UI #2: `Alt+Space` Universal Search / Diagonal Highway Launcher ✅ LOCKED (Rev 2)

**Visual References:** `C:\P3R linux port\revisions\alt space\` + Wallpaper Engine `Kotone_Angie_DarkHour_Interactive` layer-inversion shaders

### 1. True Bidirectional `Alt+Q` ↔ `Search` Stage Morph (`HubSearchStage.qml`)
- **Single Unified Transparent Stage Window** (`height - 2px` so Wallpaper Engine never pauses, desktop stays visible outside the geometric bands).
- **`Alt+Q` → `Search` (`morphT: 0.0 → 1.0`):** `Alt+Q`'s pink swallowtail diagonal ribbon widens, tilts steeper (`-31° → -62°`), welds into a full-bleed band, and color-morphs into the **Diagonal Deep-Plum App Highway (`#160610`)**, while the S.E.E.S. circle sweeps right & flattens into the **Right Charcoal-Slate Panel divider**.
- **`Search` → `Alt+Q` (`Esc`, `morphT: 1.0 → 0.0`):** Every carried-over shape physically **transforms back** into `Alt+Q`'s bright-pink swallowtail ribbon & S.E.E.S. circle with zero reset!
- **Direct `Alt+Space`:** Enters straight at `morphT = 1.0` with all planes sliding in from screen edges (zero opacity fades, zero `Alt+Q` flash).

### 2. Full-Bleed Diagonal App Highway + Pixel-Exact Horizontal White Info Strip
- **Diagonal Deep-Plum App Highway (`#160610` + saturated `#D81B5B` 2nd slab):** Runs off both top & bottom screen edges ("overload" effect continuing underneath & below the white strip).
- **Horizontal White Active/Info Strip (Wallpaper Engine Polarity Flip):**
  - Cuts horizontally from left edge to right divider with electric cyan (`#00F0FF`) top accent.
  - **Active-Row Lock:** Scrolling `Up`/`Down` (`W`/`S`) glides rows along the diagonal slope so the active item snaps dead-center into the white strip.
  - **Pixel-Exact Inversion:** Dual frame-locked clipped lists flip every pixel inside the white strip from blush-white ink (`#FCF0F4`) to dark plum ink (`#160610`), while the right half displays the `Info` badge, full path/subtitle, and P3R keycap guide.

### 3. Always-Visible Pinned Panel & Top-Left `[Q] APPS [E]` + Search Plate
- **Mid-Left Pinned Apps Panel (`#D81B5B` 2-layer FeMC slab):** Permanently docked beside the highway (`Left`/`Right` or `A`/`D` jumps focus between Pinned ↔ Main Table; `P` pins/unpins; slides off-left during Search Mode typing).
- **Top-Left Plate (`2-layer skewed P3R plate`):** `[Q]`/`[E]` cycles `Apps`, `Frequent`, `Files`, `Settings`; `/` or `Tab` focuses live filter input; `Esc` exits Search Mode → Browse Mode → morphs back to `Alt+Q` (or closes).

### 4. Right Charcoal-Slate Plane (`#22202A`) + Kotone Glass Shards
- Full-height charcoal-slate plane with crisp white left divider, big unobstructed winking Kotone (`kotone_shard_portrait.png`) + crimson offset shadow (`kotone_shard_shadow.png`), and a tight lower-left shattered crystal cluster featuring sharp jagged triangular shards & real clipped slices of `kotone_shard_glass.png`.

---

## UI #3: `CONFIG` (`AudioDisplay.qml`) ✅ LOCKED

**Visual References:** `C:\P3R linux port\revisions\configs\` (`configs current.png`, `configs in game.png`)

### Revisions
1. **Oversized Italic `CONFIG` Footer Watermark:** Enlarge and bold-italicize the bottom-left `CONFIG` text (`~220–240px`, bleeding slightly past the top & bottom edge of the white footer strip) to match `configs in game.png` exactly.
2. **Authentic P3R Keycap Badge Assets & Bottom-Right Guide Bar:**
   - Replace plain `[Q]` / `[E]` text with authentic **P3R PC keycap badges** (dark plum/black keycap with crisp white inner border & bold white key glyph — extracted from game assets or pixel-matched vector component reused across all UIs!).
   - Add the authentic bottom-right **Guide** bar (`Which do you want to change?` + `Guide ───` rule + P3R keycap prompts: `[A][D] Change` · `[Q][E] Tab` · `[C] Close` · `[H] Default Settings` in white italic text with crisp dark plum outline).
   - Ensure `A`/`D`, `W`/`S`, `Q`/`E`, `C`/`Esc`, and `H` all work live alongside Arrow keys.

---

## UI #4: *(Pending — waiting for user)*
