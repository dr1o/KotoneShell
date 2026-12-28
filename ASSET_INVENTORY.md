# KotoneShell v2 — Ripped P3R / FeMC Visual Asset Inventory

Quick reference of already-extracted Persona 3 Reload & FeMC Reloaded (`Femc_Project2.8.1`) textures stored locally in `assets/` for future UI effects, transitions, and animations.

---

## 1. Water, Paint & Liquid Splash Sprite Sheets (`assets/femc_ui/`)

Ready-to-use multi-frame liquid/splash animation sheets (warm cream/peach + Kotone magenta-pink splashes, paint streaks, and bubble bursts from P3R Camp transitions):

| File | Resolution | Contents & Best Uses |
| :--- | :--- | :--- |
| [T_UI_Camp_03_texture.png](file:///C:/P3R%20linux%20port/assets/femc_ui/T_UI_Camp_03_texture.png) | `2048×2048` | **2×2 grid (4 frames, `1024×1024` each):** Dense rising water/paint splash bursts & floating pink/cream bubble sprays — great for fullscreen menu transitions, burst reveals, or stylized splash wipes. |
| [T_UI_Camp_04_texture.png](file:///C:/P3R%20linux%20port/assets/femc_ui/T_UI_Camp_04_texture.png) | `2048×2048` | **2×2 grid (4 frames, `1024×1024` each):** Tall vertical liquid streaks & dripping paint columns with fine pink bubble trails — ideal for vertical slash wipes, curtain transitions, or edge accents. |
| [T_UI_Camp_05_texture.png](file:///C:/P3R%20linux%20port/assets/femc_ui/T_UI_Camp_05_texture.png) | `2048×1024` | **2×1 top-edge dissipation frames:** Trailing pink bubble droplets & paint residue fading upward — ideal as the final frames of the `Camp_03 → Camp_04 → Camp_05` splash sequence. |

---

## 2. P3R Camp Stamps, Icons & UI Atlases (`assets/femc_ui/`)

| File | Resolution | Contents & Notes |
| :--- | :--- | :--- |
| [T_UI_Camp_09_texture.png](file:///C:/P3R%20linux%20port/assets/femc_ui/T_UI_Camp_09_texture.png) | `4096×2048` | Official skewed **`LEADER`**, **`PARTY`**, **`NAVI`**, **`RESERVE`** stamps, orange Slash/Strike/Pierce attack-type icons, pink crystal shard icon (top-center), lock/sync badges, `THEURGY`/`PERSONA` tags, and Camp guide prompts. |
| [T_UI_Camp_11_texture.png](file:///C:/P3R%20linux%20port/assets/femc_ui/T_UI_Camp_11_texture.png) | `2048×1024` | Blue Velvet Room butterflies (3 wing frames), angled magenta **`Reward`** wedge, white chevron/arrows, and white-on-transparent Camp labels (preview over dark `#14121B`). |
| [T_UI_Camp_13_texture.png](file:///C:/P3R%20linux%20port/assets/femc_ui/T_UI_Camp_13_texture.png) | `1024×1024` | Pink music note icon, **`SET`** badge, `>>` chevron, and config/audio prompt labels. |
| [T_UI_Keyhelp_Camp_00_texture.png](file:///C:/P3R%20linux%20port/assets/femc_ui/T_UI_Keyhelp_Camp_00_texture.png) | `1024×512` | Camp button/keyhelp icons & frame parts. |
| [T_UI_Mail_Main_00_texture.png](file:///C:/P3R%20linux%20port/assets/femc_ui/T_UI_Mail_Main_00_texture.png) | `2048×1024` | Mail UI chrome + companion bustups (`T_UI_Mail_Main_Bustup103/104/105.png`, `1024×1024` each). |
| [T_UI_Community_02_texture.png](file:///C:/P3R%20linux%20port/assets/femc_ui/T_UI_Community_02_texture.png) | `1024×1024` | Social Link / Commu UI accents. |
| [T_UI_SaveLoad_01_texture.png](file:///C:/P3R%20linux%20port/assets/femc_ui/T_UI_SaveLoad_01_texture.png) | `1024×1024` | Save/Load slot frames & markers. |
| [T_UI_TownMap_00_texture.png](file:///C:/P3R%20linux%20port/assets/femc_ui/T_UI_TownMap_00_texture.png) | `2048×1024` | Town Map pins & route graphics. |
| [T_UI_Facility_WeaponShop_00_texture.png](file:///C:/P3R%20linux%20port/assets/femc_ui/T_UI_Facility_WeaponShop_00_texture.png) | `2048×1024` | Shop UI headers & accents (`T_UI_Facility_Common_00_texture.png`, `T_UI_ShimpleShop_Common_00_texture.png`). |
| [T_UI_GenericSelect_texture.png](file:///C:/P3R%20linux%20port/assets/femc_ui/T_UI_GenericSelect_texture.png) | `2048×256` | Generic selection highlight strips. |
| [T_UI_Title_Headsup.png](file:///C:/P3R%20linux%20port/assets/femc_ui/T_UI_Title_Headsup.png) | `2048×2048` | FeMC title/warning splash screen graphic. |
| [T_UI_VoiceAnswer_00_texture.png](file:///C:/P3R%20linux%20port/assets/femc_ui/T_UI_VoiceAnswer_00_texture.png) | `2048×2048` | Network / Voice Answer chart graphics. |

---

## 3. Kotone Shards & Character Catalogs

- **Active Search Shard Assets (`assets/search/`):**
  - `kotone_shard_portrait.png` (`2048×2048`, non-transparent bbox `(312, 523, 1490, 2048)` → visible height ratio `0.745`)
  - `kotone_shard_shadow.png` (`1024×1024`, full-bleed bbox `(0, 0, 1024, 1024)` → scale at `0.745×` portrait canvas height for 1-to-1 match)
  - `kotone_shard_glass.png` (`512×256`, zoomed eye/face reflection used for 3D Camp party shard)
- **Full FeMC Artist Catalogs (`assets/femc_catalog/`):**
  - `1_PartyPanels/` (`_SHEET_1_PartyPanels.png`)
  - `2_StatusPortraits_Shard/` (`_SHEET_2_StatusPortraits_Shard.png` — 11 alternate Kotone shard artists)
  - `3_LevelUpPortraits/` (`_SHEET_3_LevelUpPortraits.png`)
  - `4_Cutins/` (`_SHEET_4_Cutins.png`)
  - `5_AOA_School/` (`_SHEET_5_AOA_School.png`)
  - `6_Commu_SocialLink/` (`_SHEET_6_Commu_Bustups.png` — pink-tinted monochrome S.E.E.S. & Social Link bustups)
- **Animated Sequences:**
  - `assets/kotone_menu/pngseq00.png`..`pngseq11.png` (12-frame menu animation)
  - `assets/shop/kotone_walk_01..06_(pink|dh).png` (6-frame walk cycle, Pink & Dark Hour)
  - `assets/kotone_waves/` (animated wave frames)

---

## 4. Pending Vanilla S.E.E.S. Party Shards Drop Folder

Drop FModel-ripped vanilla S.E.E.S. party shards and `PLG` shard polygon JSONs into:
- **`assets/search/party_shards/`**
  - Textures: `T_UI_Camp_Status_Character_0002.png` .. `0010.png` (plus `_Shadow.png` / `_Glass.png`)
  - Vector shard polygons: `PLG_UI_Camp_*.json` (from `P3R/Content/Xrd777/UI/Camp/Status/` & `Camp/Root/`)
