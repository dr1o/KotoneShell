"""
Builds a clean, animator-ready Persona Q2 Chibi Kotone .blend:
  assets/kotone_3d/scenes/kotone_pq2_animator.blend
(Leaves Downloads/PQ2 Kotone/Ladida.blend untouched!)

Features:
  - Uses higher-res 512x512 ev013_t01.png texture (packed!)
  - Crisp PQ2 anime cel-shading + bright unlit eyes/mouth + thin dark chibi ink outline
  - Clean 1-click keyframeable Custom Properties on PQ2_Kotone_Armature:
      Eye_Expression   (0..7: 0=Normal, 1=Fierce, 2=Closed - -, 3=Worried, 4=Glance, 5=Shocked, 6=Happy ^ ^, 7=Sparkly)
      Mouth_Expression (0..5: 0=Smile, 1=Singing O, 2=Calm, 3=Serious, 4=Big Grin, 5=Tiny o)
  - 41 bones organized into 2 Bone Collections:
      01_Main_Body      (VISIBLE: ~19 color-coded Stick bones, Left=Blue, Right=Red, Center=Yellow)
      02_Helpers_Hidden (HIDDEN: effect/weapon/nub/root helper bones)
  - Preserves existing 72-frame root_bone_idAction!
  - Renders side-by-side verification preview (Normal vs Happy ^ ^ + Grin).
"""
import math
import shutil
from pathlib import Path
import bpy
from mathutils import Vector

SRC_BLEND = Path(r"C:\Users\drio6\Downloads\PQ2 Kotone\Ladida.blend")
SRC_TEX = Path(r"C:\Users\drio6\Downloads\PQ2 Kotone\ev013_t01.png")
PQ2_DIR = Path(r"c:\P3R linux port\assets\kotone_3d\pq2_kotone")
OUT_BLEND = Path(r"c:\P3R linux port\assets\kotone_3d\scenes\kotone_pq2_animator.blend")
PREV_PNG = Path(r"c:\P3R linux port\assets\kotone_3d\scenes\previews\preview_pq2_kotone.png")
PREV_VIBE = Path(r"c:\P3R linux port\assets\kotone_3d\scenes\previews\preview_pq2_kotone_vibing.png")

PQ2_DIR.mkdir(parents=True, exist_ok=True)
PREV_PNG.parent.mkdir(parents=True, exist_ok=True)
shutil.copy2(SRC_TEX, PQ2_DIR / "ev013_t01.png")

CORE_BONES = {
    "Bip01_Pelvis", "Bip01_Spine", "Bip01_Spine1", "Bip01_Neck", "Bip01_Head",
    "Bip01_L_Clavicle", "Bip01_L_UpperArm", "Bip01_L_Forearm", "Bip01_L_Hand",
    "Bip01_R_Clavicle", "Bip01_R_UpperArm", "Bip01_R_Forearm", "Bip01_R_Hand",
    "Bip01_L_Thigh", "Bip01_L_Calf", "Bip01_L_Foot", "Bip01_L_Toe0",
    "Bip01_R_Thigh", "Bip01_R_Calf", "Bip01_R_Foot", "Bip01_R_Toe0",
    "b_acce01",
}


def add_driver(mapping_node, index: int, arm_obj, prop_name: str, expr: str):
    drv = mapping_node.inputs["Location"].driver_add("default_value", index).driver
    drv.type = "SCRIPTED"
    v = drv.variables.new()
    v.name = "val"
    v.type = "SINGLE_PROP"
    t = v.targets[0]
    t.id_type = "OBJECT"
    t.id = arm_obj
    t.data_path = f'["{prop_name}"]'
    drv.expression = expr


def make_pq2_body_mat(mat, img):
    mat.use_nodes = True
    mat.use_backface_culling = False
    nt = mat.node_tree; nt.nodes.clear()
    out = nt.nodes.new("ShaderNodeOutputMaterial")
    diff = nt.nodes.new("ShaderNodeBsdfDiffuse")
    diff.inputs["Color"].default_value = (1.0, 1.0, 1.0, 1.0)
    s2rgb = nt.nodes.new("ShaderNodeShaderToRGB")
    nt.links.new(diff.outputs["BSDF"], s2rgb.inputs["Shader"])

    ramp = nt.nodes.new("ShaderNodeValToRGB")
    ramp.color_ramp.elements[0].position = 0.22; ramp.color_ramp.elements[0].color = (0.0, 0.0, 0.0, 1.0)
    ramp.color_ramp.elements[1].position = 0.32; ramp.color_ramp.elements[1].color = (1.0, 1.0, 1.0, 1.0)
    nt.links.new(s2rgb.outputs["Color"], ramp.inputs["Fac"])

    tex = nt.nodes.new("ShaderNodeTexImage"); tex.image = img
    sh = nt.nodes.new("ShaderNodeMix"); sh.data_type = "RGBA"; sh.blend_type = "MULTIPLY"
    sh.inputs[0].default_value = 1.0; sh.inputs[7].default_value = (0.80, 0.72, 0.74, 1.0)
    nt.links.new(tex.outputs["Color"], sh.inputs[6])

    mix = nt.nodes.new("ShaderNodeMix"); mix.data_type = "RGBA"
    nt.links.new(ramp.outputs["Color"], mix.inputs[0])
    nt.links.new(sh.outputs[2], mix.inputs[6])
    nt.links.new(tex.outputs["Color"], mix.inputs[7])

    em = nt.nodes.new("ShaderNodeEmission"); em.inputs["Strength"].default_value = 1.02
    nt.links.new(mix.outputs[2], em.inputs["Color"])
    nt.links.new(em.outputs["Emission"], out.inputs["Surface"])


