"""
Builds all Vanilla P3R Makoto Yuki (Electric Cobalt Blue) assets for KotoneShell v2:
  1. assets/makoto/makoto_e1..e3.png + makoto_rim_{blue|dh}.png (from PC0001 FModel export)
  2. assets/search/makoto_shards/shard_0..3.png + shard_0..3_shadow.png (Makoto, Yukari, Aigis, Mitsuru)
  3. assets/dialogue/*_blue.png & assets/hud/triangle_blue.png (hue-shifted to Vanilla P3R Cobalt Blue)
  4. assets/party_hud/makoto_normal.png & makoto_low.png
  5. assets/shop/makoto_alt_{blue|dh}.png (pop-art Makoto silhouette for Alt+Tab / Win+Tab)
"""
from __future__ import annotations

import colorsys
from pathlib import Path
from PIL import Image, ImageEnhance, ImageFilter

ROOT = Path(r"C:\P3R linux port")
PC0001_DIR = ROOT / r"tools\FModel\Output\Exports\P3R\Content\Xrd777\UI\Bustup\Textures\PC0001"
STATUS_DIR = ROOT / r"tools\FModel\Output\Exports\P3R\Content\Xrd777\UI\Camp\Status\Textures"


def apply_p3r_color_grade(img: Image.Image) -> Image.Image:
    rgba = img.convert("RGBA")
    r, g, b, a = rgba.split()
    rgb = Image.merge("RGB", (r, g, b))
    lut = [min(255, int(((i / 255.0) ** 1.32) * 255.0 + 0.5)) for i in range(256)]
    rgb = rgb.point(lut * 3)
    rgb = ImageEnhance.Color(rgb).enhance(1.18)
    rgb = ImageEnhance.Contrast(rgb).enhance(1.06)
    # Check if alpha max is ~128 (raw UE4 half-alpha) or already 255 (FModel decoded)
    a_max = a.getextrema()[1]
    if a_max <= 145:
        a = a.point([min(255, int(v * 2.02)) for v in range(256)])
    rr, gg, bb = rgb.split()
    return Image.merge("RGBA", (rr, gg, bb, a))


def make_rim_silhouette(alpha_ch: Image.Image, rgb_color: tuple[int, int, int], dilate_px: int = 9) -> Image.Image:
    dilated = alpha_ch.filter(ImageFilter.MaxFilter(dilate_px)).filter(ImageFilter.GaussianBlur(0.8))
    sharp_a = dilated.point([0 if v < 60 else min(255, int((v - 60) * 1.8)) for v in range(256)])
    out = Image.new("RGBA", alpha_ch.size, (*rgb_color, 255))
    out.putalpha(sharp_a)
    return out


def hue_shift_pink_to_blue(im: Image.Image) -> Image.Image:
    """Shift pink/magenta hues (~0.83..1.0 and 0.0..0.06) into Vanilla P3R Electric Cobalt Blue (~0.585)."""
    rgba = im.convert("RGBA")
    px = rgba.load()
    out = Image.new("RGBA", rgba.size)
    opx = out.load()
    w, h = rgba.size
    for y in range(h):
        for x in range(w):
            r, g, b, a = px[x, y]
            if a == 0:
                continue
            hh, ll, ss = colorsys.rgb_to_hls(r / 255.0, g / 255.0, b / 255.0)
            if ss > 0.12 and (hh >= 0.78 or hh <= 0.08):
                # Map pink/rose/magenta cleanly to P3R Cobalt Blue (0.585)
                nh = 0.585 + ((hh - 0.93) * 0.18 if hh >= 0.78 else (hh + 0.07) * 0.18)
                nh = nh % 1.0
                nr, ng, nb = colorsys.hls_to_rgb(nh, ll, min(1.0, ss * 1.05))
                opx[x, y] = (int(nr * 255), int(ng * 255), int(nb * 255), a)
            else:
                opx[x, y] = (r, g, b, a)
    return out


def build_makoto_bustups() -> Image.Image:
    out_dir = ROOT / "assets" / "makoto"
    out_dir.mkdir(parents=True, exist_ok=True)

    base = Image.open(PC0001_DIR / "T_BU_PC0001_PoseA_C000.png").convert("RGBA")
    x0, y0, x1, y1 = base.getbbox()
    pad = 28
    crop_box = (max(0, x0 - pad), max(0, y0 - pad), min(base.width, x1 + pad), y1)

    target_h = 620
    scale = target_h / (crop_box[3] - crop_box[1])
    target_w = int(round((crop_box[2] - crop_box[0]) * scale))
    eye_offset = (672, 1076)

    rim_alpha = None
    first_graded = None
    for tag in ("E1", "E2", "E3"):
        eye = Image.open(PC0001_DIR / f"T_BU_PC0001_F00_C900_{tag}.png").convert("RGBA")
        comp = base.copy()
        if eye.width < base.width and eye.height < base.height:
            comp.alpha_composite(eye, eye_offset)
        cropped = comp.crop(crop_box)
        graded = apply_p3r_color_grade(cropped)
        resized = graded.resize((target_w, target_h), Image.Resampling.LANCZOS)
        resized.save(out_dir / f"makoto_{tag.lower()}.png", "PNG", optimize=True)
        if rim_alpha is None:
            rim_alpha = resized.split()[3]
            first_graded = resized
    print(f"Built Makoto bustups ({target_w}x{target_h}) in {out_dir}")

    if rim_alpha is not None:
        make_rim_silhouette(rim_alpha, (0, 156, 255), dilate_px=9).save(out_dir / "makoto_rim_blue.png", "PNG", optimize=True)
        make_rim_silhouette(rim_alpha, (29, 185, 120), dilate_px=9).save(out_dir / "makoto_rim_dh.png", "PNG", optimize=True)
    return first_graded


