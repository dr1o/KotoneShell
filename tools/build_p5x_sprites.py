"""
Extracts & composites the official FeMC Reloaded `p5x` Kotone bustup (E1/E2/E3 blink frames),
applies in-game P3R sRGB gamma/contrast matching, and pre-bakes lightweight Kotone Pink &
Dark Hour Emerald neon silhouette rims for zero-shader-cost 60fps Qt6 rendering.
"""
from __future__ import annotations

import sys
from pathlib import Path
from PIL import Image, ImageEnhance, ImageFilter

sys.path.insert(0, str(Path(__file__).resolve().parent))
import extract_femc_catalog as ex

P5X_DIR = Path(
    r"C:\Pirates Life For Me\Reloaded II\Mods\Femc_Project2.8.1"
    r"\2d\Bustup\p5x\P3R\Content\Xrd777\UI\Bustup\Textures\PC0001"
)
OUT_DIR = Path(r"C:\P3R linux port\assets\kotone_p5x")
EYE_OFFSET = (672, 1076)  # Exact sub-pixel PC0001 PoseA eye anchor (avg_err=0.2)


def apply_p3r_color_grade(img: Image.Image) -> Image.Image:
    """Convert raw UE4 P3R bustup texture into vivid opaque in-game look.
    NOTE: P3R bustup textures encode normal opaque alpha at 128 (0.5) and special
    subsurface masks at 255, so alpha must be doubled (a * 2, clamped to 255)!
    """
    rgba = img.convert("RGBA")
    r, g, b, a = rgba.split()
    rgb = Image.merge("RGB", (r, g, b))
    # Gamma curve restores deep ink-charcoal blazer & rich skin/hair contrast
    lut = [min(255, int(((i / 255.0) ** 1.38) * 255.0 + 0.5)) for i in range(256)]
    rgb = rgb.point(lut * 3)
    rgb = ImageEnhance.Color(rgb).enhance(1.20)
    rgb = ImageEnhance.Contrast(rgb).enhance(1.06)
    # Restore true opaque alpha (128 -> 255) while preserving crisp antialiased edges!
    a_lut = [min(255, int(v * 2.02)) for v in range(256)]
    a_fixed = a.point(a_lut)
    rr, gg, bb = rgb.split()
    return Image.merge("RGBA", (rr, gg, bb, a_fixed))


def make_rim_silhouette(alpha_ch: Image.Image, rgb_color: tuple[int, int, int], dilate_px: int = 9) -> Image.Image:
    """Pre-bake a crisp solid neon P3R outline silhouette (0% runtime shader cost)."""
    # Crisp morphological dilation via MaxFilter
    dilated = alpha_ch.filter(ImageFilter.MaxFilter(dilate_px))
    # Smooth 1px antialiasing edge
    dilated = dilated.filter(ImageFilter.GaussianBlur(0.8))
    # Harden alpha so it's a sharp Atlus pop-art rim, not a muddy fog
    lut = [0 if v < 60 else min(255, int((v - 60) * 1.8)) for v in range(256)]
    sharp_a = dilated.point(lut)
    out = Image.new("RGBA", alpha_ch.size, (*rgb_color, 255))
    out.putalpha(sharp_a)
    return out


def main() -> None:
    OUT_DIR.mkdir(parents=True, exist_ok=True)
    base = ex.decode_ue4_uasset(P5X_DIR / "T_BU_PC0001_PoseA_C000.uasset").convert("RGBA")

    # Compute tight crop with 24px padding on left/top/right (flush at bottom edge!)
    x0, y0, x1, y1 = base.getbbox()
    pad = 28
    crop_box = (max(0, x0 - pad), max(0, y0 - pad), min(base.width, x1 + pad), y1)

    target_h = 620
    scale = target_h / (crop_box[3] - crop_box[1])
    target_w = int(round((crop_box[2] - crop_box[0]) * scale))

    rim_alpha = None
    for tag in ("E1", "E2", "E3"):
        eye = ex.decode_ue4_uasset(P5X_DIR / f"T_BU_PC0001_F00_C900_{tag}.uasset").convert("RGBA")
        comp = base.copy()
        comp.alpha_composite(eye, EYE_OFFSET)
        cropped = comp.crop(crop_box)
        graded = apply_p3r_color_grade(cropped)
        resized = graded.resize((target_w, target_h), Image.Resampling.LANCZOS)
        out_path = OUT_DIR / f"kotone_p5x_{tag.lower()}.png"
        resized.save(out_path, "PNG", optimize=True)
        print(f"SAVED {out_path.name} ({resized.size}, {out_path.stat().st_size // 1024} KB)")
        if rim_alpha is None:
            rim_alpha = resized.split()[3]

    # Pre-bake hot-pink (#FF2E7E) and Dark Hour Emerald (#1DB978) neon silhouettes
    if rim_alpha is not None:
        rim_pink = make_rim_silhouette(rim_alpha, (255, 46, 126), dilate_px=9)
        rim_pink.save(OUT_DIR / "kotone_p5x_rim_pink.png", "PNG", optimize=True)
        rim_dh = make_rim_silhouette(rim_alpha, (29, 185, 120), dilate_px=9)
        rim_dh.save(OUT_DIR / "kotone_p5x_rim_dh.png", "PNG", optimize=True)
        print("SAVED neon silhouette rims (pink & dark hour)")


if __name__ == "__main__":
    main()
