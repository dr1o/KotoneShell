"""
Pre-renders authentic 2x HiDPI Persona 3 Reload Search assets into C:/P3R linux port/assets/search/
combining:
  - ATLUS PLG_UI_GenericSelect.json [4] (solid SELECT) & [5] (hollow SELECT outline)
  - FeMC Reloaded assets/femc_ui/T_UI_GenericSelect_texture.png (pink/magenta gradient bar)
  - FeMC Reloaded assets/femc_ui/T_UI_Camp_03_texture.png (pink/cream paint splatter)
  - FeMC Reloaded Config.json exact tonal ramp (+ hue-rotated Dark Hour Emerald twin)
"""
from __future__ import annotations

import colorsys
import json
from pathlib import Path
from PIL import Image, ImageChops, ImageDraw

PLG_PATH = Path(
    r"C:\P3R linux port\assets\atlus_rips\Exports\P3R\Content\Xrd777\UI\GenericSelect\Plg\PLG_UI_GenericSelect.json"
)
GENSEL_TEX = Path(r"C:\P3R linux port\assets\femc_ui\T_UI_GenericSelect_texture.png")
SPLATTER_TEX = Path(r"C:\P3R linux port\assets\femc_ui\T_UI_Camp_03_texture.png")
FEMC_CFG = Path(r"C:\Pirates Life For Me\Reloaded II\User\Mods\p3rpc.femc\Config.json")
OUT_DIR = Path(r"C:\P3R linux port\assets\search")


def rotate_to_emerald(rgb: tuple[int, int, int]) -> tuple[int, int, int]:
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


def rotate_image_to_emerald(im: Image.Image) -> Image.Image:
    """Fast hue rotation of a pink/magenta RGBA image into Dark Hour Emerald."""
    im = im.convert("RGBA")
    px = im.load()
    out = Image.new("RGBA", im.size)
    opx = out.load()
    w, h = im.size
    for y in range(h):
        for x in range(w):
            r, g, b, a = px[x, y]
            if a == 0:
                continue
            nr, ng, nb = rotate_to_emerald((r, g, b))
            opx[x, y] = (nr, ng, nb, a)
    return out


def lerp_rgb(a: tuple[int, int, int], b: tuple[int, int, int], t: float) -> tuple[int, int, int]:
    t = max(0.0, min(1.0, t))
    return (
        int(round(a[0] + (b[0] - a[0]) * t)),
        int(round(a[1] + (b[1] - a[1]) * t)),
        int(round(a[2] + (b[2] - a[2]) * t)),
    )


def make_vgrad(size: tuple[int, int], top_rgb, bot_rgb, top_a: int, bot_a: int) -> Image.Image:
    w, h = size
    strip = Image.new("RGBA", (1, h))
    px = strip.load()
    for y in range(h):
        t = y / float(max(1, h - 1))
        t_e = t * t * (3.0 - 2.0 * t)
        px[0, y] = (*lerp_rgb(top_rgb, bot_rgb, t_e), int(round(top_a + (bot_a - top_a) * t_e)))
    return strip.resize((w, h), Image.Resampling.BILINEAR)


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
    verts, inds = d["Vertices"], d["Indices"]
    cols = d.get("Colors", [])
    cx_m = (d["MinX"] + d["MaxX"]) * 0.5
    cy_m = (d["MinY"] + d["MaxY"]) * 0.5
    layer = Image.new("RGBA", canvas.size, (0, 0, 0, 0))
    dr = ImageDraw.Draw(layer, "RGBA")
    for t in range(0, len(inds) - 2, 3):
        i0, i1, i2 = inds[t], inds[t + 1], inds[t + 2]
        a0 = (cols[i0] & 0xFF) if i0 < len(cols) else 255
        if a0 == 0:
            continue
        pts = [
            (ox + (verts[i0]["X"] - cx_m) * scale, oy + (verts[i0]["Y"] - cy_m) * scale),
            (ox + (verts[i1]["X"] - cx_m) * scale, oy + (verts[i1]["Y"] - cy_m) * scale),
            (ox + (verts[i2]["X"] - cx_m) * scale, oy + (verts[i2]["Y"] - cy_m) * scale),
        ]
        dr.polygon(pts, fill=rgba)
    canvas.alpha_composite(layer)


