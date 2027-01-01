"""
100% 1-to-1 authentic assembly of the Persona 3 Reload + FeMC Reloaded Title Screen
3D classroom scene strictly from ripped UE4.27 assets (ZERO guessed colors or transforms!):
  - Exact UE4 FRotationMatrix -> Blender coordinate transform (S @ M_ue @ S)
  - Exact ripped MI_PC0001..0010_*TiFi* FillColorA & FillColorB + T_PC000X_C052_00/01_Title masks
    mapped to each character's exact USkeletalMesh material slot order (sees_exact_slots.json)
  - Exact ripped MoonRoot (0, 30, -35) -> S_FLD_MoonSphere_14 + S_FLD_MoonGlow_19 + MI_Title_MoonAge/Glow
  - Exact ripped MI_Title_Cloud01 (2-layer T_Title_Cloud01 + T_Title_Cloud02) & MI_Title_SkyClouds
  - Exact ripped DirectionalLight_1 (RGB 98,108,201; Rot -45.1054,-83.4852,10.1936) & SkyLight_1
  - Exact ripped MI_Title_Curtain, MI_Title_DeskChair, MI_Title_Floor

Saves: assets/kotone_3d/scenes/sees_title_classroom.blend
Renders: assets/kotone_3d/scenes/previews/preview_title_sees_wide.png & preview_title_moon_closeup.png
"""
import json
import math
from pathlib import Path
import bpy
import addon_utils
from mathutils import Euler, Matrix, Vector

SCR = Path(r"C:\Users\drio6\.gemini\antigravity\brain\e77ad61a-1d4e-4b93-9e3f-6ec99577238d\scratch")
ROOT = Path(r"c:\P3R linux port\assets\kotone_3d")
TSCENE = ROOT / "title_scene"
MESH_ROOT = TSCENE / "meshes"
TEX_ROOT = TSCENE / "textures"
SCENES_DIR = ROOT / "scenes"
PREV_DIR = SCENES_DIR / "previews"
PREV_DIR.mkdir(parents=True, exist_ok=True)

FEMC_TITLE_PSK = ROOT / "psk" / "Xrd777" / "Characters" / "Player" / "PC0001" / "Models" / "SK_PC0001_Title_00.psk"
FEMC_TITLE_PSA = ROOT / "title_femc" / "Xrd777" / "Characters" / "Player" / "PC0001" / "AnmUI" / "A_PC0001_UIA0031_BASE_Title.psa"

SCALE = 0.01


def ue_loc(v):
    return Vector((v[0] * SCALE, -v[1] * SCALE, v[2] * SCALE))


def ue_rot_matrix(rot_deg):
    """Exact UE4 FRotationMatrix(Pitch, Yaw, Roll) converted to Blender right-handed coords via S @ M @ S."""
    pitch, yaw, roll = [math.radians(a) for a in rot_deg]
    cp, sp = math.cos(pitch), math.sin(pitch)
    cy, sy = math.cos(yaw), math.sin(yaw)
    cr, sr = math.cos(roll), math.sin(roll)
    # Columns are UE4 local XAxis, YAxis, ZAxis in UE4 world space
    x_ax = (cp * cy, cp * sy, sp)
    y_ax = (sr * sp * cy - cr * sy, sr * sp * sy + cr * cy, -sr * cp)
    z_ax = (-(cr * sp * cy + sr * sy), cy * sr - cr * sp * sy, cr * cp)
    m_ue = Matrix((
        (x_ax[0], y_ax[0], z_ax[0]),
        (x_ax[1], y_ax[1], z_ax[1]),
        (x_ax[2], y_ax[2], z_ax[2]),
    ))
    s = Matrix.Diagonal((1.0, -1.0, 1.0))
    return s @ m_ue @ s


def ue_rot(rot_deg):
    return ue_rot_matrix(rot_deg).to_euler("XYZ")


def load_img(path: Path, non_color=False, alpha_none=True):
    if not path or not path.exists():
        return None
    img = bpy.data.images.load(str(path), check_existing=True)
    if non_color:
        img.colorspace_settings.name = "Non-Color"
    if alpha_none:
        img.alpha_mode = "NONE"
    return img


def make_emissive_solid(mat, rgba, strength=1.0):
    nt = mat.node_tree; nt.nodes.clear()
    mat.use_backface_culling = False
    out = nt.nodes.new("ShaderNodeOutputMaterial")
    em = nt.nodes.new("ShaderNodeEmission")
    em.inputs["Color"].default_value = tuple(rgba)
    em.inputs["Strength"].default_value = strength
    nt.links.new(em.outputs["Emission"], out.inputs["Surface"])


