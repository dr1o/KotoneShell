"""
Pre-renders authentic 2x HiDPI Persona 3 Reload Audio & Display Config assets into
C:/P3R linux port/assets/audio/ using:
  - ATLUS T_UI_Camp_12_texture.png ("CONFIG" slanted bold-italic word-art)
  - FeMC assets/femc_ui/T_UI_Camp_13_texture.png (FeMC pink music note)
  - FeMC Config.json exact plum/pink tonal ramp (+ hue-rotated Dark Hour Emerald twin)
"""
from __future__ import annotations

import colorsys
import json
from pathlib import Path
from PIL import Image, ImageChops, ImageDraw

CAMP12_TEX = Path(
    r"C:\P3R linux port\assets\atlus_rips\P3R\Content\Xrd777\UI\Camp\Root\Texture\T_UI_Camp_12_texture.png"
)
CAMP13_TEX = Path(r"C:\P3R linux port\assets\femc_ui\T_UI_Camp_13_texture.png")
FEMC_CFG = Path(r"C:\Pirates Life For Me\Reloaded II\User\Mods\p3rpc.femc\Config.json")
OUT_DIR = Path(r"C:\P3R linux port\assets\audio")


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


def tint_white_sprite(im: Image.Image, rgb: tuple[int, int, int], alpha_scale: float = 1.0) -> Image.Image:
    a = im.getchannel("A")
    if alpha_scale < 1.0:
        a = a.point(lambda v: int(round(v * alpha_scale)))
    out = Image.new("RGBA", im.size, (*rgb, 255))
    out.putalpha(a)
    return out


def lerp_rgb(a, b, t: float):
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


def slice_config_wordart() -> Image.Image:
    """Cleanly slice ONLY 'CONFIG' from Row 1 of T_UI_Camp_12_texture.png (strictly y=0..104 so Row 2 never bleeds in)."""
    im = Image.open(CAMP12_TEX).convert("RGBA")
    row1 = im.crop((0, 0, im.width, 102))
    a = row1.getchannel("A")
    apx = a.load()
    cols_nonempty = [any(apx[x, y] > 20 for y in range(row1.height)) for x in range(row1.width)]
    spans = []
    in_span = False
    start = 0
    gap = 0
    for x, ne in enumerate(cols_nonempty):
        if ne:
            if not in_span:
                start = x
                in_span = True
            gap = 0
        else:
            if in_span:
                gap += 1
                if gap >= 20:
                    spans.append((start, x - gap))
                    in_span = False
    if in_span:
        spans.append((start, row1.width))
    # Word 0 = TUTORIAL, Word 1 = CONFIG, Word 2 = DICTIONARY
    x0, x1 = spans[1] if len(spans) >= 2 else (600, 1130)
    cropped = row1.crop((max(0, x0 - 2), 0, min(row1.width, x1 + 2), row1.height))
    bb = cropped.getbbox()
    return cropped.crop(bb) if bb else cropped


def slice_music_note() -> Image.Image:
    """Slice ONLY FeMC's pink music note from T_UI_Camp_13_texture.png (strictly above 'SET')."""
    im = Image.open(CAMP13_TEX).convert("RGBA")
    region = im.crop((815, 225, 995, 340))
    bb = region.getbbox()
    return region.crop(bb) if bb else region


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
    }
    dh = {k: rotate_to_emerald(v) for k, v in pink.items()}
    dh["title_fill"] = (236, 253, 245)
    return pink, dh


def build_all() -> None:
    OUT_DIR.mkdir(parents=True, exist_ok=True)
    pink_pal, dh_pal = load_palettes()

    cfg_word = slice_config_wordart()
    note_pink = slice_music_note()
    note_pink.save(OUT_DIR / "music_note_pink.png", optimize=True)
    rotate_image_to_emerald(note_pink).save(OUT_DIR / "music_note_dh.png", optimize=True)

    for suffix, pal in [("pink", pink_pal), ("dh", dh_pal)]:
        # 1. Official ATLUS CONFIG header word-art with offset FeMC accent shadow
        pad = 24
        hw = cfg_word.width + pad * 2
        hh = cfg_word.height + pad * 2
        hcv = Image.new("RGBA", (hw, hh), (0, 0, 0, 0))
        shadow = tint_white_sprite(cfg_word, pal["border"], 0.95)
        front = tint_white_sprite(cfg_word, pal["title_fill"], 1.0)
        hcv.alpha_composite(shadow, (pad + 7, pad + 6))
        hcv.alpha_composite(front, (pad, pad))
        hcv.save(OUT_DIR / f"config_header_{suffix}.png", optimize=True)

        # 2. Angled FeMC Plum->Berry Config Panel (2x HiDPI 1488x1200, logical 744x600)
        W, H = 1488, 1200
        cv = Image.new("RGBA", (W, H), (0, 0, 0, 0))
        dr = ImageDraw.Draw(cv, "RGBA")

        main_poly = [
            (72, 24),
            (W - 22, 16),
            (W - 58, H - 26),
            (32, H - 18),
        ]
        back_poly = [(x - 20, y + 18) for (x, y) in main_poly]
        border_poly = [
            (main_poly[0][0] - 5, main_poly[0][1] - 5),
            (main_poly[1][0] + 5, main_poly[1][1] - 5),
            (main_poly[2][0] + 5, main_poly[2][1] + 5),
            (main_poly[3][0] - 5, main_poly[3][1] + 5),
        ]

        dr.polygon(back_poly, fill=(*pal["back_slab"], 225))
        dr.polygon(border_poly, fill=(*pal["border"], 248))

        mask = Image.new("RGBA", (W, H), (0, 0, 0, 0))
        ImageDraw.Draw(mask, "RGBA").polygon(main_poly, fill=(255, 255, 255, 255))
        mask_a = mask.getchannel("A")

        cv.putalpha(ImageChops.darker(cv.getchannel("A"), ImageChops.invert(mask_a)))
        fill = make_vgrad((W, H), pal["fill_top"], pal["fill_bot"], top_a=240, bot_a=232)
        fill.putalpha(ImageChops.darker(fill.getchannel("A"), mask_a))
        cv.alpha_composite(fill)
        cv.save(OUT_DIR / f"config_panel_{suffix}.png", optimize=True)

    for f in sorted(OUT_DIR.glob("*.png")):
        im = Image.open(f)
        print(f"  OK {f.name:28s} {im.size[0]}x{im.size[1]} ({f.stat().st_size // 1024} KB)")


if __name__ == "__main__":
    build_all()
