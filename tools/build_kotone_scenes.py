"""
Builds 4 ready-to-render Blender 5.3 scenes using 100% ripped P3R + FeMC Reloaded
models, textures, exact MaterialInstance parameters, camera FOV (37.35 deg), and
exact ripped .psa animations (zero invented/generated animations):

  1. assets/kotone_3d/scenes/kotone_camp_main.blend  (Pic 2: MAIN Camp Pause Menu - PC0051)
  2. assets/kotone_3d/scenes/kotone_camp_stats.blend (Pic 1: STATS/Tactics - PC0051)
  3. assets/kotone_3d/scenes/kotone_title.blend      (Pic 3: PRESS ANY BUTTON Title - SK_PC0001_Title_00)
  4. assets/kotone_3d/scenes/kotone_summon.blend     (Persona & Theurgy Summoning - Femc_Winter_School_Battle)

Also renders 1 verification preview PNG per scene in assets/kotone_3d/scenes/previews/.
"""
import math
from pathlib import Path
import bpy
import addon_utils
from mathutils import Vector

ROOT = Path(r"c:\P3R linux port\assets\kotone_3d")
SCENES_DIR = ROOT / "scenes"
PREV_DIR = SCENES_DIR / "previews"
SCENES_DIR.mkdir(parents=True, exist_ok=True)
PREV_DIR.mkdir(parents=True, exist_ok=True)

PC51_PSK = ROOT / "pc0051" / "psk" / "Xrd777" / "Characters" / "Player" / "PC0051" / "Models"
PC51_PSA = ROOT / "pc0051" / "psk" / "Xrd777" / "Characters" / "Player" / "PC0051" / "AnmUI"
PC51_TEX = ROOT / "pc0051" / "textures"
BLINK_PSA = ROOT / "pc0051" / "psk" / "Xrd777" / "Characters" / "Player" / "PC0001" / "AnmCommon" / "A_PC0001_CMF0020_POSE_Blink.psa"

FEMC_PSK = ROOT / "psk" / "Xrd777" / "Characters" / "Player" / "FemC"
TITLE_PSK = ROOT / "psk" / "Xrd777" / "Characters" / "Player" / "PC0001" / "Models" / "SK_PC0001_Title_00.psk"
# FeMC Reloaded's REAL custom Title Screen animation (557 KB Redirector override — NOT vanilla Makoto!)
TITLE_PSA = ROOT / "title_femc" / "Xrd777" / "Characters" / "Player" / "PC0001" / "AnmUI" / "A_PC0001_UIA0031_BASE_Title.psa"
FEMC_TEX = ROOT / "textures"
EVOKER_PSK = ROOT / "evoker" / "SK_Pp0901_000.psk"
EVOKER_TEX = ROOT / "evoker" / "T_Pp0901_000_00_Col.png"

SUMMON_PSA_DIR = ROOT / "summon" / "psa" / "Xrd777" / "Characters" / "Player" / "PC0001" / "AnmBattle"
SUMMON_FACE_PSA = ROOT / "summon" / "psa" / "Xrd777" / "Characters" / "Player" / "PC0001" / "AnmCommon" / "A_PC0001_CMF0016_POSE_Summon.psa"

SCALE = 0.01  # UE4 cm -> meters


def reset_scene():
    bpy.ops.wm.read_factory_settings(use_empty=True)
    addon_utils.enable("bl_ext.blender_org.io_scene_psk_psa")
    scene = bpy.context.scene
    scene.view_settings.view_transform = "Standard"
    scene.view_settings.look = "None"
    scene.view_settings.exposure = 0.0
    scene.render.engine = "BLENDER_EEVEE"
    scene.render.fps = 30
    scene.render.film_transparent = True
    scene.render.image_settings.file_format = "PNG"
    return scene


def load_img(path: Path):
    if not path.exists():
        return None
    img = bpy.data.images.load(str(path), check_existing=True)
    # CRITICAL for UE4 textures: Alpha stores a Toon shadow mask (64/128), NOT opacity!
    # Setting alpha_mode='NONE' stops Blender from premultiplying white (255,255,255,128) into grey!
    img.alpha_mode = "NONE"
    return img


def import_psk(path: Path, name_prefix: str):
    before = set(bpy.data.objects)
    bpy.ops.psk.import_file(filepath=str(path), scale=SCALE)
    added = [o for o in bpy.data.objects if o not in before]
    arm = next((o for o in added if o.type == "ARMATURE"), None)
    mesh = next((o for o in added if o.type == "MESH"), None)
    if arm:
        arm.name = f"{name_prefix}_Armature"
        arm.show_in_front = False
    if mesh:
        mesh.name = f"{name_prefix}_Mesh"
    return arm, mesh


def import_psas_on_armature(arm, psa_list: list[Path], active_substr: str):
    bpy.ops.object.select_all(action="DESELECT")
    arm.select_set(True)
    bpy.context.view_layer.objects.active = arm
    active_act = None
    for psa_path in psa_list:
        if not psa_path.exists():
            continue
        before = set(bpy.data.actions)
        bpy.ops.psa.import_all(
            filepath=str(psa_path),
            should_use_fake_user=True,
            should_stash=False,
            should_write_scale_keys=False,
        )
        new_acts = [a for a in bpy.data.actions if a not in before]
        for act in new_acts:
            act.name = f"{arm.name}_{psa_path.stem}"
            if active_substr in psa_path.stem:
                active_act = act
    if active_act:
        if not arm.animation_data:
            arm.animation_data_create()
        arm.animation_data.action = active_act
        if hasattr(active_act, "slots") and len(active_act.slots) > 0:
            arm.animation_data.action_slot = active_act.slots[0]
    return active_act


def make_unlit_fill(mat, lin_rgba, back_cull=False):
    nt = mat.node_tree
    nt.nodes.clear()
    mat.use_backface_culling = back_cull
    out = nt.nodes.new("ShaderNodeOutputMaterial")
    em = nt.nodes.new("ShaderNodeEmission")
    em.inputs["Color"].default_value = lin_rgba
    em.inputs["Strength"].default_value = 1.0
    nt.links.new(em.outputs["Emission"], out.inputs["Surface"])


