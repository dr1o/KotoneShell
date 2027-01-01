"""
Multi-core post-processor for KotoneExplorer 3D Kotone loops:
  1. Computes a single SHARED union alpha bounding box per paired group
     (camp_main_start + camp_main_loop share the exact box; persona_summon + persona_flip share the exact box).
     For camp_main, masks x >= 900 (inside the 375px empty gap) to exclude the detached far-right hand.
  2. Trims leading 100%-empty frames on oneshot intros (e.g. camp_main_start) for instant entry.
  3. Zeroes RGB on transparent pixels and saves 256-color indexed RGBA PNGs (FASTOCTREE, no dither,
     compress_level=9, optimize=True) — 10x-15x smaller & 4x faster Qt QImage decode with <0.4/255 mean diff!
  4. Writes assets/kotone_3d/loops/manifest.json and visual QA contact sheets in scratch/loops_qa/.
"""
import concurrent.futures
import json
import os
import time
from pathlib import Path

import numpy as np
from PIL import Image, ImageDraw

RAW_DIR = Path(
    r"C:\Users\drio6\.gemini\antigravity\brain\e77ad61a-1d4e-4b93-9e3f-6ec99577238d\scratch\loops_raw"
)
OUT_ROOT = Path(r"c:\P3R linux port\assets\kotone_3d\loops")
QA_DIR = Path(
    r"C:\Users\drio6\.gemini\antigravity\brain\e77ad61a-1d4e-4b93-9e3f-6ec99577238d\scratch\loops_qa"
)

PAD_PX = 8
ALPHA_THRESH = 2

# Optional per-group X search bounds (excludes camp_main's detached far-right hand past the 375px gap)
GROUP_X_LIMIT = {
    "camp_main": (0, 900),
}


def get_alpha_bbox(args):
    path, x_limit = args
    with Image.open(path) as im:
        im = im.convert("RGBA")
        arr = np.asarray(im)
        alpha = arr[:, :, 3]
        if x_limit is not None:
            lx, rx = x_limit
            sub = alpha[:, lx:rx]
            ys, xs = np.where(sub > ALPHA_THRESH)
            if xs.size == 0:
                return None, im.size
            return (int(xs.min()) + lx, int(ys.min()), int(xs.max()) + lx + 1, int(ys.max()) + 1), im.size
        ys, xs = np.where(alpha > ALPHA_THRESH)
        if xs.size == 0:
            return None, im.size
        return (int(xs.min()), int(ys.min()), int(xs.max()) + 1, int(ys.max()) + 1), im.size


def is_non_empty(path: Path, x_limit):
    bbox, _ = get_alpha_bbox((path, x_limit))
    return bbox is not None


def crop_quantize_save(args):
    src_path, dst_path, box = args
    with Image.open(src_path) as im:
        cropped = im.convert("RGBA").crop(box)
        arr = np.array(cropped, dtype=np.uint8)
        # Clean zero-alpha RGB noise so transparent background compresses to near-zero bytes
        arr[arr[:, :, 3] <= 1] = 0
        clean = Image.fromarray(arr, mode="RGBA")
        # 256-color RGBA palette (FASTOCTREE, no dither): ~10-15x smaller, 4x faster Qt decode, <0.4/255 diff
        pal = clean.quantize(colors=256, method=Image.Quantize.FASTOCTREE, dither=Image.Dither.NONE)
        pal.save(dst_path, format="PNG", optimize=True, compress_level=9)
    return dst_path.stat().st_size


def build_qa_sheet(name: str, clip_dir: Path, bg_rgb, sample_fracs: list[float], out_path: Path):
    frames = sorted(clip_dir.glob("frame_*.png"))
    if not frames:
        return
    n = len(frames)
    chosen = [frames[min(n - 1, max(0, int(round(f * (n - 1)))))] for f in sample_fracs]
    imgs = []
    for p in chosen:
        with Image.open(p) as im:
            im = im.convert("RGBA")
            tw = max(1, int(round(im.width * (380.0 / im.height))))
            im = im.resize((tw, 380), Image.Resampling.LANCZOS)
            bg = Image.new("RGBA", im.size, (*bg_rgb, 255))
            bg.alpha_composite(im)
            draw = ImageDraw.Draw(bg)
            draw.rectangle([4, 4, 155, 24], fill=(0, 0, 0, 185))
            draw.text((8, 8), f"{name} #{p.stem[-4:]}", fill=(255, 255, 255, 255))
            imgs.append(bg.convert("RGB"))
    gap = 6
    total_w = sum(i.width for i in imgs) + gap * (len(imgs) - 1)
    sheet = Image.new("RGB", (total_w, 380), (20, 16, 24))
    x = 0
    for im in imgs:
        sheet.paste(im, (x, 0))
        x += im.width + gap
    sheet.save(out_path, format="PNG")


