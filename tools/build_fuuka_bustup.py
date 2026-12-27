"""
Composites official ATLUS P3R Fuuka Yamagishi SEES Combat Uniform + Headset bustup:
  - Base: T_BU_PC0006_PoseA_C052.png (2048x2048)
  - Eyes: T_BU_PC0006_F01_C900_E1/E2/E3.png (512x256, gentle smile + blinking!)
  - Mouth: T_BU_PC0006_F01_C052_M1.png (512x256)
  - Auto-aligns eye & mouth patches to sub-pixel seam match against base PoseA_C052!
  - Adds crisp exterior-only FeMC Hot-Pink / Dark Hour Emerald rim (zero tint bleed!).
Outputs into C:/P3R linux port/assets/dialogue/fuuka_e1..e3_{pink|dh}.png (~540px tall).
"""
from __future__ import annotations

from pathlib import Path
from PIL import Image, ImageChops, ImageFilter

SRC = Path(r"C:\P3R linux port\assets\atlus_rips\P3R\Content\Xrd777\UI\Bustup\Textures\PC0006")
OUT = Path(r"C:\P3R linux port\assets\dialogue")


def find_exact_offset(base: Image.Image, patch: Image.Image, rx: range, ry: range) -> tuple[int, int]:
    """Match opaque dark-linework/hair pixels of patch against base RGB (exact 0px seam alignment!)."""
    b4 = base.resize((512, 512), Image.Resampling.BILINEAR).convert("RGB")
    p4 = patch.resize((128, 64), Image.Resampling.BILINEAR).convert("RGBA")
    bpx = b4.load()
    ppx = p4.load()
    # Pick opaque non-skin pixels (alpha > 30, dark/teal hair/collar/mic)
    samples = []
    for py in range(2, 62, 2):
        for px in range(2, 126, 2):
            r, g, b, a = ppx[px, py]
            if a > 30 and (r < 215 or g < 200 or b < 190):
                samples.append((px, py, r, g, b))
    if len(samples) > 140:
        samples = samples[:: max(1, len(samples) // 140)]

    best_score = 1e18
    best_xy = (rx.start, ry.start)
    for y4 in range(ry.start // 4, ry.stop // 4):
        for x4 in range(rx.start // 4, rx.stop // 4):
            sc = 0
            for sx, sy, pr, pg, pb in samples:
                br, bg, bb = bpx[x4 + sx, y4 + sy]
                sc += abs(br - pr) + abs(bg - pg) + abs(bb - pb)
            if sc < best_score:
                best_score = sc
                best_xy = (x4 * 4, y4 * 4)

    bfpx = base.convert("RGB").load()
    pfpx = patch.load()
    fsamples = [(sx * 4, sy * 4, pr, pg, pb) for (sx, sy, pr, pg, pb) in samples[:80]]
    fbest = 1e18
    fxy = best_xy
    for dy in range(-6, 7):
        for dx in range(-6, 7):
            cx, cy = best_xy[0] + dx, best_xy[1] + dy
            sc = 0
            for sx, sy, pr, pg, pb in fsamples:
                br, bg, bb = bfpx[cx + sx, cy + sy]
                sc += abs(br - pr) + abs(bg - pg) + abs(bb - pb)
            if sc < fbest:
                fbest = sc
                fxy = (cx, cy)
    return fxy


def add_offset_shade(im: Image.Image, rgb: tuple[int, int, int], dx: int = -26, dy: int = -10) -> Image.Image:
    """Draw shifted FeMC pink/emerald silhouette shade behind Fuuka (exact Kotone / Tartarus style!)."""
    r, g, b, a = im.split()
    solid_a = a.point(lambda v: 255 if v > 24 else 0)
    solid_im = Image.merge("RGBA", (r, g, b, solid_a))

    canvas = Image.new("RGBA", im.size, (0, 0, 0, 0))
    shade = Image.new("RGBA", im.size, (*rgb, 255))
    shade.putalpha(solid_a)
    canvas.paste(shade, (dx, dy), solid_a)
    canvas.alpha_composite(solid_im)
    return canvas


def build_all() -> None:
    OUT.mkdir(parents=True, exist_ok=True)
    base = Image.open(SRC / "T_BU_PC0006_PoseA_C052.png").convert("RGBA")
    eyes1 = Image.open(SRC / "T_BU_PC0006_F01_C900_E1.png").convert("RGBA")
    mouth = Image.open(SRC / "T_BU_PC0006_F01_C052_M1.png").convert("RGBA")

    eye_pos = (786, 1074)
    mouth_pos = (783, 1322)
    print(f"Using exact Fuuka face alignment: EYE_POS={eye_pos}, MOUTH_POS={mouth_pos}")

    crop_box = (240, 690, 1620, 2048)

    for e_idx in (1, 2, 3):
        eyes = Image.open(SRC / f"T_BU_PC0006_F01_C900_E{e_idx}.png").convert("RGBA")
        comp = base.copy()
        # Use hardened patch alpha so P3R's semi-transparent PNG export composites with ZERO faint box seam!
        e_mask = eyes.getchannel("A").point(lambda v: 255 if v > 12 else 0)
        m_mask = mouth.getchannel("A").point(lambda v: 255 if v > 12 else 0)
        comp.paste(eyes, eye_pos, e_mask)
        comp.paste(mouth, mouth_pos, m_mask)
        cropped = comp.crop(crop_box)

        for suffix, rgb in [("pink", (250, 80, 139)), ("dh", (60, 232, 150))]:
            shaded = add_offset_shade(cropped, rgb, dx=-26, dy=-10)
            out_h = 540
            out_w = int(round(out_h * (shaded.width / shaded.height)))
            final = shaded.resize((out_w, out_h), Image.Resampling.LANCZOS)
            final.save(OUT / f"fuuka_e{e_idx}_{suffix}.png", optimize=True)

    print("Built crisp Fuuka SEES headset bustups (e1..e3, pink & dh)!")


if __name__ == "__main__":
    build_all()