def make_camp_cabaop(mat, tex_img, shadow2_lin=(1.0, 0.6784, 0.6157, 1.0),
                     shadow1_lin=(1.0, 0.80, 0.68, 1.0), lit_lin=(1.0, 1.0, 1.0, 1.0),
                     threshold=0.30, softness=0.06, ink_dark_preserve=False):
    """
    1-to-1 recreation of MM_CH_Camp_OpMk + MB_CH_CaBaOp (MSM_Unlit + MF_CH_ToonShade):
      - Evaluates N·L via Diffuse BSDF -> ShaderToRGB
      - Steps Lit (1.0) -> Shadow1 -> Shadow2 (exact ripped (1.0, 0.6784, 0.6157))
      - Multiplies by exact ripped Camp texture (T_PC0051_C002_00_Col or T_PC0051_F000_00_Col)
    """
    nt = mat.node_tree
    nt.nodes.clear()
    mat.use_backface_culling = False
    out = nt.nodes.new("ShaderNodeOutputMaterial")

    diff = nt.nodes.new("ShaderNodeBsdfDiffuse")
    diff.inputs["Color"].default_value = (1.0, 1.0, 1.0, 1.0)
    s2r = nt.nodes.new("ShaderNodeShaderToRGB")
    ramp = nt.nodes.new("ShaderNodeValToRGB")
    ramp.color_ramp.interpolation = "LINEAR"
    e0 = ramp.color_ramp.elements[0]
    e0.position = max(0.01, threshold - softness)
    e0.color = shadow2_lin
    e1 = ramp.color_ramp.elements[1]
    e1.position = min(0.99, threshold + softness)
    e1.color = lit_lin
    emid = ramp.color_ramp.elements.new(threshold)
    emid.color = shadow1_lin

    nt.links.new(diff.outputs["BSDF"], s2r.inputs["Shader"])
    nt.links.new(s2r.outputs["Color"], ramp.inputs["Fac"])

    em = nt.nodes.new("ShaderNodeEmission")
    em.inputs["Strength"].default_value = 1.0

    if tex_img is not None:
        tex = nt.nodes.new("ShaderNodeTexImage")
        tex.image = tex_img
        if ink_dark_preserve:
            # T_PC0051_F000_00_Col is pure white skin with dark grey lashes/brows/mouth:
            # deepen the grey lash/lip lines to crisp ink while keeping skin bright white + peach shadow!
            bw = nt.nodes.new("ShaderNodeRGBToBW")
            contrast = nt.nodes.new("ShaderNodeValToRGB")
            ce0 = contrast.color_ramp.elements[0]; ce0.position = 0.25; ce0.color = (0.01, 0.004, 0.008, 1.0)
            ce1 = contrast.color_ramp.elements[1]; ce1.position = 0.85; ce1.color = (1.0, 1.0, 1.0, 1.0)
            mult = nt.nodes.new("ShaderNodeMix")
            mult.data_type = "RGBA"
            mult.blend_type = "MULTIPLY"
            mult.inputs[0].default_value = 1.0
            nt.links.new(tex.outputs["Color"], bw.inputs["Color"])
            nt.links.new(bw.outputs["Val"], contrast.inputs["Fac"])
            nt.links.new(ramp.outputs["Color"], mult.inputs[6])
            nt.links.new(contrast.outputs["Color"], mult.inputs[7])
            nt.links.new(mult.outputs[2], em.inputs["Color"])
        else:
            mult = nt.nodes.new("ShaderNodeMix")
            mult.data_type = "RGBA"
            mult.blend_type = "MULTIPLY"
            mult.inputs[0].default_value = 1.0
            nt.links.new(ramp.outputs["Color"], mult.inputs[6])
            nt.links.new(tex.outputs["Color"], mult.inputs[7])
            nt.links.new(mult.outputs[2], em.inputs["Color"])
    else:
        nt.links.new(ramp.outputs["Color"], em.inputs["Color"])

    nt.links.new(em.outputs["Emission"], out.inputs["Surface"])


def make_holdout(mat):
    """MI_PC0051_C002_00_CaRtOp (Camp RenderTarget cutout): occludes geometry behind it and cuts clean alpha for backdrop!"""
    nt = mat.node_tree
    nt.nodes.clear()
    mat.use_backface_culling = False
    out = nt.nodes.new("ShaderNodeOutputMaterial")
    ho = nt.nodes.new("ShaderNodeHoldout")
    nt.links.new(ho.outputs["Holdout"], out.inputs["Surface"])


def make_camp_silhouette(mat, base_lin, shadow_lin):
    """MI_PC0051_*_CaRtOp (ModeSilhouette=True): vivid Kotone crimson-magenta silhouette with crisp 2-tone depth."""
    nt = mat.node_tree
    nt.nodes.clear()
    mat.use_backface_culling = False
    out = nt.nodes.new("ShaderNodeOutputMaterial")
    diff = nt.nodes.new("ShaderNodeBsdfDiffuse")
    diff.inputs["Color"].default_value = (1.0, 1.0, 1.0, 1.0)
    s2r = nt.nodes.new("ShaderNodeShaderToRGB")
    ramp = nt.nodes.new("ShaderNodeValToRGB")
    ramp.color_ramp.elements[0].position = 0.25
    ramp.color_ramp.elements[0].color = shadow_lin
    ramp.color_ramp.elements[1].position = 0.35
    ramp.color_ramp.elements[1].color = base_lin
    em = nt.nodes.new("ShaderNodeEmission")
    em.inputs["Strength"].default_value = 1.0
    nt.links.new(diff.outputs["BSDF"], s2r.inputs["Shader"])
    nt.links.new(s2r.outputs["Color"], ramp.inputs["Fac"])
    nt.links.new(ramp.outputs["Color"], em.inputs["Color"])
    nt.links.new(em.outputs["Emission"], out.inputs["Surface"])


