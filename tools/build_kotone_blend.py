"""
Headless Blender script: assembles Kotone (Femc_Winter_School + Femc_Face + Femc_Hair),
wires up her decoded PNG textures, applies the P3R Camp/Pause Menu animations
(CampTopLoop active + CampTopStart / Combine_SatLoop saved as switchable Actions),
frames a P3R Camp camera, saves assets/kotone_3d/kotone_menu.blend, and renders a
quick preview PNG to verify everything looks clean.
"""
import math
from pathlib import Path
import bpy
import addon_utils

# 1. Start clean & enable Unreal PSK/PSA extension
bpy.ops.wm.read_factory_settings(use_empty=True)
addon_utils.enable("bl_ext.blender_org.io_scene_psk_psa")

ROOT = Path(r"c:\P3R linux port\assets\kotone_3d")
PSK_FEMC = ROOT / "psk" / "Xrd777" / "Characters" / "Player" / "FemC"
PSA_DIR = ROOT / "psk" / "Xrd777" / "Characters" / "Player" / "PC0001" / "AnmUI"
TEX_DIR = ROOT / "textures"
OUT_BLEND = ROOT / "kotone_menu.blend"
OUT_PREVIEW = ROOT / "kotone_preview.png"

SCALE = 0.01  # UE4 cm -> Blender meters (1.50m tall)

# 2. Import the 3 skeletal meshes (Body, Face, Hair)
parts = [
    ("Body", PSK_FEMC / "Femc_Winter_School.psk", TEX_DIR / "T_PCFEMC_C002_00_Col.png"),
    ("Face", PSK_FEMC / "Femc_Face.psk", TEX_DIR / "aheeheehee.png"),
    ("Hair", PSK_FEMC / "Femc_Hair.psk", TEX_DIR / "kotone_hair_col.png"),
]

armatures = []
meshes = []

for label, psk_path, tex_path in parts:
    before = set(bpy.data.objects)
    bpy.ops.psk.import_file(filepath=str(psk_path), scale=SCALE)
    added = [o for o in bpy.data.objects if o not in before]
    arm = next((o for o in added if o.type == "ARMATURE"), None)
    mesh = next((o for o in added if o.type == "MESH"), None)
    if arm:
        arm.name = f"Kotone_{label}_Armature"
        armatures.append(arm)
    if mesh:
        mesh.name = f"Kotone_{label}"
        meshes.append((label, mesh, tex_path))

# 3. Wire up PNG textures + proper P3R eyes, outlines (backface-culled), and face shading
img_cache = {}

def load_img(p: Path):
    key = str(p)
    if key not in img_cache and p.exists():
        img = bpy.data.images.load(key, check_existing=True)
        img_cache[key] = img
    return img_cache.get(key)

def make_tex_mat(mat, img, roughness=0.78, emission_strength=0.0):
    mat.use_nodes = True
    mat.use_backface_culling = False
    nt = mat.node_tree
    nt.nodes.clear()
    out = nt.nodes.new("ShaderNodeOutputMaterial")
    bsdf = nt.nodes.new("ShaderNodeBsdfPrincipled")
    bsdf.inputs["Roughness"].default_value = roughness
    if "Specular IOR Level" in bsdf.inputs:
        bsdf.inputs["Specular IOR Level"].default_value = 0.12
    nt.links.new(bsdf.outputs["BSDF"], out.inputs["Surface"])
    if img is not None:
        tex = nt.nodes.new("ShaderNodeTexImage")
        tex.image = img
        nt.links.new(tex.outputs["Color"], bsdf.inputs["Base Color"])
        if emission_strength > 0.0 and "Emission Color" in bsdf.inputs:
            nt.links.new(tex.outputs["Color"], bsdf.inputs["Emission Color"])
            bsdf.inputs["Emission Strength"].default_value = emission_strength

def make_outline_mat(mat, color=(0.06, 0.03, 0.05, 1.0)):
    mat.use_nodes = True
    mat.use_backface_culling = True
    nt = mat.node_tree
    nt.nodes.clear()
    out = nt.nodes.new("ShaderNodeOutputMaterial")
    em = nt.nodes.new("ShaderNodeEmission")
    em.inputs["Color"].default_value = color
    em.inputs["Strength"].default_value = 1.0
    nt.links.new(em.outputs["Emission"], out.inputs["Surface"])

def make_transparent_mat(mat):
    mat.use_nodes = True
    mat.use_backface_culling = True
    nt = mat.node_tree
    nt.nodes.clear()
    out = nt.nodes.new("ShaderNodeOutputMaterial")
    tr = nt.nodes.new("ShaderNodeBsdfTransparent")
    nt.links.new(tr.outputs["BSDF"], out.inputs["Surface"])

