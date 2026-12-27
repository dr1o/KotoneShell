"""
Renders Persona 3 Reload's exact ATLUS PLG_UI_Message_00 vector meshes at 2x HiDPI
using FeMC Reloaded Config.json colors with authentic in-game translucent magenta/plum
gradation (plus a hue-rotated Dark Hour Emerald twin).

Outputs into C:/P3R linux port/assets/dialogue/:
  - dialogue_box_pink.png / dialogue_box_dh.png
  - nameplate_pink.png    / nameplate_dh.png
  - choice_box_pink.png   / choice_box_dh.png
  - chevron.png
"""
from __future__ import annotations

import colorsys
import json
from pathlib import Path
from PIL import Image, ImageChops, ImageDraw

PLG_PATH = Path(
    r"C:\P3R linux port\assets\atlus_rips\Exports\P3R\Content\Xrd777\UI\Message\PLG_UI_Message_00.json"
)
TALK_TEX_PATH = Path(
    r"C:\P3R linux port\assets\atlus_rips\P3R\Content\Xrd777\UI\Message\T_UI_Message_texture.png"
)
FEMC_CFG_PATH = Path(
    r"C:\Pirates Life For Me\Reloaded II\User\Mods\p3rpc.femc\Config.json"
)
OUT_DIR = Path(r"C:\P3R linux port\assets\dialogue")


def rotate_to_emerald(rgb: tuple[int, int, int]) -> tuple[int, int, int]:
    """Rotate Kotone Pink hue (~335 deg) -> Dark Hour Emerald (~155 deg) preserving lightness/saturation."""
    r, g, b = rgb[0] / 255.0, rgb[1] / 255.0, rgb[2] / 255.0
    h, l, s = colorsys.rgb_to_hls(r, g, b)
    nh = (h + 0.50) % 1.0
    if s > 0.08:
        nh = (0.432 + (h - 0.935) * 0.25) % 1.0
    nr, ng, nb = colorsys.hls_to_rgb(nh, l, s)
    return (
        max(0, min(255, int(round(nr * 255)))),
        max(0, min(255, int(round(ng * 255)))),
        max(0, min(255, int(round(nb * 255)))),
    )


def lerp_rgb(a: tuple[int, int, int], b: tuple[int, int, int], t: float) -> tuple[int, int, int]:
    t = max(0.0, min(1.0, t))
    return (
        int(round(a[0] + (b[0] - a[0]) * t)),
        int(round(a[1] + (b[1] - a[1]) * t)),
        int(round(a[2] + (b[2] - a[2]) * t)),
    )


def load_femc_palette() -> tuple[dict[str, tuple[int, int, int]], dict[str, tuple[int, int, int]]]:
    cfg = json.loads(FEMC_CFG_PATH.read_text(encoding="utf-8"))

    def c(key: str, fallback: tuple[int, int, int]) -> tuple[int, int, int]:
        v = cfg.get(key)
        if isinstance(v, dict):
            return (int(v["R"]), int(v["G"]), int(v["B"]))
        return fallback

    pink = {
        "tb_back": c("TextBoxBackFillColor", (229, 70, 125)),
        "tb_front": c("TextBoxFrontFillColor", (34, 0, 21)),
        "tb_border": c("TextBoxFrontBorderColor", (250, 80, 139)),
        "tb_haze": c("TextBoxLeftHaze", (121, 7, 42)),
        "sp_back": c("TextBoxSpeakerNameTriangle", (52, 6, 28)),
        "sp_front": c("TextBoxSpeakerNameTriangleFront", (235, 70, 127)),
        "sel_shadow": c("MsgSimpleSelectBoxShadow", (182, 63, 103)),
        "sel_border": c("MsgSimpleSelectBorderColorEx", (73, 4, 33)),
        "sel_fill": c("MindSelWindowFill", (52, 6, 28)),
        # Rich luminous berry-magenta gradient stop sampled from in-game Tartarus screenshot
        "grad_warm": (128, 18, 68),
        "grad_violet": (132, 64, 152),
    }
    dh = {k: rotate_to_emerald(v) for k, v in pink.items()}
    return pink, dh