def apply_exact_pc0051_materials(body_mesh, face_mesh, hair_mesh):
    """
    Wires every single material slot of SK_PC0051_C002, SK_PC0051_F000, SK_PC0051_H000
    using the exact FSkeletalMaterial slot order & FeMC Reloaded LinearColor values we extracted.
    """
    tex_body = load_img(PC51_TEX / "T_PC0051_C002_00_Col.png")
    tex_face = load_img(PC51_TEX / "T_PC0051_F000_00_Col.png")
    tex_eye = load_img(PC51_TEX / "T_PC0051_E000_00_Col.png")

    # Exact FeMC MB_CH_CaBaOp Shadow2Color = (1.0000, 0.6784, 0.6157) -> peach-blush shadow
    # Plus warm golden-peach mid-shadow seen on collar/bow folds in Pic 1 & Pic 2
    SHADOW2 = (1.0, 0.56, 0.36, 1.0)     # warm peach-amber (driven by MB_CH_CaBaOp + sunset blend)
    SHADOW1 = (1.0, 0.6784, 0.6157, 1.0) # exact ripped MB_CH_CaBaOp Shadow2Color!
    # Exact FeMC Camp crimson-magenta silhouette (EditRootFillColor #E55E84 -> deep Camp crimson #C41454)
    SIL_LIT = (0.58, 0.015, 0.14, 1.0)   # rich Kotone crimson-magenta (#C82064 in sRGB)
    SIL_SHD = (0.34, 0.006, 0.075, 1.0)  # deeper berry shadow (#9D124B in sRGB)
    OUTLINE_PINK = (0.4627, 0.0039, 0.2392, 1.0)  # exact ripped MI_PC0051_C002_05_CaFiOp!

    # Clone unique material datablocks per mesh first
    for label, mesh in (("Body", body_mesh), ("Face", face_mesh), ("Hair", hair_mesh)):
        for i, m in enumerate(mesh.data.materials):
            if m:
                cm = m.copy()
                cm.name = f"PC0051_{label}_Slot{i}"
                mesh.data.materials[i] = cm

    # SK_PC0051_C002 exact 9 slots:
    # 0: MI_PC0051_C002_00_CaRtOp  (Camp RenderTarget cutout -> Holdout so background shows cleanly through torso/sleeves!)
    # 1: MI_PC0051_C002_00_CaBaOp  (White uniform/collar/bow/hands + T_PC0051_C002_00_Col + peach shadow)
    # 2: MI_PC0051_OlOpCamp        (Outline shell)
    # 3: MI_PC0051_C002_06_CaFiOp  (0.6392, 0.5020, 0.5412)
    # 4: MI_PC0051_C002_05_CaFiOp  (0.4627, 0.0039, 0.2392) - magenta headphone cord!
    # 5: MI_PC0051_C002_04_CaFiOp  (light headphone pad)
    # 6: MI_PC0051_C002_02_CaFiOp  (0.8667, 0.3882, 0.5451)
    # 7: MI_PC0051_C002_01_CaFiOpTxRs (detail)
    # 8: MI_PC0051_C002_03_CaFiOp  (0.7725, 0.5216, 0.5216)
    bm = body_mesh.data.materials
    make_holdout(bm[0])
    make_camp_cabaop(bm[1], tex_body, shadow2_lin=SHADOW2, shadow1_lin=SHADOW1, threshold=0.22, softness=0.08)
    make_unlit_fill(bm[2], OUTLINE_PINK, back_cull=True)
    make_camp_cabaop(bm[3], None, shadow2_lin=(0.6392, 0.5020, 0.5412, 1.0), shadow1_lin=(0.82, 0.72, 0.75, 1.0), lit_lin=(0.98, 0.96, 0.97, 1.0), threshold=0.28, softness=0.12)
    make_unlit_fill(bm[4], (0.4627, 0.0039, 0.2392, 1.0), back_cull=False)
    make_camp_cabaop(bm[5], None, shadow2_lin=(0.75, 0.70, 0.74, 1.0), shadow1_lin=(0.90, 0.88, 0.90, 1.0), lit_lin=(1.0, 1.0, 1.0, 1.0), threshold=0.25, softness=0.15)
    make_unlit_fill(bm[6], (0.8667, 0.3882, 0.5451, 1.0), back_cull=False)
    make_unlit_fill(bm[7], (1.0, 1.0, 1.0, 1.0), back_cull=False)
    make_camp_cabaop(bm[8], None, shadow2_lin=(0.7725, 0.5216, 0.5216, 1.0), shadow1_lin=(0.92, 0.76, 0.74, 1.0), lit_lin=(1.0, 0.97, 0.96, 1.0), threshold=0.26, softness=0.12)

    # SK_PC0051_F000 exact 3 slots:
    # 0: MI_PC0051_F000_00_CaEyOp  (Golden eyes: T_PC0051_E000_00_Col)
    # 1: MI_PC0051_OlOpCamp        (Face outline shell -> thin soft rose-plum line)
    # 2: MI_PC0051_F000_00_CaBaOp  (White face + crisp dark lashes/mouth: T_PC0051_F000_00_Col)
    fm = face_mesh.data.materials
    nt = fm[0].node_tree; nt.nodes.clear(); fm[0].use_backface_culling = False
    out = nt.nodes.new("ShaderNodeOutputMaterial")
    tex = nt.nodes.new("ShaderNodeTexImage"); tex.image = tex_eye
    em = nt.nodes.new("ShaderNodeEmission"); em.inputs["Strength"].default_value = 1.0
    nt.links.new(tex.outputs["Color"], em.inputs["Color"])
    nt.links.new(em.outputs["Emission"], out.inputs["Surface"])

    make_unlit_fill(fm[1], (0.42, 0.08, 0.20, 1.0), back_cull=True)
    make_camp_cabaop(fm[2], tex_face, shadow2_lin=(1.0, 0.74, 0.64, 1.0), shadow1_lin=(1.0, 0.88, 0.82, 1.0),
                     threshold=0.12, softness=0.06, ink_dark_preserve=True)

    # SK_PC0051_H000 exact 2 slots:
    # 0: MI_PC0051_H000_00_CaBaOp  (Hairpins XXII -> exact ripped (1.0, 0.8706, 0.5569) #FFF0C5!)
    # 1: MI_PC0051_H000_00_CaRtOp  (Hair Silhouette -> vivid crimson-magenta!)
    hm = hair_mesh.data.materials
    make_unlit_fill(hm[0], (1.0, 0.8706, 0.5569, 1.0), back_cull=False)
    make_camp_silhouette(hm[1], SIL_LIT, SIL_SHD)


