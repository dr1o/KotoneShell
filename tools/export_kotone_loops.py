"""
Headless Blender 5.3 batch renderer for KotoneExplorer 3D Kotone loops.
Renders 100% ripped P3R + FeMC Reloaded animations cleanly interpolated to:
  - 60 FPS for idles & 1-shot intros (title_loop, camp_main_start/loop, camp_stats_start/loop, persona_summon)
  - 144 FPS for the fast 1-second Evoker flip (persona_flip)

Outputs raw uncropped RGBA PNGs into a fast scratch directory so
tools/finalize_kotone_loops.py can compute shared per-group union bounding boxes,
auto-crop cleanly (zero transition jump), and multi-core compress into
assets/kotone_3d/loops/.
"""
import json
import sys
import time
from pathlib import Path

import bpy
from bpy_extras import anim_utils

SCENES_DIR = Path(r"c:\P3R linux port\assets\kotone_3d\scenes")
RAW_OUT_DIR = Path(
    r"C:\Users\drio6\.gemini\antigravity\brain\e77ad61a-1d4e-4b93-9e3f-6ec99577238d\scratch\loops_raw"
)

# Each entry: (folder_name, blend_filename, anim_substr, target_fps, loop_mode, res_x, res_y, samples, group_name)
JOBS = [
    ("title_loop",           "kotone_title.blend",         "UIA0031_BASE_Title",         60,  "loop",     1600,  900,  8, "title"),
    ("camp_main_start",      "kotone_camp_main.blend",     "CampTopStart",               60,  "oneshot",  1280,  720, 16, "camp_main"),
    ("camp_main_loop",       "kotone_camp_main.blend",     "CampTopLoop",                60,  "loop",     1280,  720, 16, "camp_main"),
    ("camp_stats_start",     "kotone_camp_stats.blend",    "CampSTATUSStart",            60,  "oneshot",  1280,  720, 16, "camp_stats"),
    ("camp_stats_loop",      "kotone_camp_stats.blend",    "CampSTATUSLoop",             60,  "loop",     1280,  720, 16, "camp_stats"),
    ("persona_summon",       "kotone_skill_ui.blend",      "BTL0032_BASE_SummonLoop",    60,  "loop",      810,  990,  8, "persona"),
    ("persona_flip",         "kotone_skill_ui.blend",      "BTL0040_BASE_PersonaChange", 144, "oneshot",   810,  990,  8, "persona"),
    ("persona_shoot",        "kotone_skill_ui.blend",      "BTL0034_BASE_SummonActStart",60,  "oneshot",   810,  990,  8, "persona"),
    ("persona_shoot_color",  "kotone_summon.blend",        "BTL0034_BASE_SummonActStart",60,  "oneshot",   810,  990, 12, "persona_color"),
    ("orpheus_summon_holo",  "kotone_orpheus_holo.blend",  "BTL0008_BASE_Magic",         60,  "oneshot",   760,  920, 12, "orpheus"),
    ("orpheus_summon_color", "kotone_orpheus_color.blend", "BTL0008_BASE_Magic",         60,  "oneshot",   760,  920, 12, "orpheus"),
]


def activate_scaled_action(arm, anim_substr: str, target_fps: int):
    """
    Finds the armature's own imported action matching anim_substr, copies it in RAM,
    rescales all keyframe X times from 30 FPS -> target_fps for smooth native
    interpolation, and explicitly binds both action + Blender 5.3 action_slot.
    """
    prefix = arm.name + "_"
    matches = [a for a in bpy.data.actions if a.name.startswith(prefix) and anim_substr in a.name]
    if not matches:
        return None, 0, 0.0

    orig = matches[0]
    act = orig.copy()
    act.name = f"__EXPORT_{arm.name}_{anim_substr}_{target_fps}fps"

    src_start, src_end = act.frame_range
    src_span = max(1.0, float(src_end - src_start))
    ratio = float(target_fps) / 30.0

    slot = act.slots[0] if (hasattr(act, "slots") and len(act.slots) > 0) else None
    if slot is not None:
        cbag = anim_utils.action_get_channelbag_for_slot(act, slot)
        if cbag is not None:
            for fc in cbag.fcurves:
                for kp in fc.keyframe_points:
                    kp.co.x = (kp.co.x - src_start) * ratio
                    kp.handle_left.x = (kp.handle_left.x - src_start) * ratio
                    kp.handle_right.x = (kp.handle_right.x - src_start) * ratio
                fc.update()

    if not arm.animation_data:
        arm.animation_data_create()
    arm.animation_data.action = act
    if slot is not None:
        arm.animation_data.action_slot = slot

    out_frames = max(1, int(round(src_span * ratio)))
    return act, out_frames, src_span