eye_img = load_img(TEX_DIR / "kotone_eye_col.png")

for label, mesh_obj, tex_path in meshes:
    img = load_img(tex_path)
    for slot_idx, orig_mat in enumerate(mesh_obj.data.materials):
        if orig_mat is None:
            continue
        # Make each mesh's material slot unique (io_scene_psk_psa shares 'material_0..N' names!)
        mat = orig_mat.copy()
        mat.name = f"Kotone_{label}_Mat_{slot_idx}"
        mesh_obj.data.materials[slot_idx] = mat
        if label == "Face":
            if slot_idx == 3:
                # Eyeballs / crimson irises!
                make_tex_mat(mat, eye_img, roughness=0.25, emission_strength=0.18)
            elif slot_idx == 4:
                # Inverted-hull outline shell (UV 0,0) -> backface-culled outline!
                make_outline_mat(mat, (0.08, 0.04, 0.05, 1.0))
            elif slot_idx == 1:
                # Eye specular / shadow helper -> clean transparent so it never darkens irises
                make_transparent_mat(mat)
            else:
                make_tex_mat(mat, img, roughness=0.82, emission_strength=0.08)
        elif label == "Hair":
            if slot_idx == 3:
                # Hair inverted-hull outline
                make_outline_mat(mat, (0.07, 0.03, 0.03, 1.0))
            elif slot_idx == 2:
                # Hair-on-face shadow helper (MI_CH_00_MsTr) -> transparent
                make_transparent_mat(mat)
            else:
                make_tex_mat(mat, img, roughness=0.65, emission_strength=0.05)
        elif label == "Body":
            if slot_idx in (5, 6, 8, 11):
                # Body inverted-hull outline slots
                make_outline_mat(mat, (0.04, 0.03, 0.05, 1.0))
            else:
                make_tex_mat(mat, img, roughness=0.75, emission_strength=0.04)

# 4. Import Camp/Menu PSA animations onto each armature so Body, Face, and Hair move in lockstep
psa_files = [
    PSA_DIR / "A_PC0001_UIA0002_BASE_CampTopLoop.psa",
    PSA_DIR / "A_PC0001_UIA0001_BASE_CampTopStart.psa",
    PSA_DIR / "A_PC0001_UIA0011_BASE_Combine_SatLoop.psa",
]

loop_action_range = (1, 120)

for arm in armatures:
    bpy.ops.object.select_all(action="DESELECT")
    arm.select_set(True)
    bpy.context.view_layer.objects.active = arm
    active_loop_action = None
    for psa_path in psa_files:
        if not psa_path.exists():
            continue
        before_actions = set(bpy.data.actions)
        bpy.ops.psa.import_all(
            filepath=str(psa_path),
            should_use_fake_user=True,
            should_stash=False,
            should_write_scale_keys=False,
        )
        new_actions = [a for a in bpy.data.actions if a not in before_actions]
        for act in new_actions:
            act.name = f"{arm.name}_{psa_path.stem}"
            if "CampTopLoop" in psa_path.stem:
                active_loop_action = act
                loop_action_range = (int(act.frame_range[0]), int(act.frame_range[1]))
    if active_loop_action:
        if not arm.animation_data:
            arm.animation_data_create()
        arm.animation_data.action = active_loop_action
        if hasattr(active_loop_action, "slots") and len(active_loop_action.slots) > 0:
            arm.animation_data.action_slot = active_loop_action.slots[0]

# Hide armatures in viewport/render? Keep selectable in viewport, hide bone clutter slightly
for arm in armatures:
    arm.show_in_front = False

# 5. Scene frame range & camera + P3R Camp-style lighting
scene = bpy.context.scene
scene.render.fps = 30
scene.frame_start = max(1, loop_action_range[0])
scene.frame_end = max(2, loop_action_range[1])
scene.frame_set(scene.frame_start + 15)
bpy.context.view_layer.update()

# Compute Kotone's world bounding box at current animated frame to aim camera accurately
min_v = [1e9, 1e9, 1e9]
max_v = [-1e9, -1e9, -1e9]
depsgraph = bpy.context.evaluated_depsgraph_get()
for _label, mesh_obj, _tp in meshes:
    eval_obj = mesh_obj.evaluated_get(depsgraph)
    mesh_eval = eval_obj.to_mesh()
    for v in mesh_eval.vertices:
        wv = eval_obj.matrix_world @ v.co
        for i in range(3):
            min_v[i] = min(min_v[i], wv[i])
            max_v[i] = max(max_v[i], wv[i])
    eval_obj.to_mesh_clear()