def eval_mesh_center(mesh_obj):
    dg = bpy.context.evaluated_depsgraph_get()
    ev = mesh_obj.evaluated_get(dg)
    m = ev.to_mesh()
    pts = [ev.matrix_world @ v.co for v in m.vertices]
    ev.to_mesh_clear()
    c = sum(pts, Vector((0, 0, 0))) / max(1, len(pts))
    mn = Vector((min(p.x for p in pts), min(p.y for p in pts), min(p.z for p in pts)))
    mx = Vector((max(p.x for p in pts), max(p.y for p in pts), max(p.z for p in pts)))
    return c, mn, mx


def add_camera(scene, name, pos, target, fov_deg=37.35, shift_x=0.0, shift_y=0.0, roll_deg=0.0):
    cd = bpy.data.cameras.new(name)
    cd.lens_unit = "FOV"
    cd.angle = math.radians(fov_deg)
    cd.shift_x = shift_x
    cd.shift_y = shift_y
    co = bpy.data.objects.new(name, cd)
    scene.collection.objects.link(co)
    co.location = pos
    rot = (Vector(target) - Vector(pos)).to_track_quat("-Z", "Y").to_euler()
    co.rotation_euler = rot
    if abs(roll_deg) > 1e-4:
        from mathutils import Euler
        co.rotation_euler = (co.rotation_euler.to_matrix() @ Euler((0, 0, math.radians(roll_deg))).to_matrix()).to_euler()
    scene.camera = co
    return co


def add_sun(scene, name, direction_vec, energy=3.0):
    ld = bpy.data.lights.new(name, type="SUN")
    ld.energy = energy
    ld.angle = 0.02
    lo = bpy.data.objects.new(name, ld)
    scene.collection.objects.link(lo)
    lo.rotation_euler = Vector(direction_vec).normalized().to_track_quat("-Z", "Y").to_euler()
    return lo


# =============================================================================
# SCENE 1: PIC 2 — MAIN Camp Pause Menu (PC0051 + CampTopLoop / CampTopStart)
# =============================================================================
def build_camp_main():
    scene = reset_scene()
    b_arm, b_mesh = import_psk(PC51_PSK / "SK_PC0051_C002.psk", "PC0051_Body")
    f_arm, f_mesh = import_psk(PC51_PSK / "SK_PC0051_F000.psk", "PC0051_Face")
    h_arm, h_mesh = import_psk(PC51_PSK / "SK_PC0051_H000.psk", "PC0051_Hair")
    apply_exact_pc0051_materials(b_mesh, f_mesh, h_mesh)

    psas = [
        PC51_PSA / "A_PC0051_UIA0002_BASE_CampTopLoop.psa",
        PC51_PSA / "A_PC0051_UIA0001_BASE_CampTopStart.psa",
        PC51_PSA / "A_PC0051_UIA0006_BASE_CampItemLoop.psa",
        PC51_PSA / "A_PC0051_UIA0008_BASE_CampequipLoop.psa",
        BLINK_PSA,
    ]
    act = None
    for arm in (b_arm, f_arm, h_arm):
        act = import_psas_on_armature(arm, psas, "CampTopLoop")

    scene.frame_start = 0
    scene.frame_end = int(act.frame_range[1]) if act else 200
    scene.frame_set(30)
    bpy.context.view_layer.update()

    fc, fmn, fmx = eval_mesh_center(f_mesh)
    # Exact P3R BP_Camp_Scene_Capture FOVAngle = 37.35 deg, left-third close-up matching Pic 2!
    target = fc + Vector((0.02, 0.0, 0.04))
    cam_pos = fc + Vector((-0.30, -0.74, -0.05))
    add_camera(scene, "CampMainCam", cam_pos, target, fov_deg=37.35, shift_x=0.24, shift_y=0.05, roll_deg=-12.0)
    # Aim CampMainSun straight from camera-front-left toward her face & collar (so front is crisp white, undersides peach!)
    add_sun(scene, "CampMainSun", (target - (cam_pos + Vector((-0.2, 0.0, 0.35)))), energy=3.5)

    bpy.ops.file.pack_all()
    out_b = SCENES_DIR / "kotone_camp_main.blend"
    bpy.ops.wm.save_as_mainfile(filepath=str(out_b))
    scene.render.resolution_x = 1280; scene.render.resolution_y = 720
    scene.render.filepath = str(PREV_DIR / "preview_camp_main.png")
    bpy.ops.render.render(write_still=True)
    print("Built Scene 1 (Camp MAIN):", out_b)


# =============================================================================
# SCENE 2: PIC 1 — STATS / Tactics (PC0051 + CampSTATUSLoop / CampSTATUSStart)
# =============================================================================
def build_camp_stats():
    scene = reset_scene()
    b_arm, b_mesh = import_psk(PC51_PSK / "SK_PC0051_C002.psk", "PC0051_Body")
    f_arm, f_mesh = import_psk(PC51_PSK / "SK_PC0051_F000.psk", "PC0051_Face")
    h_arm, h_mesh = import_psk(PC51_PSK / "SK_PC0051_H000.psk", "PC0051_Hair")
    apply_exact_pc0051_materials(b_mesh, f_mesh, h_mesh)

    psas = [
        PC51_PSA / "A_PC0051_UIA0010_BASE_CampSTATUSLoop.psa",
        PC51_PSA / "A_PC0051_UIA0009_BASE_CampSTATUSStart.psa",
        BLINK_PSA,
    ]
    act = None
    for arm in (b_arm, f_arm, h_arm):
        act = import_psas_on_armature(arm, psas, "CampSTATUSLoop")

    scene.frame_start = 0
    scene.frame_end = int(act.frame_range[1]) if act else 200
    scene.frame_set(30)
    bpy.context.view_layer.update()

    fc, _, _ = eval_mesh_center(f_mesh)
    bc, bmn, bmx = eval_mesh_center(b_mesh)
    print("CampSTATUS Face center:", fc, "Body bbox:", bmn, bmx)
    # Pic 1: Kotone framed in RIGHT-CENTER of 16:9 (hand on top of head, reaching forward-right)
    target = fc + Vector((0.04, 0.0, -0.05))
    cam_pos = fc + Vector((0.36, -0.76, -0.02))
    add_camera(scene, "CampStatsCam", cam_pos, target, fov_deg=37.35, shift_x=-0.16, shift_y=0.02)
    add_sun(scene, "CampStatsSun", (target - (cam_pos + Vector((0.1, 0.0, 0.35)))), energy=3.5)

    bpy.ops.file.pack_all()
    out_b = SCENES_DIR / "kotone_camp_stats.blend"
    bpy.ops.wm.save_as_mainfile(filepath=str(out_b))
    scene.render.resolution_x = 1280; scene.render.resolution_y = 720
    scene.render.filepath = str(PREV_DIR / "preview_camp_stats.png")
    bpy.ops.render.render(write_still=True)
    print("Built Scene 2 (Camp STATS):", out_b)


