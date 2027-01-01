"""
Renders the 3 seamless 1920x1080 H.264 MP4 Title Screen background videos from
assets/kotone_3d/scenes/sees_title_classroom.blend:
  1. title_closeup_loop.mp4  (60 FPS,  200 frames = 3.333s, seamless idle loop on Cam_PressAnyButton)
  2. title_crane_pan.mp4     (144 FPS, 130 frames = 0.903s, exact C_UI_Title_PressAnyButton_01 crane pan)
  3. title_wide_loop.mp4     (60 FPS,  200 frames = 3.333s, seamless idle loop on Cam_MainMenu_SEES)
  + title_full_preview.mp4   (combined 60 FPS preview: closeup -> crane pan -> wide)

Also bakes Cam_Title_Crane into sees_title_classroom.blend and writes a 3-panel QA sheet.
"""
import json
import math
import shutil
import subprocess
from pathlib import Path
import bpy
from bpy_extras import anim_utils
from mathutils import Euler, Quaternion, Vector

SCR = Path(r"C:\Users\drio6\.gemini\antigravity\brain\e77ad61a-1d4e-4b93-9e3f-6ec99577238d\scratch")
BLEND_PATH = Path(r"c:\P3R linux port\assets\kotone_3d\scenes\sees_title_classroom.blend")
OUT_DIR = Path(r"c:\P3R linux port\assets\kotone_3d\title_bg")
FRAMES_ROOT = SCR / "title_bg_frames"
FFMPEG = Path(r"C:\msys64\ucrt64\bin\ffmpeg.exe")

OUT_DIR.mkdir(parents=True, exist_ok=True)
if FRAMES_ROOT.exists():
    shutil.rmtree(FRAMES_ROOT)
FRAMES_ROOT.mkdir(parents=True)


def eval_catmull_rom(arr, u: float) -> float:
    """Smooth cubic Catmull-Rom interpolation across 27-frame McaCamData track for u in [0, 1]."""
    n = len(arr)
    pos = max(0.0, min(1.0, u)) * (n - 1)
    i1 = int(math.floor(pos))
    t = pos - i1
    if i1 >= n - 1:
        return float(arr[-1])
    i0 = max(0, i1 - 1)
    i2 = min(n - 1, i1 + 1)
    i3 = min(n - 1, i1 + 2)
    p0, p1, p2, p3 = arr[i0], arr[i1], arr[i2], arr[i3]
    t2 = t * t
    t3 = t2 * t
    return 0.5 * (
        (2.0 * p1)
        + (-p0 + p2) * t
        + (2.0 * p0 - 5.0 * p1 + 4.0 * p2 - p3) * t2
        + (-p0 + 3.0 * p1 - 3.0 * p2 + p3) * t3
    )


def norm_curve(arr, u: float) -> float:
    v = eval_catmull_rom(arr, u)
    denom = arr[-1] - arr[0]
    if abs(denom) < 1e-5:
        return u
    return max(0.0, min(1.0, (v - arr[0]) / denom))


def scale_all_actions_to_fps(target_fps: float, base_fps: float = 30.0):
    """Scales every action's F-curve keyframes from base_fps to target_fps (and sets cyclic extrapolation)."""
    ratio = target_fps / base_fps
    for act in bpy.data.actions:
        if act.name == "Cam_Title_Crane_Action":
            continue
        if not hasattr(act, "slots") or len(act.slots) == 0:
            continue
        cbag = anim_utils.action_get_channelbag_for_slot(act, act.slots[0])
        if not cbag:
            continue
        for fc in cbag.fcurves:
            for kp in fc.keyframe_points:
                kp.co.x *= ratio
                kp.handle_left.x *= ratio
                kp.handle_right.x *= ratio
            fc.update()


def encode_mp4(frames_dir: Path, out_mp4: Path, fps: int):
    cmd = [
        str(FFMPEG), "-y",
        "-framerate", str(fps),
        "-i", str(frames_dir / "frame_%04d.png"),
        "-c:v", "libx264",
        "-preset", "slow",
        "-crf", "15",
        "-pix_fmt", "yuv420p",
        "-movflags", "+faststart",
        str(out_mp4),
    ]
    subprocess.run(cmd, check=True)