def run_job(job, only_filter=None):
    name, blend_name, anim_substr, target_fps, mode, res_x, res_y, samples, group = job
    if only_filter and name not in only_filter:
        return None

    blend_path = SCENES_DIR / blend_name
    out_dir = RAW_OUT_DIR / name
    out_dir.mkdir(parents=True, exist_ok=True)
    # Clean stale frames if re-running
    for old in out_dir.glob("frame_*.png"):
        old.unlink()

    t0 = time.time()
    bpy.ops.wm.open_mainfile(filepath=str(blend_path))
    scene = bpy.context.scene

    # Lock exact color & transparency settings
    scene.view_settings.view_transform = "Standard"
    scene.view_settings.look = "None"
    scene.view_settings.exposure = 0.0
    scene.render.engine = "BLENDER_EEVEE"
    scene.render.film_transparent = True
    scene.render.resolution_x = res_x
    scene.render.resolution_y = res_y
    scene.render.resolution_percentage = 100
    scene.render.fps = target_fps
    scene.render.image_settings.file_format = "PNG"
    scene.render.image_settings.color_mode = "RGBA"
    scene.render.image_settings.color_depth = "8"
    scene.render.dither_intensity = 0.0
    # Fast low zlib during Blender GPU render; multi-core Pillow does union-crop + max compression next!
    scene.render.image_settings.compression = 15
    if hasattr(scene.eevee, "taa_render_samples"):
        scene.eevee.taa_render_samples = samples
    if hasattr(scene.eevee, "use_taa_reprojection"):
        scene.eevee.use_taa_reprojection = False
    scene.render.use_motion_blur = False

    # Bind scaled action on every character armature in the scene (skipping Evoker prop armature)
    bound_info = []
    frame_counts = []
    src_spans = []
    for obj in bpy.data.objects:
        if obj.type != "ARMATURE":
            continue
        act, n_frames, src_span = activate_scaled_action(obj, anim_substr, target_fps)
        if act is not None:
            slot_name = obj.animation_data.action_slot.name_display if (
                obj.animation_data and obj.animation_data.action_slot
            ) else "NONE"
            bound_info.append(f"{obj.name} -> {anim_substr} (slot={slot_name}, src_span={src_span:.1f}, out={n_frames})")
            frame_counts.append(n_frames)
            src_spans.append(src_span)

    if not frame_counts:
        raise RuntimeError(f"[{name}] No armature matched animation '{anim_substr}' in {blend_path}!")

    out_frames = max(frame_counts)
    print(f"\n=== [{name}] {blend_name} | {anim_substr} | {target_fps} FPS ({mode}) | {res_x}x{res_y} | {out_frames} frames ===", flush=True)
    for info in bound_info:
        print("  ", info, flush=True)

    scene.frame_start = 0
    scene.frame_end = out_frames - 1

    # Render frames 0 .. out_frames - 1 (seamlessly excludes duplicate wrap/handoff frame)
    for f in range(out_frames):
        scene.frame_set(f)
        scene.render.filepath = str(out_dir / f"frame_{f:04d}.png")
        bpy.ops.render.render(write_still=True)
        if (f + 1) % 50 == 0 or (f + 1) == out_frames:
            elapsed = time.time() - t0
            print(f"  [{name}] {f + 1}/{out_frames} ({elapsed:.1f}s)", flush=True)

    elapsed = time.time() - t0
    print(f"=== DONE [{name}] {out_frames} frames in {elapsed:.1f}s ({elapsed / max(1, out_frames) * 1000:.1f} ms/frame) ===", flush=True)
    return {
        "name": name,
        "group": group,
        "blend": blend_name,
        "animation": anim_substr,
        "fps": target_fps,
        "mode": mode,
        "frames": out_frames,
        "src_frames_30fps": round(max(src_spans), 2),
        "raw_width": res_x,
        "raw_height": res_y,
    }


def main():
    only = set(sys.argv[sys.argv.index("--") + 1:]) if "--" in sys.argv else None
    RAW_OUT_DIR.mkdir(parents=True, exist_ok=True)
    meta_path = RAW_OUT_DIR / "raw_meta.json"
    existing = {}
    if meta_path.exists():
        try:
            existing = json.loads(meta_path.read_text(encoding="utf-8"))
        except Exception:
            existing = {}

    t_all = time.time()
    for job in JOBS:
        res = run_job(job, only)
        if res is not None:
            existing[res["name"]] = res
            meta_path.write_text(json.dumps(existing, indent=2), encoding="utf-8")

    print(f"\nALL REQUESTED RENDERS FINISHED in {time.time() - t_all:.1f}s!", flush=True)


if __name__ == "__main__":
    main()