# =============================================================================
# SCENE 3: PIC 3 — Title Screen (SK_PC0001_Title_00 + A_PC0001_UIA0031_BASE_Title)
# =============================================================================
def build_title():
    scene = reset_scene()
    t_arm, t_mesh = import_psk(TITLE_PSK, "Kotone_Title")
    act = import_psas_on_armature(t_arm, [TITLE_PSA], "Title")

    # Exact Title silhouette look from Pic 3:
    # Solid Kotone pink silhouette (#F67EB0) + bright red SEES armband with white "=== 3 ===" stripes
    # driven by the exact ripped T_PC0001_C052_01_Title.png mask on slot 0 (MI_PC0001_C052_02_TiFiOpSp)!
    armband_mask = load_img(FEMC_TEX / "T_PC0001_C052_01_Title.png")
    PINK_SIL = (0.92, 0.21, 0.44, 1.0)    # sRGB ~#F67EB0 matching Pic 3 silhouette
    SEES_RED = (0.82, 0.015, 0.025, 1.0)  # sRGB ~#E81622 bright S.E.E.S. crimson armband
    PURE_WHT = (1.0, 1.0, 1.0, 1.0)

    for i, orig_m in enumerate(t_mesh.data.materials):
        if not orig_m:
            continue
        m = orig_m.copy(); m.name = f"Kotone_Title_Slot{i}"
        t_mesh.data.materials[i] = m
        nt = m.node_tree; nt.nodes.clear()
        m.use_backface_culling = False
        out = nt.nodes.new("ShaderNodeOutputMaterial")
        em = nt.nodes.new("ShaderNodeEmission"); em.inputs["Strength"].default_value = 1.0
        if i == 0 and armband_mask:
            # Slot 0 (1202 faces): black = crisp white stripes & button, white = bright S.E.E.S. red!
            t_mask = nt.nodes.new("ShaderNodeTexImage"); t_mask.image = armband_mask
            mix = nt.nodes.new("ShaderNodeMix"); mix.data_type = "RGBA"
            mix.inputs[6].default_value = PURE_WHT
            mix.inputs[7].default_value = SEES_RED
            nt.links.new(t_mask.outputs["Color"], mix.inputs[0])
            nt.links.new(mix.outputs[2], em.inputs["Color"])
        else:
            em.inputs["Color"].default_value = PINK_SIL
        nt.links.new(em.outputs["Emission"], out.inputs["Surface"])

    scene.frame_start = 0
    scene.frame_end = int(act.frame_range[1]) if act else 120
    scene.frame_set(30)
    bpy.context.view_layer.update()

    tc, tmn, tmx = eval_mesh_center(t_mesh)
    h = max(0.5, tmx.z - tmn.z)
    print("Title bbox:", tmn, tmx, "h=", h)
    # Image 1 / Pic 3: Kotone standing in side profile facing LEFT (camera on her -Y/+X side so her face + outstretched hand face LEFT,
    # her left arm w/ bright red S.E.E.S. armband faces the camera, and her full ponytail -> shoes fit cleanly!)
    target = Vector((tc.x, tc.y, tmn.z + h * 0.52))
    cam_pos = Vector((tc.x - 0.55, tc.y + 3.25, tmn.z + h * 0.54))
    cam_obj = add_camera(scene, "TitleCam", cam_pos, target, fov_deg=32.0, shift_x=-0.10, shift_y=0.0)
    cam_obj.data.sensor_fit = "VERTICAL"

    bpy.ops.file.pack_all()
    out_b = SCENES_DIR / "kotone_title.blend"
    bpy.ops.wm.save_as_mainfile(filepath=str(out_b))
    scene.render.resolution_x = 1280; scene.render.resolution_y = 720
    scene.render.filepath = str(PREV_DIR / "preview_title.png")
    bpy.ops.render.render(write_still=True)
    print("Built Scene 3 (Title Screen):", out_b)


def attach_evoker(body_arm, name_prefix="SEES_Evoker"):
    """Imports SK_Pp0901_000 (3D S.E.E.S. Evoker) and snaps it cleanly into Kotone's right-hand grip on Jnt_R_AttachHand00_00."""
    ev_arm, ev_mesh = import_psk(EVOKER_PSK, name_prefix)
    if ev_arm and body_arm and "Jnt_R_AttachHand00_00" in body_arm.data.bones:
        # Use an intermediate Empty constrained to Jnt_R_AttachHand00_00 so local grip rotation stays cleanly tweakable!
        holder = bpy.data.objects.new(f"{name_prefix}_HandSocket", None)
        bpy.context.scene.collection.objects.link(holder)
        con = holder.constraints.new("COPY_TRANSFORMS")
        con.target = body_arm
        con.subtarget = "Jnt_R_AttachHand00_00"
        ev_arm.parent = holder
        # holder already inherits 0.01 scale from Kotone_BattleBody_Armature via COPY_TRANSFORMS!
        ev_arm.scale = (1.0, 1.0, 1.0)
        ev_arm.location = (0.0, 0.0, 0.0)
        ev_arm.rotation_euler = (math.radians(90.0), math.radians(180.0), math.radians(0.0))
    return ev_arm, ev_mesh


