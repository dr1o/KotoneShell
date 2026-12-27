"""
Recolors Persona-Quickshell's Makoto Blue PNG assets and MP4 background videos
into Kotone Shiomi Pink (#FF4D88 / #D81B5B) using Pillow + ffmpeg.
"""
from __future__ import annotations

import colorsys
import shutil
import subprocess
import sys
from pathlib import Path
from PIL import Image

ROOT = Path(r"C:\P3R linux port")
REF_ASSETS = ROOT / "ref" / "Persona-Quickshell" / "Assets"
OUT_ASSETS = ROOT / "assets"


def hue_shift_png(
    src: Path,
    dst: Path,
    hue_shift_deg: float = 140.0,
    sat_scale: float = 1.12,
    blue_only: bool = True,
) -> None:
    """Shift Makoto blue/cyan hues into Kotone Pink while keeping whites/blacks crisp."""
    dst.parent.mkdir(parents=True, exist_ok=True)
    img = Image.open(src).convert("RGBA")
    px = img.load()
    w, h = img.size
    shift = hue_shift_deg / 360.0

    for y in range(h):
        for x in range(w):
            r, g, b, a = px[x, y]
            if a == 0:
                continue
            rf, gf, bf = r / 255.0, g / 255.0, b / 255.0
            hh, ss, vv = colorsys.rgb_to_hsv(rf, gf, bf)
            if ss < 0.06:
                continue
            deg = hh * 360.0
            if blue_only and not (155.0 <= deg <= 275.0):
                continue
            nh = (hh + shift) % 1.0
            ns = min(1.0, ss * sat_scale)
            nr, ng, nb = colorsys.hsv_to_rgb(nh, ns, vv)
            px[x, y] = (int(nr * 255), int(ng * 255), int(nb * 255), a)

    img.save(dst, "PNG", optimize=True)


def recolor_video(src: Path, dst: Path, hue_deg: float = 142.0, sat: float = 1.15) -> None:
    """Hue-shift MP4 video cleanly into Kotone Pink with H.264 yuv420p for QtMultimedia."""
    dst.parent.mkdir(parents=True, exist_ok=True)
    cmd = [
        "ffmpeg",
        "-y",
        "-hide_banner",
        "-loglevel",
        "error",
        "-i",
        str(src),
        "-vf",
        f"hue=h={hue_deg}:s={sat}",
        "-c:v",
        "libx264",
        "-preset",
        "fast",
        "-crf",
        "21",
        "-pix_fmt",
        "yuv420p",
        "-an",
        str(dst),
    ]
    subprocess.run(cmd, check=True)


def main() -> None:
    print("=== Recoloring P3R PNG Splash Sequence (Kotone Pink) ===")
    png_dir = REF_ASSETS / "p3r menu" / "png"
    for p in sorted(png_dir.glob("*.png")):
        out = OUT_ASSETS / "kotone_menu" / "png" / p.name
        hue_shift_png(p, out, hue_shift_deg=142.0, sat_scale=1.15, blue_only=True)
        print(f"  [PNG] {p.name}")

    print("=== Recoloring P3R Word-Art Power Icons ===")
    icon_dir = REF_ASSETS / "iconpack"
    for p in sorted(icon_dir.glob("*.png")):
        out = OUT_ASSETS / "kotone_icons" / p.name
        if p.stem.endswith("1"):
            # Hover state is already crimson-red + ink black slash; nudge slightly brighter pink-crimson
            hue_shift_png(p, out, hue_shift_deg=-10.0, sat_scale=1.08, blue_only=False)
        else:
            hue_shift_png(p, out, hue_shift_deg=148.0, sat_scale=1.12, blue_only=True)
        print(f"  [ICON] {p.name}")

    print("=== Recoloring Kotone MP3 Player & Components ===")
    player_src = REF_ASSETS / "components" / "player.png"
    if player_src.exists():
        hue_shift_png(
            player_src,
            OUT_ASSETS / "kotone_components" / "player.png",
            hue_shift_deg=128.0,
            sat_scale=1.15,
            blue_only=True,
        )
        print("  [COMP] player.png")
    svg_src = REF_ASSETS / "components" / "AlbumCover-by-Squirrel-Modeller.svg"
    if svg_src.exists():
        shutil.copy2(svg_src, OUT_ASSETS / "kotone_components" / svg_src.name)
        print(f"  [COMP] {svg_src.name}")

    print("=== Recoloring P3R Clock Waves ===")
    wave_dir = REF_ASSETS / "img"
    for p in sorted(wave_dir.glob("wave*.png")):
        out = OUT_ASSETS / "kotone_waves" / p.name
        hue_shift_png(p, out, hue_shift_deg=142.0, sat_scale=1.15, blue_only=True)
    print(f"  [WAVES] {len(list(wave_dir.glob('wave*.png')))} waves recolored")

    print("=== Recoloring P3R Background Videos via ffmpeg ===")
    videos = [
        (REF_ASSETS / "p3r menu" / "part2_optimized.mp4", OUT_ASSETS / "kotone_videos" / "part2_kotone.mp4", 142.0, 1.15),
        (REF_ASSETS / "p3r menu" / "part3_optimized.mp4", OUT_ASSETS / "kotone_videos" / "part3_kotone.mp4", 142.0, 1.15),
        (REF_ASSETS / "videos" / "Options.mp4", OUT_ASSETS / "kotone_videos" / "options_kotone.mp4", 142.0, 1.12),
        (REF_ASSETS / "videos" / "Resume.mp4", OUT_ASSETS / "kotone_videos" / "resume_kotone.mp4", 142.0, 1.15),
    ]
    for src, dst, hue_deg, sat in videos:
        if src.exists():
            print(f"  [VID] {src.name} -> {dst.name} ...")
            recolor_video(src, dst, hue_deg=hue_deg, sat=sat)
            print(f"        OK ({dst.stat().st_size // 1024} KB)")

    print("=== ALL KOTONE PINK ASSETS READY ===")


if __name__ == "__main__":
    main()
