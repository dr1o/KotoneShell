"""
Exports the user's custom PQ2 Chibi Kotone jamming animation from
assets/kotone_3d/scenes/kotone_pq2_animator.blend as a crisp, transparent,
256-color quantized RGBA PNG sprite loop for WalkmanPlayer.qml (Alt+Q Media Blade):
  assets/kotone_3d/loops/pq2_jam/frame_0000.png ..
  assets/kotone_3d/loops/pq2_jam/metadata.json

Framed at the exact 3/4 right-facing angle so she looks right toward the song title!
"""
import json
import math
import shutil
import sys
from pathlib import Path

BLEND = Path(r"c:\P3R linux port\assets\kotone_3d\scenes\kotone_pq2_animator.blend")
OUT_DIR = Path(r"c:\P3R linux port\assets\kotone_3d\loops\pq2_jam")
SCR = Path(r"C:\Users\drio6\.gemini\antigravity\brain\b14dfc7f-3af3-413f-a284-4297bea69a85\scratch")
RAW_DIR = SCR / "pq2_jam_raw"
QA_PATH = SCR / "pq2_jam_qa.png"


def render_in_blender():
    import bpy
    from mathutils import Vector

    SCR.mkdir(parents=True, exist_ok=True)
    if RAW_DIR.exists():
        shutil.rmtree(RAW_DIR)
    RAW_DIR.mkdir(parents=True)
    bpy.ops.wm.open_mainfile(filepath=str(BLEND))
    scene = bpy.context.scene
    scene.view_settings.view_transform = "Standard"
    scene.view_settings.look = "None"
    scene.render.engine = "BLENDER_EEVEE"
    scene.render.film_transparent = True
    scene.render.dither_intensity = 0.0
    scene.render.image_settings.file_format = "PNG"
    scene.render.image_settings.color_mode = "RGBA"
    scene.render.image_settings.compression = 15
    scene.render.resolution_x = 360
    scene.render.resolution_y = 440
    if hasattr(scene.eevee, "taa_render_samples"):
        scene.eevee.taa_render_samples = 16

    f_start = int(scene.frame_start)
    f_end = int(scene.frame_end)
    fps = int(scene.render.fps)
    print(f"Loaded PQ2 blend: frames {f_start}..{f_end} @ {fps} FPS")

    # Sync render visibility with viewport visibility + ensure Naginata (_4_0) & floor Evoker (_5_0, _0_0) are hidden
    for o in bpy.data.objects:
        if o.type == "MESH":
            if o.hide_get() or o.name in ("_4_0", "_5_0", "_0_0"):
                o.hide_render = True
            else:
                o.hide_render = False
            print(f"  Mesh {o.name}: hide_render={o.hide_render}")

    # Measure Kotone's visible body bounding box on frame_start
    scene.frame_set(f_start)
    bpy.context.view_layer.update()
    pts = []
    for o in bpy.data.objects:
        if o.type == "MESH" and not o.hide_render:
            dg = bpy.context.evaluated_depsgraph_get()
            ev = o.evaluated_get(dg)
            m = ev.to_mesh()
            for v in m.vertices:
                pts.append(ev.matrix_world @ v.co)
            ev.to_mesh_clear()

    zmin = min(p.z for p in pts); zmax = max(p.z for p in pts)
    xmin = min(p.x for p in pts); xmax = max(p.x for p in pts)
    ymin = min(p.y for p in pts); ymax = max(p.y for p in pts)
    h = max(0.1, zmax - zmin)
    cx = (xmin + xmax) * 0.5
    cy = (ymin + ymax) * 0.5
    cz = zmin + h * 0.50
    print(f"Visible PQ2 Kotone bbox: h={h:.3f}, center=({cx:.3f}, {cy:.3f}, {cz:.3f})")

    # Exact 3/4 right-facing angle matching user's screenshot (camera at front-right, slightly elevated ~12 deg!)
    # Kotone faces -Y (front); putting camera at (-X, -Y) makes her face to the RIGHT of the frame!
    cd = bpy.data.cameras.new("PQ2JamCam")
    cd.lens = 70.0
    co = bpy.data.objects.new("PQ2JamCam", cd)
    scene.collection.objects.link(co)
    az = math.radians(-50.0)  # camera to her front-right -> she faces 3/4 right toward song title!
    dist = h * 2.25
    co.location = Vector((
        cx + math.sin(az) * dist,
        cy - math.cos(az) * dist,
        cz + h * 0.22,
    ))
    co.rotation_euler = (Vector((cx, cy, cz)) - co.location).to_track_quat("-Z", "Y").to_euler()
    scene.camera = co

    # Render frames f_start .. f_end - 1 (exclude duplicate wrap frame if f_end - f_start >= 10)
    render_end = f_end - 1 if (f_end - f_start) >= 10 else f_end
    raw_files = []
    for idx, f in enumerate(range(f_start, render_end + 1)):
        scene.frame_set(f)
        fp = RAW_DIR / f"frame_{idx:04d}.png"
        scene.render.filepath = str(fp)
        bpy.ops.render.render(write_still=True)
        raw_files.append(fp)

    (RAW_DIR / "render_info.json").write_text(json.dumps({
        "fps": fps, "f_start": f_start, "render_end": render_end, "count": len(raw_files)
    }), encoding="utf-8")
    print(f"Rendered {len(raw_files)} raw transparent frames -> {RAW_DIR}")