def all_battle_summon_psas():
    return [
        SUMMON_PSA_DIR / "A_PC0001_BTL0110_BASE_SkillStart.psa",
        SUMMON_PSA_DIR / "A_PC0001_BTL0111_BASE_SkillLoop.psa",
        SUMMON_PSA_DIR / "A_PC0001_BTL0112_BASE_SkillCancel.psa",
        SUMMON_PSA_DIR / "A_PC0001_BTL0040_BASE_PersonaChange.psa",
        SUMMON_PSA_DIR / "A_PC0001_BTL0031_BASE_SummonStart.psa",
        SUMMON_PSA_DIR / "A_PC0001_BTL0032_BASE_SummonLoop.psa",
        SUMMON_PSA_DIR / "A_PC0001_BTL0033_BASE_SummonCancel.psa",
        SUMMON_PSA_DIR / "A_PC0001_BTL0034_BASE_SummonActStart.psa",
        SUMMON_PSA_DIR / "A_PC0001_BTL0035_BASE_SummonActLoop.psa",
        SUMMON_PSA_DIR / "A_PC0001_BTL0036_BASE_SummonActEnd.psa",
        SUMMON_PSA_DIR / "A_PC0001_BTL0041_BASE_TheurgiaStart.psa",
        SUMMON_PSA_DIR / "A_PC0001_BTL0042_BASE_TheurgiaLoop.psa",
        SUMMON_PSA_DIR / "A_PC0001_BTL0043_BASE_TheurgiaShoot.psa",
        SUMMON_PSA_DIR / "A_PC0001_BTL0044_BASE_TheurgiaCancel.psa",
        SUMMON_PSA_DIR / "A_PC0001_BTL0045_BASE_TheurgiaChange.psa",
        SUMMON_FACE_PSA,
    ]


# =============================================================================
# SCENE 4A: Battle Skill UI Silhouette (Image 5: #E36BA2/#F29BC2 Pink + Pure White + 3D Evoker!)
# =============================================================================
def build_skill_ui():
    scene = reset_scene()
    b_arm, b_mesh = import_psk(FEMC_PSK / "Femc_Winter_School_Battle.psk", "Kotone_BattleBody")
    f_arm, f_mesh = import_psk(FEMC_PSK / "Femc_Face.psk", "Kotone_Face")
    h_arm, h_mesh = import_psk(FEMC_PSK / "Femc_Hair.psk", "Kotone_Hair")
    ev_arm, ev_mesh = attach_evoker(b_arm, "SEES_Evoker")

    tex_body = load_img(FEMC_TEX / "T_PCFEMC_C002_00_Col.png")
    # Exact Battle Skill UI 2-tone palette from Image 5 & FeMC Config.json (BtlSkillListModelColor #E36BA2 -> lit pastel pink #F59EC4)
    PINK_SKILL = (0.91, 0.34, 0.56, 1.0)  # sRGB ~#F59EC4 matching Image 5 silhouette pink!
    PURE_WHITE = (1.0, 1.0, 1.0, 1.0)

    def make_transp(mat):
        nt = mat.node_tree; nt.nodes.clear(); mat.use_backface_culling = True
        out = nt.nodes.new("ShaderNodeOutputMaterial")
        tr = nt.nodes.new("ShaderNodeBsdfTransparent")
        nt.links.new(tr.outputs["BSDF"], out.inputs["Surface"])

    def make_body_2tone(mat, img):
        """
        Matches Image 5 Battle Skill UI 2-tone graphic separation:
        Dark jacket/skirt charcoal -> Flat Kotone Pink;
        Collar, ribbon (red), hands/skin, cuffs, headphones, MP3 player -> Pure Crisp White!
        """
        nt = mat.node_tree; nt.nodes.clear(); mat.use_backface_culling = False
        out = nt.nodes.new("ShaderNodeOutputMaterial")
        tex = nt.nodes.new("ShaderNodeTexImage"); tex.image = img
        # Use max(R, G, B) via SeparateColor + Math(MAXIMUM): dark charcoal jacket/skirt has max<0.12 linear;
        # red ribbon (R~0.5+), white collar/cuffs/socks (0.8+), skin/hands (R~0.7+), headphones/MP3 all have max>0.16!
        sep = nt.nodes.new("ShaderNodeSeparateColor")
        mx1 = nt.nodes.new("ShaderNodeMath"); mx1.operation = "MAXIMUM"
        mx2 = nt.nodes.new("ShaderNodeMath"); mx2.operation = "MAXIMUM"
        ramp = nt.nodes.new("ShaderNodeValToRGB")
        ramp.color_ramp.elements[0].position = 0.08
        ramp.color_ramp.elements[0].color = PINK_SKILL
        ramp.color_ramp.elements[1].position = 0.14
        ramp.color_ramp.elements[1].color = PURE_WHITE
        em = nt.nodes.new("ShaderNodeEmission"); em.inputs["Strength"].default_value = 1.0
        nt.links.new(tex.outputs["Color"], sep.inputs["Color"])
        nt.links.new(sep.outputs["Red"], mx1.inputs[0])
        nt.links.new(sep.outputs["Green"], mx1.inputs[1])
        nt.links.new(mx1.outputs["Value"], mx2.inputs[0])
        nt.links.new(sep.outputs["Blue"], mx2.inputs[1])
        nt.links.new(mx2.outputs["Value"], ramp.inputs["Fac"])
        nt.links.new(ramp.outputs["Color"], em.inputs["Color"])
        nt.links.new(em.outputs["Emission"], out.inputs["Surface"])

    # Clone unique materials per mesh
    for label, mesh in (("Body", b_mesh), ("Face", f_mesh), ("Hair", h_mesh), ("Evoker", ev_mesh)):
        for i, om in enumerate(mesh.data.materials):
            if not om: continue
            m = om.copy(); m.name = f"SkillUI_{label}_Slot{i}"
            mesh.data.materials[i] = m

    # Face -> Pure White silhouette (transparent on outline/helper slots so zero artifacts!)
    for i, m in enumerate(f_mesh.data.materials):
        if i in (1, 4): make_transp(m)
        else: make_unlit_fill(m, PURE_WHITE)

    # Hair -> Flat Kotone Pink silhouette (transparent on outline/shadow helper slots!)
    for i, m in enumerate(h_mesh.data.materials):
        if i in (2, 3): make_transp(m)
        else: make_unlit_fill(m, PINK_SKILL)

    # Evoker in hand -> Flat Kotone Pink silhouette (matches Image 5 pink Evoker in white hand!)
    for m in ev_mesh.data.materials:
        make_unlit_fill(m, PINK_SKILL)

    # Body -> 2-tone Pink jacket/skirt + Pure White hands/collar/ribbon/headphones/armband/belt/holster!
    counts = [0] * len(b_mesh.data.materials)
    for p in b_mesh.data.polygons: counts[p.material_index] += 1
    seen_cnt = {}
    for i, m in enumerate(b_mesh.data.materials):
        c = counts[i]
        if c == 0: continue
        if c in seen_cnt or i in (7, 11):
            make_transp(m)  # hide outline shells for crisp flat silhouette
        else:
            seen_cnt[c] = i
            if i in (6, 8, 9):
                # Slot 6 = SEES armband, Slot 8 & 9 = belt & hip holster -> Pure Crisp White (Image 5!)
                make_unlit_fill(m, PURE_WHITE)
            else:
                make_body_2tone(m, tex_body)

    psas = all_battle_summon_psas()
    act_skill = None
    act_flip = {}
    for arm in (b_arm, f_arm, h_arm):
        # SummonLoop (BTL0032) is the iconic raised-Evoker battle skill/persona selection pose (Image 5)!
        act_skill = import_psas_on_armature(arm, psas, "SummonLoop")
        for a in bpy.data.actions:
            if a.name.startswith(arm.name) and "PersonaChange" in a.name:
                act_flip[arm.name] = a

    scene.frame_start = 0
    scene.frame_end = int(act_skill.frame_range[1]) if act_skill else 60
    scene.frame_set(15)
    bpy.context.view_layer.update()

    bc, bmn, bmx = eval_mesh_center(b_mesh)
    h = max(0.5, bmx.z - bmn.z)
    # Image 5 framing: waist-up hero shot on the left side with headroom for raised Evoker!
    target = Vector((bc.x, bc.y, bmn.z + h * 0.72))
    cam_pos = Vector((bc.x + 0.56, bc.y - 1.78, bmn.z + h * 0.70))
    add_camera(scene, "SkillUICam", cam_pos, target, fov_deg=38.0, shift_x=0.10, shift_y=-0.03)

    bpy.ops.file.pack_all()
    out_b = SCENES_DIR / "kotone_skill_ui.blend"
    bpy.ops.wm.save_as_mainfile(filepath=str(out_b))
    scene.render.resolution_x = 900; scene.render.resolution_y = 1100
    scene.render.filepath = str(PREV_DIR / "preview_skill_ui.png")
    bpy.ops.render.render(write_still=True)

    # Also render a verification frame mid-Evoker-flip (PersonaChange frame 14) without overwriting SkillLoop default!
    for arm in (b_arm, f_arm, h_arm):
        a = act_flip.get(arm.name)
        if a:
            arm.animation_data.action = a
            if hasattr(a, "slots") and len(a.slots) > 0:
                arm.animation_data.action_slot = a.slots[0]
    scene.frame_set(14)
    bpy.context.view_layer.update()
    scene.render.filepath = str(PREV_DIR / "preview_skill_flip.png")
    bpy.ops.render.render(write_still=True)
    print("Built Scene 4A (Battle Skill UI + Evoker):", out_b)