def main():
    t0 = time.time()
    meta_path = RAW_DIR / "raw_meta.json"
    if not meta_path.exists():
        raise FileNotFoundError(f"Missing {meta_path}; run export_kotone_loops.py first.")

    raw_meta = json.loads(meta_path.read_text(encoding="utf-8"))
    OUT_ROOT.mkdir(parents=True, exist_ok=True)
    QA_DIR.mkdir(parents=True, exist_ok=True)

    groups: dict[str, list[dict]] = {}
    for clip in raw_meta.values():
        groups.setdefault(clip["group"], []).append(clip)

    workers = max(2, min(16, (os.cpu_count() or 8)))
    manifest = {
        "version": 1,
        "format": "PNG_RGBA_INDEXED_256",
        "color_space": "sRGB_Standard",
        "clips": {},
    }

    total_files = 0
    total_bytes = 0

    with concurrent.futures.ThreadPoolExecutor(max_workers=workers) as pool:
        for group_name, clips in groups.items():
            x_limit = GROUP_X_LIMIT.get(group_name)
            all_paths = []
            for c in clips:
                cdir = RAW_DIR / c["name"]
                all_paths.extend(sorted(cdir.glob("frame_*.png")))

            print(f"\n[Group: {group_name}] Scanning {len(all_paths)} frames for shared union bbox (x_limit={x_limit})...", flush=True)
            bboxes = list(pool.map(get_alpha_bbox, [(p, x_limit) for p in all_paths]))

            full_w, full_h = bboxes[0][1]
            valid = [b for b, _ in bboxes if b is not None]
            if not valid:
                raise RuntimeError(f"Group {group_name} has all-empty transparent frames!")

            x0 = max(0, min(b[0] for b in valid) - PAD_PX)
            y0 = max(0, min(b[1] for b in valid) - PAD_PX)
            max_x_bound = x_limit[1] if x_limit is not None else full_w
            x1 = min(max_x_bound, max(b[2] for b in valid) + PAD_PX)
            y1 = min(full_h, max(b[3] for b in valid) + PAD_PX)
            # Round to even dimensions for clean GPU alignment
            if (x1 - x0) % 2 == 1:
                if x1 < max_x_bound:
                    x1 += 1
                elif x0 > 0:
                    x0 -= 1
            if (y1 - y0) % 2 == 1:
                if y1 < full_h:
                    y1 += 1
                elif y0 > 0:
                    y0 -= 1

            crop_box = (x0, y0, x1, y1)
            cw, ch = x1 - x0, y1 - y0
            print(f"  Shared crop box: {crop_box} -> {cw}x{ch} (from {full_w}x{full_h})", flush=True)

            for c in clips:
                cname = c["name"]
                src_dir = RAW_DIR / cname
                dst_dir = OUT_ROOT / cname
                dst_dir.mkdir(parents=True, exist_ok=True)
                for old in dst_dir.glob("frame_*.png"):
                    old.unlink()

                src_files = sorted(src_dir.glob("frame_*.png"))
                trimmed_leading = 0
                if c["mode"] == "oneshot":
                    while len(src_files) > 1 and not is_non_empty(src_files[0], x_limit):
                        src_files.pop(0)
                        trimmed_leading += 1

                tasks = [
                    (sp, dst_dir / f"frame_{idx:04d}.png", crop_box)
                    for idx, sp in enumerate(src_files)
                ]
                sizes = list(pool.map(crop_quantize_save, tasks))
                clip_bytes = sum(sizes)
                avg_kb = (clip_bytes / max(1, len(sizes))) / 1024.0
                total_files += len(sizes)
                total_bytes += clip_bytes

                trim_note = f" (trimmed {trimmed_leading} blank lead frames)" if trimmed_leading else ""
                print(
                    f"  Exported {cname:18s}: {len(sizes):3d} frames @ {c['fps']:3d} FPS | "
                    f"{cw}x{ch} | {clip_bytes / (1024*1024):5.2f} MB (avg {avg_kb:4.1f} KB/frame){trim_note}",
                    flush=True,
                )

                manifest["clips"][cname] = {
                    "path": f"assets/kotone_3d/loops/{cname}",
                    "pattern": "frame_%04d.png",
                    "group": group_name,
                    "mode": c["mode"],
                    "fps": c["fps"],
                    "frames": len(sizes),
                    "duration_sec": round(len(sizes) / float(c["fps"]), 3),
                    "width": cw,
                    "height": ch,
                    "crop_box_in_source": list(crop_box),
                    "source_resolution": [full_w, full_h],
                    "total_bytes": clip_bytes,
                    "avg_frame_kb": round(avg_kb, 2),
                    "animation": c["animation"],
                }

    manifest["handoffs"] = {
        "camp_main": {"intro": "camp_main_start", "loop": "camp_main_loop"},
        "camp_stats": {"intro": "camp_stats_start", "loop": "camp_stats_loop"},
        "persona_action": {
            "loop": "persona_summon",
            "trigger_flip": "persona_flip",
            "trigger_shoot": "persona_shoot",
            "trigger_shoot_color": "persona_shoot_color",
            "orpheus_holo": "orpheus_summon_holo",
            "orpheus_color": "orpheus_summon_color",
        },
        "home_title": {"loop": "title_loop"},
    }
    vfx_dir = Path(r"c:\P3R linux port\assets\kotone_3d\vfx")
    if vfx_dir.exists():
        manifest["vfx"] = {
            "path": "assets/kotone_3d/vfx",
            "glass_shards": [f.name for f in sorted(vfx_dir.glob("glass_shard_*.png"))],
            "line_flashes": [f.name for f in sorted(vfx_dir.glob("T_FX_LineFlash_*.png"))],
            "flares": [f.name for f in sorted(vfx_dir.glob("T_FX_Flare_*.png"))],
            "stars": [f.name for f in sorted(vfx_dir.glob("T_FX_*Star_*.png"))],
            "sparks": [f.name for f in sorted(vfx_dir.glob("T_FX_Spark_*.png"))],
        }

    manifest_path = OUT_ROOT / "manifest.json"
    manifest_path.write_text(json.dumps(manifest, indent=2), encoding="utf-8")

    qa_specs = [
        ("title_loop",           (24, 38, 72),   [0.0, 0.25, 0.50, 0.75, 1.0]),
        ("camp_main_start",      (226, 56, 122), [0.0, 0.15, 0.40, 0.70, 1.0]),
        ("camp_main_loop",       (226, 56, 122), [0.0, 0.25, 0.50, 0.75, 1.0]),
        ("camp_stats_start",     (226, 56, 122), [0.0, 0.25, 0.50, 0.75, 1.0]),
        ("camp_stats_loop",      (226, 56, 122), [0.0, 0.25, 0.50, 0.75, 1.0]),
        ("persona_summon",       (28, 12, 24),   [0.0, 0.25, 0.50, 0.75, 1.0]),
        ("persona_flip",         (28, 12, 24),   [0.0, 0.25, 0.47, 0.70, 1.0]),
        ("persona_shoot",        (28, 12, 24),   [0.0, 0.25, 0.50, 0.75, 1.0]),
        ("persona_shoot_color",  (20, 14, 32),   [0.0, 0.25, 0.50, 0.75, 1.0]),
        ("orpheus_summon_holo",  (14, 10, 26),   [0.0, 0.25, 0.50, 0.75, 1.0]),
        ("orpheus_summon_color", (14, 10, 26),   [0.0, 0.25, 0.50, 0.75, 1.0]),
    ]
    for cname, bg, fracs in qa_specs:
        cdir = OUT_ROOT / cname
        if cdir.exists():
            build_qa_sheet(cname, cdir, bg, fracs, QA_DIR / f"qa_{cname}.png")

    print(
        f"\nDONE! {total_files} palette-optimized RGBA PNGs ({total_bytes / (1024*1024):.2f} MB total) "
        f"in {time.time() - t0:.1f}s -> {OUT_ROOT}",
        flush=True,
    )
    print(f"Manifest written to: {manifest_path}", flush=True)


if __name__ == "__main__":
    main()