def build_makoto_shards() -> None:
    out_dir = ROOT / "assets" / "search" / "makoto_shards"
    out_dir.mkdir(parents=True, exist_ok=True)
    # 0=Makoto, 1=Yukari, 2=Aigis, 3=Mitsuru
    picks = [
        (0, "T_UI_Camp_Status_Character_0001.png"),
        (1, "T_UI_Camp_Status_Character_0002.png"),
        (2, "T_UI_Camp_Status_Character_0007.png"),
        (3, "T_UI_Camp_Status_Character_0005.png"),
    ]
    dark_rgb = (10, 44, 148)
    light_rgb = (78, 188, 255)

    for idx, fname in picks:
        im = Image.open(STATUS_DIR / fname).convert("RGBA").resize((960, 960), Image.Resampling.LANCZOS)
        im.save(out_dir / f"shard_{idx}.png", "PNG", optimize=True)

        sh = Image.new("RGBA", (960, 960), (0, 0, 0, 0))
        spx = im.load()
        dpx = sh.load()
        for y in range(960):
            for x in range(960):
                r, g, b, a = spx[x, y]
                if a == 0:
                    continue
                lum = (0.299 * r + 0.587 * g + 0.114 * b) / 255.0
                dpx[x, y] = (
                    int(dark_rgb[0] + (light_rgb[0] - dark_rgb[0]) * lum),
                    int(dark_rgb[1] + (light_rgb[1] - dark_rgb[1]) * lum),
                    int(dark_rgb[2] + (light_rgb[2] - dark_rgb[2]) * lum),
                    a,
                )
        sh.save(out_dir / f"shard_{idx}_shadow.png", "PNG", optimize=True)
    print(f"Built 4 Makoto/SEES Search shards + cobalt duotone shadows in {out_dir}")


def build_blue_ui_twins() -> None:
    dlg = ROOT / "assets" / "dialogue"
    for name in ("dialogue_box", "choice_box", "nameplate", "fuuka_e1", "fuuka_e2", "fuuka_e3"):
        src = dlg / f"{name}_pink.png"
        if src.exists():
            hue_shift_pink_to_blue(Image.open(src)).save(dlg / f"{name}_blue.png", "PNG", optimize=True)
    tri = ROOT / "assets" / "hud" / "triangle_pink.png"
    if tri.exists():
        hue_shift_pink_to_blue(Image.open(tri)).save(ROOT / "assets" / "hud" / "triangle_blue.png", "PNG", optimize=True)
    print("Built Vanilla P3R Blue dialogue & HUD UI twins")


def build_party_hud_and_shop(makoto_bust: Image.Image) -> None:
    # 1. Party HUD face (match kotone_normal.png size)
    hud_dir = ROOT / "assets" / "party_hud"
    ref_size = (256, 256)
    ref_path = hud_dir / "kotone_normal.png"
    if ref_path.exists():
        ref_size = Image.open(ref_path).size
    w, h = makoto_bust.size
    face_crop = makoto_bust.crop((int(w * 0.06), 0, int(w * 0.94), int(h * 0.62)))
    face_fit = face_crop.resize(ref_size, Image.Resampling.LANCZOS)
    face_fit.save(hud_dir / "makoto_normal.png", "PNG", optimize=True)
    # Slightly darker/urgent tint for low battery
    low = ImageEnhance.Color(face_fit).enhance(0.65)
    low.save(hud_dir / "makoto_low.png", "PNG", optimize=True)

    # 2. Alt+Tab / Win+Tab pop-art Makoto silhouette (blue & dark hour)
    shop_dir = ROOT / "assets" / "shop"
    src = Image.open(STATUS_DIR / "T_UI_Camp_Status_Character_0001.png").convert("RGBA")
    bbox = src.getbbox()
    cropped = src.crop(bbox)
    target_h = 560
    target_w = max(1, int(round(cropped.width * (target_h / cropped.height))))
    sil_src = cropped.resize((target_w, target_h), Image.Resampling.LANCZOS)

    for tag, primary_rgb in (("blue", (18, 128, 255)), ("dh", (29, 185, 120))):
        out = Image.new("RGBA", sil_src.size, (0, 0, 0, 0))
        spx = sil_src.load()
        opx = out.load()
        for y in range(target_h):
            for x in range(target_w):
                r, g, b, a = spx[x, y]
                if a < 20:
                    continue
                lum = (0.299 * r + 0.587 * g + 0.114 * b) / 255.0
                if lum > 0.62:
                    opx[x, y] = (245, 250, 255, a)
                else:
                    opx[x, y] = (*primary_rgb, a)
        out.save(shop_dir / f"makoto_alt_{tag}.png", "PNG", optimize=True)
    print("Built Makoto Party HUD faces & Alt+Tab pop-art silhouettes")


if __name__ == "__main__":
    bust = build_makoto_bustups()
    build_makoto_shards()
    build_blue_ui_twins()
    build_party_hud_and_shop(bust)
    print("ALL MAKOTO ASSETS BUILT OK")