def draw_plg(
    canvas: Image.Image,
    plgs: list[dict],
    idx: int,
    ox: float,
    oy: float,
    rgba: tuple[int, int, int, int],
    scale: float = 1.0,
) -> None:
    d = plgs[idx]
    verts = d["Vertices"]
    inds = d["Indices"]
    cols = d.get("Colors", [])
    cx_m = (d["MinX"] + d["MaxX"]) * 0.5
    cy_m = (d["MinY"] + d["MaxY"]) * 0.5

    layer = Image.new("RGBA", canvas.size, (0, 0, 0, 0))
    dr = ImageDraw.Draw(layer, "RGBA")

    for t in range(0, len(inds) - 2, 3):
        i0, i1, i2 = inds[t], inds[t + 1], inds[t + 2]
        a0 = (cols[i0] & 0xFF) if i0 < len(cols) else 255
        a1 = (cols[i1] & 0xFF) if i1 < len(cols) else 255
        a2 = (cols[i2] & 0xFF) if i2 < len(cols) else 255
        if a0 == 0 or a1 == 0 or a2 == 0:
            continue
        pts = [
            (ox + (verts[i0]["X"] - cx_m) * scale, oy + (verts[i0]["Y"] - cy_m) * scale),
            (ox + (verts[i1]["X"] - cx_m) * scale, oy + (verts[i1]["Y"] - cy_m) * scale),
            (ox + (verts[i2]["X"] - cx_m) * scale, oy + (verts[i2]["Y"] - cy_m) * scale),
        ]
        dr.polygon(pts, fill=rgba)

    canvas.alpha_composite(layer)


def make_vertical_gradient(
    size: tuple[int, int],
    top_rgb: tuple[int, int, int],
    bot_rgb: tuple[int, int, int],
    top_a: int,
    bot_a: int,
) -> Image.Image:
    w, h = size
    strip = Image.new("RGBA", (1, h))
    px = strip.load()
    for y in range(h):
        t = y / float(max(1, h - 1))
        # Smooth ease curve matching P3R's bottom-lit berry glow
        t_e = t * t * (3.0 - 2.0 * t)
        r, g, b = lerp_rgb(top_rgb, bot_rgb, t_e)
        a = int(round(top_a + (bot_a - top_a) * t_e))
        px[0, y] = (r, g, b, a)
    return strip.resize((w, h), Image.Resampling.BILINEAR)


def make_horizontal_glow(
    size: tuple[int, int],
    rgb: tuple[int, int, int],
    left_a: int,
    mid_a: int,
    right_a: int,
) -> Image.Image:
    w, h = size
    strip = Image.new("RGBA", (w, 1))
    px = strip.load()
    for x in range(w):
        t = x / float(max(1, w - 1))
        if t < 0.5:
            u = t * 2.0
            a = int(round(left_a + (mid_a - left_a) * u))
        else:
            u = (t - 0.5) * 2.0
            a = int(round(mid_a + (right_a - mid_a) * u))
        px[x, 0] = (*rgb, max(0, min(255, a)))
    return strip.resize((w, h), Image.Resampling.BILINEAR)


def render_supersampled(w: int, h: int, ss: int, fn) -> Image.Image:
    big = Image.new("RGBA", (w * ss, h * ss), (0, 0, 0, 0))
    fn(big, ss)
    return big.resize((w, h), Image.Resampling.LANCZOS)