def finalize_with_pillow():
    from PIL import Image

    if OUT_DIR.exists():
        shutil.rmtree(OUT_DIR)
    OUT_DIR.mkdir(parents=True)
    info = json.loads((RAW_DIR / "render_info.json").read_text(encoding="utf-8"))
    fps = info["fps"]; f_start = info["f_start"]; render_end = info["render_end"]
    raw_files = sorted(RAW_DIR.glob("frame_*.png"))
    print(f"Quantizing {len(raw_files)} frames @ {fps} FPS...")

    # Compute shared non-transparent bounding box across all frames
    min_x, min_y, max_x, max_y = 99999, 99999, 0, 0
    for fp in raw_files:
        im = Image.open(fp).convert("RGBA")
        bb = im.getbbox()
        if bb:
            min_x = min(min_x, bb[0]); min_y = min(min_y, bb[1])
            max_x = max(max_x, bb[2]); max_y = max(max_y, bb[3])

    pad = 8
    w0, h0 = Image.open(raw_files[0]).size
    crop_box = (max(0, min_x - pad), max(0, min_y - pad), min(w0, max_x + pad), min(h0, max_y + pad))
    cw, ch = crop_box[2] - crop_box[0], crop_box[3] - crop_box[1]
    print(f"Shared crop box: {crop_box} -> {cw}x{ch}")

    # Quantize to 256-color indexed RGBA PNG (zeroed transparent RGB, FASTOCTREE, no dither)
    total_bytes = 0
    out_files = []
    for idx, fp in enumerate(raw_files):
        im = Image.open(fp).convert("RGBA").crop(crop_box)
        # Zero RGB where alpha <= 2 so palette & PNG compression stay ultra-clean
        px = im.load()
        for y in range(ch):
            for x in range(cw):
                r, g, b, a = px[x, y]
                if a <= 2:
                    px[x, y] = (0, 0, 0, 0)
        q = im.quantize(colors=256, method=Image.Quantize.FASTOCTREE, dither=Image.Dither.NONE)
        dst = OUT_DIR / f"frame_{idx:04d}.png"
        q.save(dst, format="PNG", optimize=True)
        total_bytes += dst.stat().st_size
        out_files.append(dst)

    meta = {
        "name": "pq2_jam",
        "fps": fps,
        "frames": len(out_files),
        "width": cw,
        "height": ch,
        "total_kb": round(total_bytes / 1024.0, 1),
        "source_range": [f_start, render_end],
    }
    (OUT_DIR / "metadata.json").write_text(json.dumps(meta, indent=2), encoding="utf-8")
    print(f"DONE! Saved {len(out_files)} frames ({cw}x{ch}, {meta['total_kb']} KB total) -> {OUT_DIR}")

    # Build 6-frame QA contact sheet on dark green/pink background so we inspect alpha & angle!
    picks = [int(i * (len(out_files) - 1) / 5) for i in range(6)]
    sheet = Image.new("RGB", (cw * 6, ch), (18, 128, 86))
    for col, pidx in enumerate(picks):
        fr = Image.open(out_files[pidx]).convert("RGBA")
        sheet.paste(fr, (col * cw, 0), fr)
    sheet.save(QA_PATH)

    shutil.rmtree(RAW_DIR, ignore_errors=True)


if __name__ == "__main__":
    if "--post" in sys.argv:
        finalize_with_pillow()
    else:
        render_in_blender()