cx = (min_v[0] + max_v[0]) * 0.5
cy = (min_v[1] + max_v[1]) * 0.5
cz = (min_v[2] + max_v[2]) * 0.5
height = max(0.5, max_v[2] - min_v[2])
print(f"Animated Kotone bbox: min={[round(x,2) for x in min_v]} max={[round(x,2) for x in max_v]} center=({cx:.2f},{cy:.2f},{cz:.2f}) h={height:.2f}")

# Camera facing Kotone's front (UE4 PSK front is typically +X or -Y; place at slight 3/4 angle)
cam_data = bpy.data.cameras.new("CampCamera")
cam_data.lens = 50.0
cam_obj = bpy.data.objects.new("CampCamera", cam_data)
scene.collection.objects.link(cam_obj)
scene.camera = cam_obj

from mathutils import Vector
target = Vector((cx, cy, cz + height * 0.08))
cam_pos = Vector((cx + height * 1.15, cy - height * 1.15, cz + height * 0.12))
cam_obj.location = cam_pos
direction = target - cam_pos
cam_obj.rotation_euler = direction.to_track_quat("-Z", "Y").to_euler()

# P3R Kotone pink-tinted rim + soft key light
def add_light(name, ltype, energy, color, loc, rot_target):
    ld = bpy.data.lights.new(name, type=ltype)
    ld.energy = energy
    ld.color = color
    if ltype == "AREA":
        ld.size = 2.0
    lo = bpy.data.objects.new(name, ld)
    scene.collection.objects.link(lo)
    lo.location = loc
    lo.rotation_euler = (Vector(rot_target) - Vector(loc)).to_track_quat("-Z", "Y").to_euler()

add_light("KeyLight", "AREA", 180.0, (1.0, 0.96, 0.98), (cx + 1.8, cy - 2.0, cz + 1.4), target)
add_light("PinkRimLight", "AREA", 240.0, (1.0, 0.36, 0.62), (cx - 1.6, cy + 1.8, cz + 1.2), target)
add_light("FillLight", "AREA", 70.0, (0.85, 0.90, 1.0), (cx - 1.5, cy - 1.5, cz + 0.4), target)

# Dark P3R underwater-pink world background (transparent in render!)
world = bpy.data.worlds.new("KotoneWorld")
scene.world = world
world.use_nodes = True
bg = world.node_tree.nodes.get("Background")
if bg:
    bg.inputs[0].default_value = (0.04, 0.02, 0.05, 1.0)
    bg.inputs[1].default_value = 0.35

# Pack textures into .blend so it's 100% self-contained
bpy.ops.file.pack_all()
bpy.ops.wm.save_as_mainfile(filepath=str(OUT_BLEND))
print(f"Saved {OUT_BLEND}")

# Render a quick preview PNG (transparent background, EEVEE)
scene.render.engine = "BLENDER_EEVEE"
scene.render.resolution_x = 720
scene.render.resolution_y = 960
scene.render.film_transparent = True
scene.render.image_settings.file_format = "PNG"
scene.render.filepath = str(OUT_PREVIEW)
bpy.ops.render.render(write_still=True)
print(f"Rendered preview {OUT_PREVIEW}")

# Also render a quick face close-up check
face_obj = bpy.data.objects.get("Kotone_Face")
if face_obj:
    f_eval = face_obj.evaluated_get(depsgraph)
    fm = f_eval.to_mesh()
    fmin = Vector((1e9, 1e9, 1e9))
    fmax = Vector((-1e9, -1e9, -1e9))
    for v in fm.vertices:
        wv = f_eval.matrix_world @ v.co
        fmin.x = min(fmin.x, wv.x); fmin.y = min(fmin.y, wv.y); fmin.z = min(fmin.z, wv.z)
        fmax.x = max(fmax.x, wv.x); fmax.y = max(fmax.y, wv.y); fmax.z = max(fmax.z, wv.z)
    f_eval.to_mesh_clear()
    fc = (fmin + fmax) * 0.5
    cam_obj.location = fc + Vector((0.08, -0.42, -0.05))
    cam_obj.rotation_euler = (fc - cam_obj.location).to_track_quat("-Z", "Y").to_euler()
    scene.render.resolution_x = 512
    scene.render.resolution_y = 512
    scene.render.filepath = str(ROOT / "kotone_face_preview.png")
    bpy.ops.render.render(write_still=True)
    print("Rendered face preview")