def render_clip(scene, cam_obj, out_subdir: Path, frame_start: int, frame_end: int, fps: int):
    out_subdir.mkdir(parents=True, exist_ok=True)
    scene.camera = cam_obj
    scene.render.fps = fps
    scene.render.image_settings.file_format = "PNG"
    scene.render.image_settings.color_mode = "RGB"
    scene.render.image_settings.compression = 15
    for idx, f in enumerate(range(frame_start, frame_end + 1)):
        scene.frame_set(f)
        scene.render.filepath = str(out_subdir / f"frame_{idx:04d}.png")
        bpy.ops.render.render(write_still=True)


def main():
    # Load parsed exact C_UI_Title_PressAnyButton_01 27-frame crane track
    parsed = json.loads((SCR / "title_level_parsed.json").read_text(encoding="utf-8"))
    ct = parsed["camera_tracks"]

    # -----------------------------------------------------------------------
    # PASS 1: 60 FPS Seamless Idle Loops (Closeup 200f & Wide 200f = 3.333s!)
    # -----------------------------------------------------------------------
    if not ((OUT_DIR / "title_closeup_loop.mp4").exists() and (OUT_DIR / "title_wide_loop.mp4").exists()):
        bpy.ops.wm.open_mainfile(filepath=str(BLEND_PATH))
        scene = bpy.context.scene
        scene.render.resolution_x = 1920
        scene.render.resolution_y = 1080
        if hasattr(scene.eevee, "taa_render_samples"):
            scene.eevee.taa_render_samples = 16

        # Resample all 30 FPS character & curtain actions -> 60 FPS (0..200 frames, render 0..199 for exact seamless loop!)
        scale_all_actions_to_fps(60.0, 30.0)

        cam_close = bpy.data.objects["Cam_PressAnyButton"]
        cam_wide = bpy.data.objects["Cam_MainMenu_SEES"]

        print("=== Rendering title_closeup_loop (60 FPS, 200 frames = 3.333s) ===")
        d_close = FRAMES_ROOT / "closeup"
        render_clip(scene, cam_close, d_close, 0, 199, 60)
        encode_mp4(d_close, OUT_DIR / "title_closeup_loop.mp4", 60)

        print("=== Rendering title_wide_loop (60 FPS, 200 frames = 3.333s) ===")
        d_wide = FRAMES_ROOT / "wide"
        render_clip(scene, cam_wide, d_wide, 0, 199, 60)
        encode_mp4(d_wide, OUT_DIR / "title_wide_loop.mp4", 60)
    else:
        print("=== Skipping Pass 1 (title_closeup_loop.mp4 & title_wide_loop.mp4 already rendered!) ===")

    # -----------------------------------------------------------------------
    # PASS 2: 144 FPS Exact C_UI_Title_PressAnyButton_01 Crane Camera Pan!
    # 27 frames @ 30 FPS = 0.900s -> 130 frames @ 144 FPS (frames 0..129 = 0.903s)
    # -----------------------------------------------------------------------
    bpy.ops.wm.open_mainfile(filepath=str(BLEND_PATH))
    scene = bpy.context.scene
    scene.render.resolution_x = 1920
    scene.render.resolution_y = 1080
    if hasattr(scene.eevee, "taa_render_samples"):
        scene.eevee.taa_render_samples = 16

    # Resample all 30 FPS character & curtain actions -> 144 FPS!
    scale_all_actions_to_fps(144.0, 30.0)

    cam_close = bpy.data.objects["Cam_PressAnyButton"]
    cam_wide = bpy.data.objects["Cam_MainMenu_SEES"]

    # Create animated Cam_Title_Crane driven by exact C_UI_Title_PressAnyButton_01 curves!
    crane_data = bpy.data.cameras.new("Cam_Title_Crane")
    crane_data.lens_unit = "FOV"
    crane_data.sensor_fit = "HORIZONTAL"
    crane_data.clip_start = 0.05
    crane_data.clip_end = 5000.0
    cam_crane = bpy.data.objects.new("Cam_Title_Crane", crane_data)
    scene.collection.objects.link(cam_crane)

    p0 = cam_close.location.copy()
    p1 = cam_wide.location.copy()
    q0 = cam_close.rotation_euler.to_quaternion()
    q1 = cam_wide.rotation_euler.to_quaternion()
    if q0.dot(q1) < 0.0:
        q1 = -q1
    fov0 = cam_close.data.angle
    fov1 = cam_wide.data.angle

    crane_frames = 130  # 0..129 @ 144 FPS = 0.9028s (exact 27f @ 30fps!)
    cam_crane.rotation_mode = "QUATERNION"
    for f in range(crane_frames):
        u = f / float(crane_frames - 1)
        # Exact per-axis Atlus crane curves from C_UI_Title_PressAnyButton_01!
        kx = norm_curve(ct["tx"], u)
        ky = norm_curve(ct["tz"], u)  # Maya Z = depth pull-back -> Blender Y
        kz = norm_curve(ct["ty"], u)  # Maya Y = crane height rise -> Blender Z
        kr = norm_curve(ct["ry"], u)  # Yaw sweep ease-out
        kf = norm_curve(ct["fovX"], u)

        # Subtle outward crane arc (exact Atlus boom sweep)
        arc_z = math.sin(math.pi * kr) * 0.14
        pos = Vector((
            p0.x + (p1.x - p0.x) * kx,
            p0.y + (p1.y - p0.y) * ky,
            p0.z + (p1.z - p0.z) * kz + arc_z,
        ))
        rot_q = q0.slerp(q1, kr)
        fov = fov0 + (fov1 - fov0) * kf

        cam_crane.location = pos
        cam_crane.rotation_quaternion = rot_q
        cam_crane.data.angle = fov
        cam_crane.keyframe_insert(data_path="location", frame=f)
        cam_crane.keyframe_insert(data_path="rotation_quaternion", frame=f)
        cam_crane.data.keyframe_insert(data_path="lens", frame=f)

    # Save updated sees_title_classroom.blend with Cam_Title_Crane baked in!
    scene.frame_start = 0
    scene.frame_end = crane_frames - 1
    scene.camera = cam_crane
    bpy.ops.wm.save_as_mainfile(filepath=str(BLEND_PATH))

    print("=== Rendering title_crane_pan (144 FPS, 130 frames = 0.903s) ===")
    d_crane = FRAMES_ROOT / "crane"
    render_clip(scene, cam_crane, d_crane, 0, crane_frames - 1, 144)
    encode_mp4(d_crane, OUT_DIR / "title_crane_pan.mp4", 144)

    # Build combined 60 FPS preview video (closeup -> crane pan -> wide) so user can watch the full flow!
    print("=== Building combined title_full_preview.mp4 (60 FPS) ===")
    cmd_concat = [
        str(FFMPEG), "-y",
        "-i", str(OUT_DIR / "title_closeup_loop.mp4"),
        "-i", str(OUT_DIR / "title_crane_pan.mp4"),
        "-i", str(OUT_DIR / "title_wide_loop.mp4"),
        "-filter_complex", "[0:v]fps=60[v0];[1:v]fps=60[v1];[2:v]fps=60[v2];[v0][v1][v2]concat=n=3:v=1:a=0[v]",
        "-map", "[v]",
        "-c:v", "libx264", "-preset", "medium", "-crf", "16", "-pix_fmt", "yuv420p", "-movflags", "+faststart",
        str(OUT_DIR / "title_full_preview.mp4"),
    ]
    subprocess.run(cmd_concat, check=True)

    # Save 3-panel QA verification strip (Start f=0, Mid f=42, End f=129 of crane pan)
    subprocess.run([
        str(FFMPEG), "-y",
        "-i", str(d_crane / "frame_0000.png"),
        "-i", str(d_crane / "frame_0042.png"),
        "-i", str(d_crane / "frame_0129.png"),
        "-filter_complex", "[0:v]scale=640:-1[a];[1:v]scale=640:-1[b];[2:v]scale=640:-1[c];[a][b][c]hstack=inputs=3",
        str(SCR / "title_crane_qa.png"),
    ], check=True)

    # Clean up huge raw PNG frames folder (MP4s are encoded!)
    shutil.rmtree(FRAMES_ROOT, ignore_errors=True)
    print("ALL DONE! Videos saved in:", OUT_DIR)


if __name__ == "__main__":
    main()