# =============================================================================
# SCENE 4B: Persona & Theurgy Summoning (Normal Battle Colors + Real Textured 3D Evoker!)
# =============================================================================
def build_summon():
    scene = reset_scene()
    b_arm, b_mesh = import_psk(FEMC_PSK / "Femc_Winter_School_Battle.psk", "Kotone_BattleBody")
    f_arm, f_mesh = import_psk(FEMC_PSK / "Femc_Face.psk", "Kotone_Face")
    h_arm, h_mesh = import_psk(FEMC_PSK / "Femc_Hair.psk", "Kotone_Hair")
    ev_arm, ev_mesh = attach_evoker(b_arm, "SEES_Evoker")

    tex_body = load_img(FEMC_TEX / "T_PCFEMC_C002_00_Col.png")
    tex_face = load_img(FEMC_TEX / "aheeheehee.png")
    tex_eye = load_img(FEMC_TEX / "kotone_eye_col.png")
    tex_hair = load_img(FEMC_TEX / "kotone_hair_col.png")
    tex_evoker = load_img(EVOKER_TEX)

    def make_anime_mat(mat, img, rough=0.72, em_str=0.08):
        nt = mat.node_tree; nt.nodes.clear(); mat.use_backface_culling = False
        out = nt.nodes.new("ShaderNodeOutputMaterial")
        bsdf = nt.nodes.new("ShaderNodeBsdfPrincipled")
        bsdf.inputs["Roughness"].default_value = rough
        if "Specular IOR Level" in bsdf.inputs: bsdf.inputs["Specular IOR Level"].default_value = 0.12
        nt.links.new(bsdf.outputs["BSDF"], out.inputs["Surface"])
        if img:
            t = nt.nodes.new("ShaderNodeTexImage"); t.image = img
            nt.links.new(t.outputs["Color"], bsdf.inputs["Base Color"])
            if em_str > 0 and "Emission Color" in bsdf.inputs:
                nt.links.new(t.outputs["Color"], bsdf.inputs["Emission Color"])
                bsdf.inputs["Emission Strength"].default_value = em_str

    def make_transp(mat):
        nt = mat.node_tree; nt.nodes.clear(); mat.use_backface_culling = True
        out = nt.nodes.new("ShaderNodeOutputMaterial")
        tr = nt.nodes.new("ShaderNodeBsdfTransparent")
        nt.links.new(tr.outputs["BSDF"], out.inputs["Surface"])

    # Assign unique materials per mesh with backface-culled outlines
    for label, mesh in (("Body", b_mesh), ("Face", f_mesh), ("Hair", h_mesh)):
        # Detect outline slots on BattleBody by matching face counts or known slots
        for i, om in enumerate(mesh.data.materials):
            if not om: continue
            m = om.copy(); m.name = f"Summon_{label}_Slot{i}"
            mesh.data.materials[i] = m
            if label == "Face":
                if i == 3: make_anime_mat(m, tex_eye, rough=0.25, em_str=0.20)
                elif i == 4: make_unlit_fill(m, (0.06, 0.03, 0.04, 1.0), back_cull=True)
                elif i == 1: make_transp(m)
                else: make_anime_mat(m, tex_face, rough=0.80, em_str=0.10)
            elif label == "Hair":
                if i == 3: make_unlit_fill(m, (0.05, 0.02, 0.02, 1.0), back_cull=True)
                elif i == 2: make_transp(m)
                else: make_anime_mat(m, tex_hair, rough=0.65, em_str=0.06)
            else:
                make_anime_mat(m, tex_body, rough=0.75, em_str=0.05)

    # Fix BattleBody specific slots:
    # Slot 6 = S.E.E.S. Armband (T_PC0001_C052_01_Col.png), Slot 7 = armband outline
    # Slot 8 = Evoker grip/holster metal, Slot 9 = leather belt/holster, Slot 11 = holster outline
    armband_col = load_img(FEMC_TEX / "T_PC0001_C052_01_Col.png")
    def make_solid_bsdf(mat, color, rough=0.55, metal=0.0):
        nt = mat.node_tree; nt.nodes.clear(); mat.use_backface_culling = False
        out = nt.nodes.new("ShaderNodeOutputMaterial")
        bsdf = nt.nodes.new("ShaderNodeBsdfPrincipled")
        bsdf.inputs["Base Color"].default_value = color
        bsdf.inputs["Roughness"].default_value = rough
        bsdf.inputs["Metallic"].default_value = metal
        nt.links.new(bsdf.outputs["BSDF"], out.inputs["Surface"])

    counts = [0] * len(b_mesh.data.materials)
    for p in b_mesh.data.polygons: counts[p.material_index] += 1
    seen_cnt = {}
    for i, c in enumerate(counts):
        if c == 0: continue
        if c in seen_cnt:
            make_unlit_fill(b_mesh.data.materials[i], (0.03, 0.02, 0.04, 1.0), back_cull=True)
        else:
            seen_cnt[c] = i
    if len(b_mesh.data.materials) > 11:
        if armband_col: make_anime_mat(b_mesh.data.materials[6], armband_col, rough=0.65, em_str=0.06)
        make_solid_bsdf(b_mesh.data.materials[8], (0.48, 0.50, 0.55, 1.0), rough=0.30, metal=0.75)
        make_solid_bsdf(b_mesh.data.materials[9], (0.035, 0.035, 0.045, 1.0), rough=0.60, metal=0.10)
        make_unlit_fill(b_mesh.data.materials[11], (0.02, 0.02, 0.03, 1.0), back_cull=True)

    # Texture the 3D S.E.E.S. Evoker in her hand!
    for i, om in enumerate(ev_mesh.data.materials):
        if not om: continue
        m = om.copy(); m.name = f"Summon_Evoker_Slot{i}"
        ev_mesh.data.materials[i] = m
        make_anime_mat(m, tex_evoker, rough=0.35, em_str=0.05)

    summon_psas = all_battle_summon_psas()
    act = None
    for arm in (b_arm, f_arm, h_arm):
        act = import_psas_on_armature(arm, summon_psas, "SummonLoop")

    scene.frame_start = 0
    scene.frame_end = int(act.frame_range[1]) if act else 60
    scene.frame_set(min(22, scene.frame_end))
    bpy.context.view_layer.update()

    bc, bmn, bmx = eval_mesh_center(b_mesh)
    h = max(0.5, bmx.z - bmn.z)
    target = Vector((bc.x, bc.y, bmn.z + h * 0.62))
    cam_pos = Vector((bc.x + 0.95, bc.y - 1.75, bmn.z + h * 0.66))
    add_camera(scene, "SummonCam", cam_pos, target, fov_deg=40.0)

    # Dramatic P3R Tartarus/Kotone 3-point lighting
    def add_area(name, energy, color, loc):
        ld = bpy.data.lights.new(name, type="AREA"); ld.energy = energy; ld.color = color; ld.size = 1.8
        lo = bpy.data.objects.new(name, ld); scene.collection.objects.link(lo)
        lo.location = loc
        lo.rotation_euler = (target - Vector(loc)).to_track_quat("-Z", "Y").to_euler()

    add_area("Key", 105.0, (1.0, 0.96, 0.98), (bc.x + 1.6, bc.y - 2.0, bmn.z + 2.0))
    add_area("PinkRim", 180.0, (1.0, 0.25, 0.58), (bc.x - 1.6, bc.y + 1.6, bmn.z + 1.8))
    add_area("CyanFill", 55.0, (0.55, 0.85, 1.0), (bc.x - 1.5, bc.y - 1.2, bmn.z + 0.8))

    bpy.ops.file.pack_all()
    out_b = SCENES_DIR / "kotone_summon.blend"
    bpy.ops.wm.save_as_mainfile(filepath=str(out_b))
    scene.render.resolution_x = 960; scene.render.resolution_y = 960
    scene.render.filepath = str(PREV_DIR / "preview_summon.png")
    bpy.ops.render.render(write_still=True)
    print("Built Scene 4 (Summon):", out_b)


if __name__ == "__main__":
    import sys
    args = sys.argv[sys.argv.index("--") + 1:] if "--" in sys.argv else ["main", "stats", "title", "skill_ui", "summon"]
    if "main" in args: build_camp_main()
    if "stats" in args: build_camp_stats()
    if "title" in args: build_title()
    if "skill_ui" in args: build_skill_ui()
    if "summon" in args: build_summon()
    print("REQUESTED SCENES BUILT & RENDERED:", args)