def build_all() -> None:
    OUT_DIR.mkdir(parents=True, exist_ok=True)
    plgs = json.loads(PLG_PATH.read_text(encoding="utf-8"))[0]["Properties"]["PlgData"]["PlgDatas"]
    pink_pal, dh_pal = load_femc_palette()
    talk_strip = Image.open(TALK_TEX_PATH).convert("RGBA") if TALK_TEX_PATH.exists() else None

    for suffix, pal in [("pink", pink_pal), ("dh", dh_pal)]:
        # 1. Dialogue Box — flat matte FeMC deep plum (zero plastic CSS gradients!) + crisp ATLUS rim
        def draw_dialogue(cv: Image.Image, ss: int) -> None:
            cx = cv.width * 0.5
            cy = cv.height * 0.5
            sx = (cv.width * 0.96) / 1065.0

            # Crisp offset back-slab + thin outer border ([9])
            draw_plg(cv, plgs, 9, cx - 5 * ss, cy + 4 * ss, (*pal["tb_back"], 255), scale=sx)
            draw_plg(cv, plgs, 9, cx, cy, (*pal["sel_border"], 255), scale=sx * 0.996)

            # Flat solid FeMC deep plum interior ([10]) — exact ATLUS flat graphic design!
            flat_fill = lerp_rgb(pal["tb_front"], pal["sel_fill"], 0.65)
            draw_plg(cv, plgs, 10, cx, cy, (*flat_fill, 255), scale=sx * 0.994)

        dlg_img = render_supersampled(1960, 440, 2, draw_dialogue)
        dlg_img.save(OUT_DIR / f"dialogue_box_{suffix}.png", optimize=True)

        # 2. Speaker Nameplate ([5] + [7] + official ATLUS T_UI_Message_texture.png "T A L K")
        def draw_nameplate(cv: Image.Image, ss: int) -> None:
            draw_plg(cv, plgs, 7, cv.width * 0.16, cv.height * 0.44, (*pal["sp_front"], 255), scale=1.35 * ss)
            draw_plg(cv, plgs, 5, cv.width * 0.54, cv.height * 0.50, (*pal["sp_back"], 255), scale=2.15 * ss)
            if talk_strip is not None:
                tw = int(cv.width * 0.56)
                th = max(12, int(12 * ss))
                ts = talk_strip.resize((tw, th), Image.Resampling.LANCZOS)
                cv.alpha_composite(ts, (int(cv.width * 0.25), int(cv.height * 0.64)))

        np_img = render_supersampled(640, 180, 2, draw_nameplate)
        np_img.save(OUT_DIR / f"nameplate_{suffix}.png", optimize=True)

        # 3. Choice Box + Speech Tail — crisp flat offset back-slab + flat FeMC deep plum (zero gradients!)
        def draw_choice(cv: Image.Image, ss: int) -> None:
            cx = cv.width * 0.48
            cy = cv.height * 0.46
            sc = (cv.width * 0.86) / 736.3
            tail_x = cx + 310 * sc
            tail_y = cy + 162 * sc

            # Flat offset back-plate ([15]) in FeMC shadow rose
            draw_plg(cv, plgs, 15, cx - 18 * ss, cy - 10 * ss, (*pal["sel_shadow"], 255), scale=sc)

            # Crisp outer border frame ([15] + tail [20])
            draw_plg(cv, plgs, 20, tail_x, tail_y, (*pal["sel_border"], 255), scale=sc * 0.88)
            draw_plg(cv, plgs, 15, cx, cy, (*pal["sel_border"], 255), scale=sc)

            # Flat solid FeMC deep plum interior ([16] + tail [19])
            draw_plg(cv, plgs, 16, cx, cy, (*pal["sel_fill"], 255), scale=sc * 0.992)
            draw_plg(cv, plgs, 19, tail_x - 3 * ss, tail_y - 2 * ss, (*pal["sel_fill"], 255), scale=sc * 0.86)

        ch_img = render_supersampled(980, 560, 2, draw_choice)
        ch_img.save(OUT_DIR / f"choice_box_{suffix}.png", optimize=True)

    # 4. Exact ATLUS Advance Chevron ([2])
    def draw_chev(cv: Image.Image, ss: int) -> None:
        draw_plg(cv, plgs, 2, cv.width * 0.5, cv.height * 0.5, (255, 255, 255, 255), scale=1.65 * ss)

    chev_img = render_supersampled(144, 72, 2, draw_chev)
    chev_img.save(OUT_DIR / "chevron.png", optimize=True)

    for f in sorted(OUT_DIR.glob("*.png")):
        im = Image.open(f)
        print(f"  OK {f.name:28s} {im.size[0]}x{im.size[1]} ({f.stat().st_size // 1024} KB)")


if __name__ == "__main__":
    build_all()