def make_pq2_atlas_mat(mat, img, arm_obj, prop_name: str, du_step: float, dv_step: float):
    mat.use_nodes = True
    mat.use_backface_culling = False
    nt = mat.node_tree; nt.nodes.clear()
    out = nt.nodes.new("ShaderNodeOutputMaterial")
    tc = nt.nodes.new("ShaderNodeTexCoord")
    mp = nt.nodes.new("ShaderNodeMapping")
    tex = nt.nodes.new("ShaderNodeTexImage"); tex.image = img
    em = nt.nodes.new("ShaderNodeEmission"); em.inputs["Strength"].default_value = 1.02

    nt.links.new(tc.outputs["UV"], mp.inputs["Vector"])
    nt.links.new(mp.outputs["Vector"], tex.inputs["Vector"])
    nt.links.new(tex.outputs["Color"], em.inputs["Color"])
    nt.links.new(em.outputs["Emission"], out.inputs["Surface"])

    add_driver(mp, 0, arm_obj, prop_name, f"(int(val) % 2) * {du_step}")
    add_driver(mp, 1, arm_obj, prop_name, f"-(int(val) // 2) * {dv_step}")


def make_ink_mat():
    m = bpy.data.materials.new("PQ2_Ink_Outline")
    m.use_nodes = True
    m.use_backface_culling = True
    if hasattr(m, "use_backface_culling_shadow"):
        m.use_backface_culling_shadow = True
    nt = m.node_tree; nt.nodes.clear()
    out = nt.nodes.new("ShaderNodeOutputMaterial")
    em = nt.nodes.new("ShaderNodeEmission")
    em.inputs["Color"].default_value = (0.045, 0.022, 0.024, 1.0)
    em.inputs["Strength"].default_value = 1.0
    nt.links.new(em.outputs["Emission"], out.inputs["Surface"])
    return m