def load_palettes():
    cfg = json.loads(FEMC_CFG.read_text(encoding="utf-8"))

    def c(k, fb):
        v = cfg.get(k)
        return (int(v["R"]), int(v["G"]), int(v["B"])) if isinstance(v, dict) else fb

    pink = {
        "back_slab": c("TextBoxBackFillColor", (229, 70, 125)),
        "border": c("TextBoxFrontBorderColor", (250, 80, 139)),
        "fill_top": c("TextBoxFrontFillColor", (34, 0, 21)),
        "fill_bot": (78, 12, 44),
        "accent": c("GenericSelectListColorAfterSchool", (255, 88, 154)),
        "title_fill": (255, 241, 248),
        "title_outline": c("GenericSelectTitle", (255, 88, 159)),
    }
    dh = {k: rotate_to_emerald(v) for k, v in pink.items()}
    dh["title_fill"] = (236, 253, 245)
    return pink, dh


def build_all() -> None:
    OUT_DIR.mkdir(parents=True, exist_ok=True)
    plgs = json.loads(PLG_PATH.read_text(encoding="utf-8"))[0]["Properties"]["PlgData"]["PlgDatas"]
    pink_pal, dh_pal = load_palettes()

    # 1. Extract FeMC's real horizontal hot-pink/magenta gradient bar from T_UI_GenericSelect_texture.png
    gs = Image.open(GENSEL_TEX).convert("RGBA")
    bar_pink = gs.crop((460, 14, 1780, 24)).resize((960, 10), Image.Resampling.LANCZOS)
    bar_pink.save(OUT_DIR / "select_bar_pink.png", optimize=True)
    bar_dh = rotate_image_to_emerald(bar_pink)
    bar_dh.save(OUT_DIR / "select_bar_dh.png", optimize=True)

    # Load FeMC's real pink/cream organic paint splatter + soft 100px top fade so there is zero hard top edge!
    splat_raw = Image.open(SPLATTER_TEX).convert("RGBA")
    splat_pink = splat_raw.crop((0, 0, 1200, 980)).resize((640, 520), Image.Resampling.LANCZOS)
    fade_strip = Image.new("L", (1, splat_pink.height), 255)
    fpx = fade_strip.load()
    for y in range(110):
        fpx[0, y] = int(round(255 * (y / 110.0)))
    fade_mask = fade_strip.resize(splat_pink.size, Image.Resampling.BILINEAR)
    splat_pink.putalpha(ImageChops.darker(splat_pink.getchannel("A"), fade_mask))
    splat_dh = rotate_image_to_emerald(splat_pink)

    for suffix, pal, splat in [("pink", pink_pal, splat_pink), ("dh", dh_pal, splat_dh)]:
        # 2. Angled P3R Search Panel Backdrop (2x HiDPI 1080x1520, logical 540x760)
        W, H = 1080, 1520
        cv = Image.new("RGBA", (W, H), (0, 0, 0, 0))
        dr = ImageDraw.Draw(cv, "RGBA")

        # Exact bold P3R angled trapezoid silhouette (wider top, tapering gently inward at bottom)
        main_poly = [
            (72, 24),
            (W - 22, 14),
            (W - 62, H - 28),
            (32, H - 16),
        ]
        back_poly = [(x - 20, y + 18) for (x, y) in main_poly]
        border_poly = [
            (main_poly[0][0] - 5, main_poly[0][1] - 5),
            (main_poly[1][0] + 5, main_poly[1][1] - 5),
            (main_poly[2][0] + 5, main_poly[2][1] + 5),
            (main_poly[3][0] - 5, main_poly[3][1] + 5),
        ]

        # Saturated offset back slab
        dr.polygon(back_poly, fill=(*pal["back_slab"], 225))
        # Crisp bright outer edge
        dr.polygon(border_poly, fill=(*pal["border"], 248))

        # Interior mask
        mask = Image.new("RGBA", (W, H), (0, 0, 0, 0))
        ImageDraw.Draw(mask, "RGBA").polygon(main_poly, fill=(255, 255, 255, 255))
        mask_a = mask.getchannel("A")

        # Punch out interior from border so translucent plum fill stays clean
        cv.putalpha(ImageChops.darker(cv.getchannel("A"), ImageChops.invert(mask_a)))

        # Clean rich tinted deep plum -> warm berry gradient fill (no redundant SELECT or frozen splatter!)
        fill = make_vgrad((W, H), pal["fill_top"], pal["fill_bot"], top_a=240, bot_a=232)
        fill.putalpha(ImageChops.darker(fill.getchannel("A"), mask_a))
        cv.alpha_composite(fill)
        cv.save(OUT_DIR / f"search_panel_{suffix}.png", optimize=True)

        # Seamless tileable liquid wave ribbon (512x140):
        # 1) NO top border outline
        # 2) Subtle dark ambient-occlusion band right under the crest (for wave overlap depth)
        # 3) Deeper = brighter luminous pink/peach (or emerald) gradient!
        import math
        ww, wh = 512, 140
        wimg = Image.new("RGBA", (ww, wh), (0, 0, 0, 0))
        wpx = wimg.load()
        crest_color = pal["fill_top"]
        mid_color = pal["back_slab"]
        deep_color = (255, 165, 198) if suffix == "pink" else (110, 255, 196)
        for x in range(ww):
            ang = (x / float(ww)) * 2.0 * math.pi
            y_crest = wh * 0.34 + math.sin(ang) * 19.0 + math.sin(ang * 2.0 + 0.9) * 6.5
            max_depth = max(1.0, wh - y_crest)
            for y in range(int(math.floor(y_crest)), wh):
                d = y - y_crest
                if d < 0:
                    continue
                # Anti-aliased 1.5px soft liquid top edge (zero stroke!)
                edge_cov = min(1.0, d / 1.8)
                t = min(1.0, d / max_depth)
                # Subtle AO right under crest (0..10px), then deeper -> brighter!
                if d < 10.0:
                    ao = d / 10.0
                    rgb = lerp_rgb(crest_color, mid_color, 0.35 + 0.65 * ao)
                    alpha = int(round((38 + 24 * ao) * edge_cov))
                else:
                    glow_t = ((d - 10.0) / max(1.0, max_depth - 10.0)) ** 0.85
                    rgb = lerp_rgb(mid_color, deep_color, glow_t * 0.68)
                    alpha = int(round((62 + 68 * glow_t) * edge_cov))
                wpx[x, y] = (*rgb, min(255, alpha))
        wimg.save(OUT_DIR / f"wave_ribbon_{suffix}.png", optimize=True)

        # 3. Official ATLUS SELECT Header Word-Art ([4] solid + [5] offset hollow outline, 2x 560x136)
        hw, hh = 560, 136
        hcv = Image.new("RGBA", (hw, hh), (0, 0, 0, 0))
        # Offset bright pink hollow outline behind solid white SELECT!
        draw_plg(hcv, plgs, 5, hw * 0.50 + 8, hh * 0.52 + 7, (*pal["title_outline"], 240), scale=0.50)
        draw_plg(hcv, plgs, 4, hw * 0.50, hh * 0.50, (*pal["title_fill"], 255), scale=0.50)
        hcv.save(OUT_DIR / f"search_header_{suffix}.png", optimize=True)

    for f in sorted(OUT_DIR.glob("*.png")):
        im = Image.open(f)
        print(f"  OK {f.name:28s} {im.size[0]}x{im.size[1]} ({f.stat().st_size // 1024} KB)")


if __name__ == "__main__":
    build_all()