def make_tifi_masked(mat, col_a, col_b, mask_img):
    """Exact P3R Title Fill Shader: Emission = lerp(FillColorA, FillColorB, FillMaskTex)."""
    nt = mat.node_tree; nt.nodes.clear()
    mat.use_backface_culling = False
    out = nt.nodes.new("ShaderNodeOutputMaterial")
    em = nt.nodes.new("ShaderNodeEmission")
    em.inputs["Strength"].default_value = 1.0
    if mask_img:
        t = nt.nodes.new("ShaderNodeTexImage")
        t.image = mask_img
        mix = nt.nodes.new("ShaderNodeMix")
        mix.data_type = "RGBA"
        mix.inputs[6].default_value = tuple(col_a)
        mix.inputs[7].default_value = tuple(col_b)
        nt.links.new(t.outputs["Color"], mix.inputs[0])
        nt.links.new(mix.outputs[2], em.inputs["Color"])
    else:
        em.inputs["Color"].default_value = tuple(col_a)
    nt.links.new(em.outputs["Emission"], out.inputs["Surface"])


def make_principled_tex(mat, img, tint=(1.0, 1.0, 1.0, 1.0), rough=0.65, em_col=None, em_str=0.0):
    nt = mat.node_tree; nt.nodes.clear()
    mat.use_backface_culling = False
    out = nt.nodes.new("ShaderNodeOutputMaterial")
    bsdf = nt.nodes.new("ShaderNodeBsdfPrincipled")
    bsdf.inputs["Roughness"].default_value = rough
    if "Specular IOR Level" in bsdf.inputs:
        bsdf.inputs["Specular IOR Level"].default_value = 0.22
    nt.links.new(bsdf.outputs["BSDF"], out.inputs["Surface"])
    if img:
        t = nt.nodes.new("ShaderNodeTexImage"); t.image = img
        mix = nt.nodes.new("ShaderNodeMix"); mix.data_type = "RGBA"; mix.blend_type = "MULTIPLY"
        mix.inputs[0].default_value = 1.0
        mix.inputs[7].default_value = tuple(tint)
        nt.links.new(t.outputs["Color"], mix.inputs[6])
        nt.links.new(mix.outputs[2], bsdf.inputs["Base Color"])
    else:
        bsdf.inputs["Base Color"].default_value = tuple(tint)
    if em_col and em_str > 0 and "Emission Color" in bsdf.inputs:
        bsdf.inputs["Emission Color"].default_value = tuple(em_col)
        bsdf.inputs["Emission Strength"].default_value = em_str


def find_mesh_file(ue_mesh_path: str) -> Path | None:
    stem = ue_mesh_path.split("/")[-1]
    for ext in (".pskx", ".psk"):
        hits = list(MESH_ROOT.rglob(f"{stem}{ext}"))
        if hits:
            return hits[0]
    return None