def main():
    bpy.ops.wm.open_mainfile(filepath=str(SRC_BLEND))
    scene = bpy.context.scene
    scene.view_settings.view_transform = "Standard"
    scene.view_settings.look = "None"
    scene.render.engine = "BLENDER_EEVEE"
    scene.render.resolution_x = 1080
    scene.render.resolution_y = 1080
    scene.render.film_transparent = False

    # Remove stray default Cube if present
    cube = bpy.data.objects.get("Cube")
    if cube:
        bpy.data.objects.remove(cube, do_unlink=True)

    # Neutral studio world
    world = bpy.data.worlds.new("PQ2StudioWorld")
    scene.world = world
    world.use_nodes = True
    wnt = world.node_tree; wnt.nodes.clear()
    wout = wnt.nodes.new("ShaderNodeOutputWorld")
    wbg = wnt.nodes.new("ShaderNodeBackground")
    wbg.inputs["Color"].default_value = (0.16, 0.14, 0.20, 1.0)
    wbg.inputs["Strength"].default_value = 0.75
    wnt.links.new(wbg.outputs["Background"], wout.inputs["Surface"])

    arm = next(o for o in bpy.data.objects if o.type == "ARMATURE")
    arm.name = "PQ2_Kotone_Armature"
    arm.data.display_type = "STICK"
    arm.show_in_front = True

    # Add keyframeable Custom Properties on PQ2_Kotone_Armature (0..7 eyes, 0..5 mouth!)
    arm["Eye_Expression"] = 0
    ui_e = arm.id_properties_ui("Eye_Expression")
    ui_e.update(min=0, max=7, soft_min=0, soft_max=7, description="0=Normal, 1=Fierce, 2=Closed(- -), 3=Worried, 4=Glance, 5=Shocked, 6=Happy(^ ^), 7=Sparkly")

    arm["Mouth_Expression"] = 0
    ui_m = arm.id_properties_ui("Mouth_Expression")
    ui_m.update(min=0, max=5, soft_min=0, soft_max=5, description="0=Smile, 1=Singing(O), 2=Calm, 3=Serious, 4=Big Grin, 5=Tiny(o)")

    # Load higher-res 512x512 ev013_t01.png
    img = bpy.data.images.load(str(PQ2_DIR / "ev013_t01.png"), check_existing=True)

    body_mat = bpy.data.materials.get("body_mat") or bpy.data.materials.new("body_mat")
    eye_mat = bpy.data.materials.get("eye_mat") or bpy.data.materials.new("eye_mat")
    mouth_mat = bpy.data.materials.get("mouth_mat") or bpy.data.materials.new("mouth_mat")
    ink_mat = make_ink_mat()

    make_pq2_body_mat(body_mat, img)
    make_pq2_atlas_mat(eye_mat, img, arm, "Eye_Expression", 0.25, 0.125)
    make_pq2_atlas_mat(mouth_mat, img, arm, "Mouth_Expression", 0.125, 0.0625)

    # Fix _0_0 (body accessory that mistakenly shared eye_mat) -> body_mat!
    m0 = bpy.data.objects.get("_0_0")
    if m0 and m0.type == "MESH":
        m0.data.materials[0] = body_mat

    # Add thin chibi ink outline to body meshes (NOT eyes or mouth!)
    for o in [ob for ob in bpy.data.objects if ob.type == "MESH"]:
        if o.name in ("_1_0", "_4_0", "_5_0"):
            if len(o.data.materials) < 2:
                o.data.materials.append(ink_mat)
            else:
                o.data.materials[1] = ink_mat
            mod = o.modifiers.new("PQ2_InkOutline", "SOLIDIFY")
            mod.thickness = 0.008  # chibi scale check below!
            mod.offset = 1.0
            mod.use_flip_normals = True
            mod.material_offset = 1
            mod.use_rim = False

    # Organize 41 bones into 2 clean Bone Collections + color-code
    bcolls = arm.data.collections
    while len(bcolls) > 0:
        bcolls.remove(bcolls[0])
    c_main = bcolls.new("01_Main_Body"); c_main.is_visible = True
    c_help = bcolls.new("02_Helpers_Hidden"); c_help.is_visible = False

    for b in arm.data.bones:
        if b.name in CORE_BONES:
            c_main.assign(b)
        else:
            c_help.assign(b)

    for pb in arm.pose.bones:
        if "_L_" in pb.name:
            pb.color.palette = "THEME04"  # Blue
        elif "_R_" in pb.name:
            pb.color.palette = "THEME01"  # Red
        else:
            pb.color.palette = "THEME09"  # Yellow

    # Compute exact world bbox to calibrate ink outline thickness & PreviewCam!
    scene.frame_set(1)
    bpy.context.view_layer.update()
    pts = []
    for o in [ob for ob in bpy.data.objects if ob.type == "MESH"]:
        for c in o.bound_box:
            pts.append(o.matrix_world @ Vector(c))
    zmin = min(p.z for p in pts); zmax = max(p.z for p in pts)
    h = max(0.05, zmax - zmin)
    cx = sum(p.x for p in pts) / len(pts)
    cy = sum(p.y for p in pts) / len(pts)
    cz = (zmin + zmax) * 0.50
    print(f"PQ2 Kotone bbox: h={h:.3f}, center=({cx:.3f}, {cy:.3f}, {cz:.3f})")

    # Calibrate ink thickness to 0.35% of character height so it's always crisp regardless of unit scale!
    for o in [ob for ob in bpy.data.objects if ob.type == "MESH"]:
        mod = o.modifiers.get("PQ2_InkOutline")
        if mod:
            mod.thickness = h * 0.0045

    # Remove old lights/cams and add clean KeyLight + PreviewCam
    for o in list(bpy.data.objects):
        if o.type in ("LIGHT", "CAMERA"):
            bpy.data.objects.remove(o, do_unlink=True)

    ld = bpy.data.lights.new("KeyLight", type="SUN")
    ld.energy = 3.0; ld.color = (1.0, 0.98, 0.96)
    lo = bpy.data.objects.new("KeyLight", ld)
    scene.collection.objects.link(lo)
    lo.rotation_euler = (math.radians(38), math.radians(-14), math.radians(28))

    cd = bpy.data.cameras.new("PreviewCam")
    cd.lens = 65.0
    co = bpy.data.objects.new("PreviewCam", cd)
    scene.collection.objects.link(co)
    co.location = Vector((cx - h * 0.35, cy - h * 2.15, cz + h * 0.06))
    co.rotation_euler = (Vector((cx, cy, cz)) - co.location).to_track_quat("-Z", "Y").to_euler()
    scene.camera = co

    bpy.ops.file.pack_all()

    bpy.ops.object.select_all(action="DESELECT")
    arm.select_set(True)
    bpy.context.view_layer.objects.active = arm

    bpy.ops.wm.save_as_mainfile(filepath=str(OUT_BLEND))

    # Render Preview 1: Normal (Eye=0, Mouth=0)
    scene.render.filepath = str(PREV_PNG)
    bpy.ops.render.render(write_still=True)

    # Render Preview 2: Vibing! (Eye=6 Happy ^ ^, Mouth=4 Big Grin)
    arm["Eye_Expression"] = 6
    arm["Mouth_Expression"] = 4
    arm.update_tag()
    bpy.context.view_layer.update()
    scene.render.filepath = str(PREV_VIBE)
    bpy.ops.render.render(write_still=True)

    print("DONE! Saved:", OUT_BLEND)


if __name__ == "__main__":
    main()