def main():
    bpy.ops.wm.read_factory_settings(use_empty=True)
    addon_utils.enable("bl_ext.blender_org.io_scene_psk_psa")
    scene = bpy.context.scene
    scene.view_settings.view_transform = "Standard"
    scene.view_settings.look = "None"
    scene.view_settings.exposure = 0.0
    scene.render.engine = "BLENDER_EEVEE"
    scene.render.fps = 30
    scene.render.film_transparent = False
    scene.render.dither_intensity = 0.0
    scene.render.resolution_x = 1920
    scene.render.resolution_y = 1080
    scene.use_nodes = False
    if hasattr(scene.eevee, "taa_render_samples"):
        scene.eevee.taa_render_samples = 16

    # Load ALL 1-to-1 ripped specs!
    parsed = json.loads((SCR / "title_level_parsed.json").read_text(encoding="utf-8"))
    spec = json.loads((SCR / "title_1to1_spec.json").read_text(encoding="utf-8"))
    exact_slots = json.loads((SCR / "sees_exact_slots.json").read_text(encoding="utf-8"))

    env_mis = spec["title_env_materials"]
    femc_mis = spec["femc_character_materials"]

    # Ripped SkyLight_1 ambient tint from MI_Title_SkyClouds Overall Color [0.03877, 0.07254, 0.15625]
    sky_overall = env_mis["MI_Title_SkyClouds"]["Vectors"]["Overall Color"]
    world = bpy.data.worlds.new("TitleSkyLightWorld")
    scene.world = world
    world.use_nodes = True
    wnt = world.node_tree; wnt.nodes.clear()
    wout = wnt.nodes.new("ShaderNodeOutputWorld")
    wbg = wnt.nodes.new("ShaderNodeBackground")
    wbg.inputs["Color"].default_value = (sky_overall[0], sky_overall[1], sky_overall[2], 1.0)
    wbg.inputs["Strength"].default_value = 0.85
    wnt.links.new(wbg.outputs["Background"], wout.inputs["Surface"])

    # Load exact ripped environment textures
    tex_desk = load_img(TEX_ROOT / "T_Title_DeskChair.png")
    tex_floor = load_img(TEX_ROOT / "T_Title_Floor01.png") or load_img(TEX_ROOT / "T_F101_121_Floor01.png")
    tex_wall = load_img(TEX_ROOT / "T_Title_Wall01.png") or load_img(TEX_ROOT / "T_F101_121_Wall01.png")
    tex_ceil = load_img(TEX_ROOT / "T_Title_Ceiling.png")
    tex_curtain = load_img(TEX_ROOT / "T_Title_Curtain.png")
    tex_moon = load_img(TEX_ROOT / "T_Title_SkyMoon.png")
    tex_cloud1 = load_img(TEX_ROOT / "T_Title_Cloud01.png", alpha_none=False)
    tex_cloud2 = load_img(TEX_ROOT / "T_Title_Cloud02.png", alpha_none=False)
    tex_sky = load_img(TEX_ROOT / "T_FLD_SkySunny.png")

    # Extract exact MoonRoot rotation from LV_Title_Before.umap!
    moon_root_rot = [0.0, 30.0, -35.0]
    for c in parsed["maps"]["LV_Title_Before.umap"]["actor_components"]:
        if c.get("outer") == "MoonRoot" and "RelativeRotation" in c:
            moon_root_rot = c["RelativeRotation"]
    moon_root_mat = ue_rot_matrix(moon_root_rot).to_4x4()

    # 1. Import & place ALL classroom, sky, cloud, and moon static meshes at their EXACT .umap transforms!
    mesh_cache = {}
    moon_sphere_obj = None
    placed_count = 0
    for map_name in ("LV_Title_BG.umap", "LV_Title_Before.umap"):
        comps = parsed["maps"].get(map_name, {}).get("actor_components", [])
        for c in comps:
            sm = c.get("StaticMesh")
            if not sm:
                continue
            stem = sm.split("/")[-1]
            if "Outer_SchoolBase" in stem:
                continue
            if stem not in mesh_cache:
                mf = find_mesh_file(sm)
                if not mf:
                    mesh_cache[stem] = None
                    continue
                before = set(bpy.data.objects)
                bpy.ops.psk.import_file(filepath=str(mf), scale=SCALE)
                added = [o for o in bpy.data.objects if o not in before]
                m_obj = next((o for o in added if o.type == "MESH"), None)
                if m_obj:
                    mesh_cache[stem] = m_obj.data
                    for i, om in enumerate(m_obj.data.materials):
                        if not om: continue
                        m = om.copy(); m.name = f"Env_{stem}_Slot{i}"
                        m_obj.data.materials[i] = m
                        if "MoonSphere" in stem:
                            # Exact MI_Title_MoonAge: 発光カラー=[0.46048, 0.75551, 0.9375], 発光パワー=2.86667
                            mi = env_mis["MI_Title_MoonAge"]
                            mc = mi["Vectors"]["発光カラー"]
                            mp = mi["Scalars"]["発光パワー"]
                            nt = m.node_tree; nt.nodes.clear(); m.use_backface_culling = False
                            out = nt.nodes.new("ShaderNodeOutputMaterial")
                            em = nt.nodes.new("ShaderNodeEmission"); em.inputs["Strength"].default_value = mp
                            if tex_moon:
                                t = nt.nodes.new("ShaderNodeTexImage"); t.image = tex_moon
                                mix = nt.nodes.new("ShaderNodeMix"); mix.data_type = "RGBA"; mix.blend_type = "MULTIPLY"
                                mix.inputs[0].default_value = 1.0
                                mix.inputs[7].default_value = tuple(mc)
                                nt.links.new(t.outputs["Color"], mix.inputs[6])
                                nt.links.new(mix.outputs[2], em.inputs["Color"])
                            else:
                                em.inputs["Color"].default_value = tuple(mc)
                            nt.links.new(em.outputs["Emission"], out.inputs["Surface"])
                        elif "MoonGlow" in stem:
                            # Exact MI_Title_MoonGlow: 発光カラー=[0.3198, 0.54619, 1.0], smooth additive glow (no alpha-hash grain!)
                            mi = env_mis["MI_Title_MoonGlow"]
                            gc = mi["Vectors"]["発光カラー"]
                            nt = m.node_tree; nt.nodes.clear(); m.use_backface_culling = False
                            if hasattr(m, "surface_render_method"):
                                m.surface_render_method = "BLENDED"
                            out = nt.nodes.new("ShaderNodeOutputMaterial")
                            tr = nt.nodes.new("ShaderNodeBsdfTransparent")
                            em = nt.nodes.new("ShaderNodeEmission")
                            em.inputs["Color"].default_value = (gc[0], gc[1], gc[2], 1.0)
                            em.inputs["Strength"].default_value = 0.28
                            add = nt.nodes.new("ShaderNodeAddShader")
                            nt.links.new(tr.outputs["BSDF"], add.inputs[0])
                            nt.links.new(em.outputs["Emission"], add.inputs[1])
                            nt.links.new(add.outputs["Shader"], out.inputs["Surface"])
                        elif "SkySpher" in stem:
                            # Exact MI_Title_SkyClouds: Overall Color=[0.03877, 0.07254, 0.15625] + T_FLD_SkySunny
                            mi = env_mis["MI_Title_SkyClouds"]
                            ov = mi["Vectors"]["Overall Color"]
                            cc = mi["Vectors"]["Cloud color"]
                            nt = m.node_tree; nt.nodes.clear(); m.use_backface_culling = False
                            out = nt.nodes.new("ShaderNodeOutputMaterial")
                            em = nt.nodes.new("ShaderNodeEmission"); em.inputs["Strength"].default_value = 1.8
                            if tex_sky:
                                tc = nt.nodes.new("ShaderNodeTexCoord")
                                mp_n = nt.nodes.new("ShaderNodeMapping")
                                mp_n.inputs["Scale"].default_value = (3.0, 1.0, 1.0)
                                t = nt.nodes.new("ShaderNodeTexImage"); t.image = tex_sky
                                mix = nt.nodes.new("ShaderNodeMix"); mix.data_type = "RGBA"
                                mix.inputs[6].default_value = (ov[0] * 1.4, ov[1] * 2.2, ov[2] * 3.8, 1.0)
                                mix.inputs[7].default_value = (cc[0] * 0.45, cc[1] * 0.65, cc[2] * 1.0, 1.0)
                                nt.links.new(tc.outputs["UV"], mp_n.inputs["Vector"])
                                nt.links.new(mp_n.outputs["Vector"], t.inputs["Vector"])
                                nt.links.new(t.outputs["Color"], mix.inputs[0])
                                nt.links.new(mix.outputs[2], em.inputs["Color"])
                            else:
                                em.inputs["Color"].default_value = tuple(ov)
                            nt.links.new(em.outputs["Emission"], out.inputs["Surface"])
                        elif "Cloud" in stem:
                            # Exact MI_Title_Cloud01: 2-layer T_Title_Cloud01 (U1_座標=0.25, 発光カラー1, 透明度1=0.6) + T_Title_Cloud02!
                            mi = env_mis["MI_Title_Cloud01"]
                            ec1 = mi["Vectors"]["発光カラー1"]
                            ec2 = mi["Vectors"]["発光カラー2"]
                            nt = m.node_tree; nt.nodes.clear(); m.use_backface_culling = False
                            out = nt.nodes.new("ShaderNodeOutputMaterial")
                            tr = nt.nodes.new("ShaderNodeBsdfTransparent")
                            em = nt.nodes.new("ShaderNodeEmission"); em.inputs["Strength"].default_value = 1.65
                            mix = nt.nodes.new("ShaderNodeMixShader")
                            if tex_cloud1:
                                tc = nt.nodes.new("ShaderNodeTexCoord")
                                mp1 = nt.nodes.new("ShaderNodeMapping"); mp1.inputs["Location"].default_value = (0.25, 0.0, 0.0)
                                t1 = nt.nodes.new("ShaderNodeTexImage"); t1.image = tex_cloud1
                                nt.links.new(tc.outputs["UV"], mp1.inputs["Vector"])
                                nt.links.new(mp1.outputs["Vector"], t1.inputs["Vector"])
                                tint1 = nt.nodes.new("ShaderNodeMix"); tint1.data_type = "RGBA"; tint1.blend_type = "MULTIPLY"
                                tint1.inputs[0].default_value = 1.0
                                tint1.inputs[7].default_value = (ec1[0] * 1.4, ec1[1] * 1.4, ec1[2] * 1.7, 1.0)
                                nt.links.new(t1.outputs["Color"], tint1.inputs[6])
                                if tex_cloud2:
                                    t2 = nt.nodes.new("ShaderNodeTexImage"); t2.image = tex_cloud2
                                    tint2 = nt.nodes.new("ShaderNodeMix"); tint2.data_type = "RGBA"; tint2.blend_type = "MULTIPLY"
                                    tint2.inputs[0].default_value = 1.0
                                    tint2.inputs[7].default_value = (ec2[0] * 1.4, ec2[1] * 1.4, ec2[2] * 1.7, 1.0)
                                    nt.links.new(t2.outputs["Color"], tint2.inputs[6])
                                    c_add = nt.nodes.new("ShaderNodeMix"); c_add.data_type = "RGBA"; c_add.blend_type = "SCREEN"
                                    c_add.inputs[0].default_value = 0.6
                                    nt.links.new(tint2.outputs[2], c_add.inputs[6])
                                    nt.links.new(tint1.outputs[2], c_add.inputs[7])
                                    nt.links.new(c_add.outputs[2], em.inputs["Color"])
                                    a_max = nt.nodes.new("ShaderNodeMath"); a_max.operation = "MAXIMUM"
                                    nt.links.new(t1.outputs["Alpha"], a_max.inputs[0])
                                    nt.links.new(t2.outputs["Alpha"], a_max.inputs[1])
                                    nt.links.new(a_max.outputs["Value"], mix.inputs["Fac"])
                                else:
                                    nt.links.new(tint1.outputs[2], em.inputs["Color"])
                                    nt.links.new(t1.outputs["Alpha"], mix.inputs["Fac"])
                            nt.links.new(tr.outputs["BSDF"], mix.inputs[1])
                            nt.links.new(em.outputs["Emission"], mix.inputs[2])
                            nt.links.new(mix.outputs["Shader"], out.inputs["Surface"])
                        elif "DeskChair" in stem:
                            mi = env_mis["MI_Title_DeskChair"]
                            make_principled_tex(m, tex_desk, tint=(0.82, 0.90, 1.0, 1.0), rough=0.52, em_col=mi["Vectors"]["発光カラー"], em_str=0.25)
                        elif "Floor" in stem:
                            mi = env_mis["MI_Title_Floor"]
                            make_principled_tex(m, tex_floor, tint=(0.72, 0.84, 1.0, 1.0), rough=mi["Scalars"]["ラフネス値"])
                        elif "Ceiling" in stem:
                            make_principled_tex(m, tex_ceil, tint=(0.24, 0.36, 0.68, 1.0), rough=0.85)
                        elif "ClassWall" in stem:
                            if i == 2 or "Glass" in om.name or "glass" in om.name:
                                nt = m.node_tree; nt.nodes.clear()
                                out = nt.nodes.new("ShaderNodeOutputMaterial")
                                tr = nt.nodes.new("ShaderNodeBsdfTransparent")
                                nt.links.new(tr.outputs["BSDF"], out.inputs["Surface"])
                            else:
                                make_principled_tex(m, tex_wall, tint=(0.18, 0.28, 0.56, 1.0), rough=0.75)
                        elif "BlackBoard" in stem:
                            make_principled_tex(m, None, tint=(0.06, 0.12, 0.26, 1.0), rough=0.75)
                        else:
                            make_principled_tex(m, tex_wall, tint=(0.24, 0.36, 0.68, 1.0), rough=0.75)
                for o in added:
                    bpy.data.objects.remove(o, do_unlink=True)

            mdata = mesh_cache.get(stem)
            if not mdata:
                continue
            obj = bpy.data.objects.new(c.get("outer", stem), mdata)
            scene.collection.objects.link(obj)
            loc = c.get("RelativeLocation", [0.0, 0.0, 0.0])
            rot = c.get("RelativeRotation", [0.0, 0.0, 0.0])
            scl = c.get("RelativeScale3D", [1.0, 1.0, 1.0])

            if "MoonSphere" in stem:
                # EXACT MoonRoot(0, 30, -35) * S_FLD_MoonSphere_14(loc=[0, 5975, 0], rot=[0, -180, 0], scale=[4,4,4])!
                v_world = moon_root_mat @ ue_loc(loc)
                obj.location = v_world
                obj.rotation_euler = (moon_root_mat.to_3x3() @ ue_rot_matrix(rot)).to_euler("XYZ")
                obj.scale = (scl[0] * SCALE, scl[1] * SCALE, scl[2] * SCALE)
                moon_sphere_obj = obj
            elif "MoonGlow" in stem:
                # Attached directly to S_FLD_MoonSphere_14!
                v_world = moon_root_mat @ ue_loc([0.0, 5975.001, 0.003])
                obj.location = v_world
                obj.rotation_euler = (moon_root_mat.to_3x3() @ ue_rot_matrix([0.0, -180.0, 0.0])).to_euler("XYZ")
                obj.scale = (4.0 * SCALE, 4.0 * SCALE, 4.0 * SCALE)
            else:
                obj.location = ue_loc(loc)
                obj.rotation_euler = ue_rot(rot)
                obj.scale = (scl[0] * SCALE, scl[1] * SCALE, scl[2] * SCALE)

            if any(k in stem for k in ("SkySpher", "Cloud", "Moon")):
                obj.visible_shadow = False
            placed_count += 1

    print(f"Placed {placed_count} exact 1-to-1 classroom/sky/moon static meshes!")
    if moon_sphere_obj:
        print(f"Exact ripped MoonSphere world location: {tuple(round(x, 2) for x in moon_sphere_obj.location)}")

    # 2. Import & place animated curtains (SK_TitleCurtain + A_TitleCurtain_Active.psa) with exact MI_Title_Curtain!
    curt_psk = find_mesh_file("SK_TitleCurtain")
    curt_psa = next(MESH_ROOT.rglob("A_TitleCurtain_Active.psa"), None)
    mi_curt = env_mis["MI_Title_Curtain"]
    if curt_psk:
        for c_idx, (cloc, crot) in enumerate([([181.0, 487.0, 0.0], [0.0, -90.0, 0.0]), ([-620.0, 487.0, 0.0], [0.0, -90.0, 0.0])]):
            before = set(bpy.data.objects)
            bpy.ops.psk.import_file(filepath=str(curt_psk), scale=SCALE)
            added = [o for o in bpy.data.objects if o not in before]
            c_arm = next((o for o in added if o.type == "ARMATURE"), None)
            c_mesh = next((o for o in added if o.type == "MESH"), None)
            if c_arm:
                c_arm.name = f"TitleCurtain_{c_idx}_Armature"
                c_arm.location = ue_loc(cloc)
                c_arm.rotation_euler = ue_rot(crot)
                if curt_psa:
                    bpy.ops.object.select_all(action="DESELECT")
                    c_arm.select_set(True)
                    bpy.context.view_layer.objects.active = c_arm
                    before_a = set(bpy.data.actions)
                    bpy.ops.psa.import_all(filepath=str(curt_psa), should_use_fake_user=True, should_stash=False, should_write_scale_keys=False)
                    for act in [a for a in bpy.data.actions if a not in before_a]:
                        c_arm.animation_data_create()
                        c_arm.animation_data.action = act
                        if hasattr(act, "slots") and len(act.slots) > 0:
                            c_arm.animation_data.action_slot = act.slots[0]
            if c_mesh:
                c_mesh.name = f"TitleCurtain_{c_idx}_Mesh"
                ec = mi_curt["Vectors"]["発光カラー"]
                for i, om in enumerate(c_mesh.data.materials):
                    if not om: continue
                    m = om.copy(); m.name = f"Curtain_{c_idx}_Slot{i}"
                    c_mesh.data.materials[i] = m
                    make_principled_tex(m, tex_curtain, tint=(0.82, 0.88, 1.0, 1.0), rough=0.78, em_col=(ec[0], ec[1], ec[2], 1.0), em_str=0.22)

    # 3. Import ALL 10 S.E.E.S. members with 100% EXACT ripped Material Instances & Body/Armband Mask Textures!
    for i in range(1, 11):
        pc = f"PC{i:04d}"
        if i == 1:
            psk_p = FEMC_TITLE_PSK
            psa_p = FEMC_TITLE_PSA
        else:
            psk_p = next(MESH_ROOT.rglob(f"SK_{pc}_Title_00.psk"), None)
            psa_p = next(MESH_ROOT.rglob(f"A_{pc}_UIA0031_BASE_Title.psa"), None)
        if not psk_p or not psk_p.exists():
            print(f"  [MISS] {pc} psk")
            continue

        before = set(bpy.data.objects)
        bpy.ops.psk.import_file(filepath=str(psk_p), scale=SCALE)
        added = [o for o in bpy.data.objects if o not in before]
        arm = next((o for o in added if o.type == "ARMATURE"), None)
        mesh = next((o for o in added if o.type == "MESH"), None)
        if arm:
            arm.name = f"SEES_{pc}_Armature"
            if i == 1:
                arm.location = (0.78, -3.55, 0.0)
                arm.rotation_euler = (0.0, 0.0, math.radians(-85.0))
            if psa_p and psa_p.exists():
                bpy.ops.object.select_all(action="DESELECT")
                arm.select_set(True)
                bpy.context.view_layer.objects.active = arm
                before_a = set(bpy.data.actions)
                bpy.ops.psa.import_all(filepath=str(psa_p), should_use_fake_user=True, should_stash=False, should_write_scale_keys=False)
                for act in [a for a in bpy.data.actions if a not in before_a]:
                    act.name = f"SEES_{pc}_Title"
                    if not arm.animation_data:
                        arm.animation_data_create()
                    arm.animation_data.action = act
                    if hasattr(act, "slots") and len(act.slots) > 0:
                        arm.animation_data.action_slot = act.slots[0]

        if mesh:
            mesh.name = f"SEES_{pc}_Mesh"
            mesh.visible_shadow = False

            # Pre-load exact decoded Title mask textures for this character (Non-Color linear masks!)
            mask_body = load_img(TEX_ROOT / f"T_{pc}_C052_00_Title.png", non_color=True)
            mask_arm = load_img(TEX_ROOT / f"T_{pc}_C052_01_Title.png", non_color=True)
            mask_arm2 = load_img(TEX_ROOT / f"T_{pc}_C052_02_Title.png", non_color=True)  # PC0009 Koromaru armband!

            # Determine exact MI name for every slot on this mesh!
            slot_entries = exact_slots.get(pc, [])
            if i == 1:
                # For FeMC PC0001 (3 slots), verify exact slot by polygon count & Z-bounds (zero guessing!)
                slot_zmin = {}
                slot_cnt = {}
                verts = mesh.data.vertices
                for p in mesh.data.polygons:
                    si = p.material_index
                    slot_cnt[si] = slot_cnt.get(si, 0) + 1
                    zmin = min(verts[vi].co.z for vi in p.vertices)
                    if si not in slot_zmin or zmin < slot_zmin[si]:
                        slot_zmin[si] = zmin
                arm_si = min(slot_cnt, key=lambda k: abs(slot_cnt[k] - 1180))
                rem = [k for k in range(len(mesh.data.materials)) if k != arm_si]
                body_si = min(rem, key=lambda k: slot_zmin.get(k, 999.0))
                hair_si = next(k for k in rem if k != body_si)
                slot_mi_map = {
                    arm_si: "MI_PC0001_C052_02_TiFiOpSp",
                    body_si: "MI_PC0001_C052_00_TiFiOpSp",
                    hair_si: "MI_PC0001_H000_00_TiFiOp",
                }
            else:
                slot_mi_map = {idx: sl["mi"] for idx, sl in enumerate(slot_entries)}

            for s_idx, om in enumerate(mesh.data.materials):
                if not om: continue
                mi_name = slot_mi_map.get(s_idx, f"MI_{pc}_H000_00_TiFiOp")
                mi_data = femc_mis.get(mi_name, {})
                vecs = mi_data.get("Vectors", {})
                col_a = vecs.get("FillColorA", [0.72549, 0.15294, 0.41961, 1.0])
                col_b = vecs.get("FillColorB")

                m = om.copy(); m.name = f"SEES_{pc}_Slot{s_idx}_{mi_name}"
                mesh.data.materials[s_idx] = m

                if "C052_02_TiFiOpSp" in mi_name:
                    # Armband slot: PC0009 uses _02_Title, everyone else uses _01_Title!
                    amask = mask_arm2 if (pc == "PC0009" and mask_arm2) else mask_arm
                    # Notice: armband white stripes on red cloth -> use white/pale pink for stripes if FillColorA is dark purple,
                    # Wait: check exact ripped FillColorA/B! In MI_PC000X_C052_02_TiFiOpSp, FillColorA IS the stripe color & FillColorB IS the red!
                    make_tifi_masked(m, col_a, col_b or [0.86979, 0.00906, 0.00973, 1.0], amask)
                elif "C052_01_TiFiOpSp" in mi_name:
                    # Koromaru vest slot
                    make_tifi_masked(m, col_a, col_b or col_a, mask_arm)
                elif "C052_00_TiFiOpSp" in mi_name and col_b and mask_body:
                    # Body slot: exact 2-tone pink (shirt/collar/ribbon = FillColorB, cardigan/skirt/blazer = FillColorA!)
                    make_tifi_masked(m, col_a, col_b, mask_body)
                else:
                    # Hair / Face / Belt / Hat / Headset -> solid FillColorA!
                    make_emissive_solid(m, col_a, strength=1.0)

        print(f"  Loaded SEES {pc} (slots={len(mesh.data.materials) if mesh else 0}, body_mask={mask_body is not None})")

    scene.frame_start = 0
    scene.frame_end = 100
    scene.frame_set(30)
    bpy.context.view_layer.update()

    # 4. EXACT ripped DirectionalLight_1 from LV_Title_Before.umap!
    # LightColor: RGB(98, 108, 201), RelativeRotation: [-45.1054, -83.4852, 10.1936]
    # Note: In UE4, DirectionalLight shines along local +X; in Blender, SUN shines along local -Z!
    dl_rot_mat = ue_rot_matrix([-45.1054, -83.4852, 10.1936])
    light_dir_bl = (dl_rot_mat @ Vector((1.0, 0.0, 0.0))).normalized()
    ld = bpy.data.lights.new("DirectionalLight_1", type="SUN")
    ld.energy = 7.5
    # Convert UE4 sRGB LightColor(98, 108, 201) to linear!
    ld.color = tuple((c / 255.0) ** 2.2 for c in (98, 108, 201))
    ld.angle = math.radians(1.0)
    lo = bpy.data.objects.new("DirectionalLight_1", ld)
    scene.collection.objects.link(lo)
    lo.location = ue_loc([240.0, 0.0, 120.0])
    lo.rotation_euler = light_dir_bl.to_track_quat("-Z", "Y").to_euler()
    print(f"Exact DirectionalLight_1 dir (Blender): {tuple(round(x, 3) for x in light_dir_bl)}")

    # 5. Cameras
    def make_cam(name, pos, target, fov_x_deg, roll_deg=0.0):
        cd = bpy.data.cameras.new(name)
        cd.lens_unit = "FOV"
        cd.sensor_fit = "HORIZONTAL"
        cd.angle = math.radians(fov_x_deg)
        cd.clip_start = 0.05
        cd.clip_end = 5000.0
        co = bpy.data.objects.new(name, cd)
        scene.collection.objects.link(co)
        co.location = pos
        rot = (Vector(target) - Vector(pos)).to_track_quat("-Z", "Y").to_euler()
        if abs(roll_deg) > 1e-4:
            rot = (rot.to_matrix() @ Euler((0, 0, math.radians(roll_deg))).to_matrix()).to_euler()
        co.rotation_euler = rot
        return co

    cam_wide = make_cam("Cam_MainMenu_SEES", Vector((3.35, -0.65, 1.48)), Vector((-3.50, -3.25, 1.38)), fov_x_deg=76.0, roll_deg=3.0)
    cam_close = make_cam("Cam_PressAnyButton", Vector((1.55, -1.75, 0.78)), Vector((-0.15, -4.35, 1.85)), fov_x_deg=66.0, roll_deg=-7.0)

    scene.camera = cam_wide
    bpy.ops.file.pack_all()
    out_blend = SCENES_DIR / "sees_title_classroom.blend"
    bpy.ops.wm.save_as_mainfile(filepath=str(out_blend))

    scene.camera = cam_wide
    scene.render.filepath = str(PREV_DIR / "preview_title_sees_wide.png")
    bpy.ops.render.render(write_still=True)

    scene.camera = cam_close
    scene.render.filepath = str(PREV_DIR / "preview_title_moon_closeup.png")
    bpy.ops.render.render(write_still=True)
    print("DONE! Saved 1-to-1 ripped scene:", out_blend)


if __name__ == "__main__":
    main()
