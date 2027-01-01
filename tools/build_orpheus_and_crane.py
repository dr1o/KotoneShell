"""
1. Updates kotone_skill_ui.blend with the EXACT P3R DT_BtlCommandSkillCameraTable
   HERO Crane camera (Height=130cm, Length=270cm, Pitch=-24deg, Yaw=33deg, Roll=-18deg)
   and renders verification previews of SummonLoop, PersonaChange (Evoker flip), and SummonActStart (trigger pull).
2. Builds scenes/kotone_orpheus.blend with FeMC Reloaded's Female Orpheus (SK_Ps1001_010 +
   ps_orpheus_ham_t01_Col + all 7 ripped AnmBattle PSAs), plus builds scenes/kotone_orpheus_holo.blend
   (translucent cyan-pink Persona summon hologram shader), and renders verification previews.
3. Renders iridescent 3D glass shard sprites from S_FX_Glass_00.pskx & S_FX_Glass_01.pskx
   into assets/kotone_3d/vfx/ for 144 FPS QML Evoker shatter bursts!
"""
import math
from pathlib import Path
import bpy
import addon_utils
from mathutils import Euler, Vector

ROOT = Path(r"c:\P3R linux port\assets\kotone_3d")
SCENES = ROOT / "scenes"
PREV = SCENES / "previews"
VFX_DIR = ROOT / "vfx"
OR_PSK = ROOT / "orpheus" / "psk" / "Xrd777" / "Characters" / "Persona" / "Ps1001_010" / "Models" / "SK_Ps1001_010.psk"
OR_PSA_DIR = ROOT / "orpheus" / "psa" / "Xrd777" / "Characters" / "Persona" / "Ps1001_010" / "AnmBattle"
OR_TEX_DIR = ROOT / "orpheus" / "textures"
VFX_MESH_DIR = Path(r"C:\Users\drio6\.gemini\antigravity\brain\e77ad61a-1d4e-4b93-9e3f-6ec99577238d\scratch\vfx_meshes\Xrd777\Effects\Meshes\StaticMesh")

SCALE = 0.01


def eval_mesh_bbox(mesh_obj):
    dg = bpy.context.evaluated_depsgraph_get()
    ev = mesh_obj.evaluated_get(dg)
    m = ev.to_mesh()
    pts = [ev.matrix_world @ v.co for v in m.vertices]
    ev.to_mesh_clear()
    c = sum(pts, Vector((0, 0, 0))) / max(1, len(pts))
    mn = Vector((min(p.x for p in pts), min(p.y for p in pts), min(p.z for p in pts)))
    mx = Vector((max(p.x for p in pts), max(p.y for p in pts), max(p.z for p in pts)))
    return c, mn, mx


def add_camera(scene, name, pos, target, fov_deg=38.0, shift_x=0.0, shift_y=0.0, roll_deg=0.0):
    cd = bpy.data.cameras.new(name)
    cd.lens_unit = "FOV"
    cd.angle = math.radians(fov_deg)
    cd.shift_x = shift_x
    cd.shift_y = shift_y
    co = bpy.data.objects.new(name, cd)
    scene.collection.objects.link(co)
    co.location = pos
    rot = (Vector(target) - Vector(pos)).to_track_quat("-Z", "Y").to_euler()
    if abs(roll_deg) > 1e-4:
        rot = (rot.to_matrix() @ Euler((0, 0, math.radians(roll_deg))).to_matrix()).to_euler()
    co.rotation_euler = rot
    scene.camera = co
    return co


def update_skill_ui_crane():
    """Applies exact DT_BtlCommandSkillCameraTable HERO crane rig to kotone_skill_ui.blend."""
    blend_path = SCENES / "kotone_skill_ui.blend"
    bpy.ops.wm.open_mainfile(filepath=str(blend_path))
    scene = bpy.context.scene
    scene.view_settings.view_transform = "Standard"
    scene.render.film_transparent = True
    scene.render.dither_intensity = 0.0

    # Remove old SkillUICam
    for o in list(bpy.data.objects):
        if o.type == "CAMERA":
            bpy.data.objects.remove(o, do_unlink=True)

    b_mesh = bpy.data.objects.get("Kotone_BattleBody_Mesh")
    scene.frame_set(15)
    bpy.context.view_layer.update()
    bc, bmn, bmx = eval_mesh_bbox(b_mesh)

    # Exact DT_BtlCommandSkillCameraTable -> HERO:
    # CameraHeight=130cm (1.30m), CraneLength=270cm (2.70m), CranePitch=-24deg, CraneYaw=33deg, CameraRoll=-18deg
    height = 1.30
    length = 2.70
    pitch = math.radians(-24.0)
    yaw = math.radians(33.0)
    # Crane arm extends from pivot (bc.x, bc.y, bmn.z + height) out toward front-right (-Y, +X) and down (-24 deg)
    cam_pos = Vector((
        bc.x + length * math.cos(pitch) * math.sin(yaw),
        bc.y - length * math.cos(pitch) * math.cos(yaw),
        bmn.z + height + length * math.sin(pitch),
    ))
    # Aim slightly above chest (1.28m) so head + raised/flipping Evoker stay well inside frame with -18deg Dutch roll!
    target = Vector((bc.x - 0.05, bc.y, bmn.z + 1.24))
    add_camera(scene, "SkillUICam_HERO_Crane", cam_pos, target, fov_deg=34.0, shift_x=0.04, shift_y=0.02, roll_deg=-18.0)

    bpy.ops.wm.save_as_mainfile(filepath=str(blend_path))

    # Render quick preview
    scene.render.resolution_x = 810
    scene.render.resolution_y = 990
    scene.render.filepath = str(PREV / "preview_skill_crane.png")
    bpy.ops.render.render(write_still=True)
    print("Updated kotone_skill_ui.blend with exact HERO Crane camera!")


def build_orpheus_scenes():
    """Builds both Full-Color and Hologram scenes for FeMC Reloaded's Female Orpheus (SK_Ps1001_010)."""
    for mode in ("color", "holo"):
        bpy.ops.wm.read_factory_settings(use_empty=True)
        addon_utils.enable("bl_ext.blender_org.io_scene_psk_psa")
        scene = bpy.context.scene
        scene.view_settings.view_transform = "Standard"
        scene.view_settings.look = "None"
        scene.render.engine = "BLENDER_EEVEE"
        scene.render.fps = 30
        scene.render.film_transparent = True
        scene.render.dither_intensity = 0.0
        scene.render.image_settings.file_format = "PNG"

        before = set(bpy.data.objects)
        bpy.ops.psk.import_file(filepath=str(OR_PSK), scale=SCALE)
        added = [o for o in bpy.data.objects if o not in before]
        arm = next((o for o in added if o.type == "ARMATURE"), None)
        mesh = next((o for o in added if o.type == "MESH"), None)
        arm.name = "OrpheusF_Armature"
        mesh.name = "OrpheusF_Mesh"

        # Load FeMC's Female Orpheus texture (ps_orpheus_ham_t01_Col.png preferred, fallback T_Ps1001_010_00_Col.png)
        tex_path = OR_TEX_DIR / "ps_orpheus_ham_t01_Col.png"
        if not tex_path.exists():
            tex_path = OR_TEX_DIR / "T_Ps1001_010_00_Col.png"
        img = bpy.data.images.load(str(tex_path), check_existing=True)
        img.alpha_mode = "NONE"

        # Inspect material slot face counts to detect outline shells
        counts = [0] * len(mesh.data.materials)
        for p in mesh.data.polygons:
            counts[p.material_index] += 1
        print(f"OrpheusF ({mode}) material slots ({len(counts)}):", [(i, m.name if m else None, counts[i]) for i, m in enumerate(mesh.data.materials)])

        seen = {}
        for i, om in enumerate(mesh.data.materials):
            if not om:
                continue
            m = om.copy()
            m.name = f"OrpheusF_{mode}_Slot{i}"
            mesh.data.materials[i] = m
            nt = m.node_tree
            nt.nodes.clear()
            out = nt.nodes.new("ShaderNodeOutputMaterial")

            is_outline = (counts[i] > 0 and counts[i] in seen) or ("Ol" in om.name)
            if counts[i] > 0 and counts[i] not in seen:
                seen[counts[i]] = i

            if mode == "color":
                if is_outline:
                    m.use_backface_culling = True
                    em = nt.nodes.new("ShaderNodeEmission")
                    em.inputs["Color"].default_value = (0.04, 0.015, 0.03, 1.0)
                    em.inputs["Strength"].default_value = 1.0
                    nt.links.new(em.outputs["Emission"], out.inputs["Surface"])
                else:
                    m.use_backface_culling = False
                    bsdf = nt.nodes.new("ShaderNodeBsdfPrincipled")
                    bsdf.inputs["Roughness"].default_value = 0.55
                    if "Specular IOR Level" in bsdf.inputs:
                        bsdf.inputs["Specular IOR Level"].default_value = 0.25
                    tex = nt.nodes.new("ShaderNodeTexImage")
                    tex.image = img
                    nt.links.new(tex.outputs["Color"], bsdf.inputs["Base Color"])
                    if "Emission Color" in bsdf.inputs:
                        nt.links.new(tex.outputs["Color"], bsdf.inputs["Emission Color"])
                        bsdf.inputs["Emission Strength"].default_value = 0.14
                    nt.links.new(bsdf.outputs["BSDF"], out.inputs["Surface"])
            else:
                # Translucent Cyan-Pink P3R Persona Summon Hologram (Fresnel rim + halftone/glow!)
                if is_outline:
                    m.use_backface_culling = True
                    tr = nt.nodes.new("ShaderNodeBsdfTransparent")
                    nt.links.new(tr.outputs["BSDF"], out.inputs["Surface"])
                else:
                    m.use_backface_culling = False
                    lw = nt.nodes.new("ShaderNodeLayerWeight")
                    lw.inputs["Blend"].default_value = 0.42
                    ramp = nt.nodes.new("ShaderNodeValToRGB")
                    # Deep glowing Persona blue-cyan core -> electric cyan-pink rim!
                    ramp.color_ramp.elements[0].position = 0.0
                    ramp.color_ramp.elements[0].color = (0.06, 0.35, 1.0, 1.0)
                    e_mid = ramp.color_ramp.elements.new(0.55)
                    e_mid.color = (0.20, 0.88, 1.0, 1.0)
                    ramp.color_ramp.elements[2].position = 0.88
                    ramp.color_ramp.elements[2].color = (1.0, 0.42, 0.78, 1.0)
                    nt.links.new(lw.outputs["Facing"], ramp.inputs["Fac"])

                    em = nt.nodes.new("ShaderNodeEmission")
                    em.inputs["Strength"].default_value = 1.6
                    nt.links.new(ramp.outputs["Color"], em.inputs["Color"])

                    tr = nt.nodes.new("ShaderNodeBsdfTransparent")
                    mix = nt.nodes.new("ShaderNodeMixShader")
                    # Semi-transparent center (0.52), bright opaque rim (0.95)
                    mr = nt.nodes.new("ShaderNodeMapRange")
                    mr.inputs["From Min"].default_value = 0.0
                    mr.inputs["From Max"].default_value = 1.0
                    mr.inputs["To Min"].default_value = 0.50
                    mr.inputs["To Max"].default_value = 0.96
                    nt.links.new(lw.outputs["Facing"], mr.inputs["Value"])
                    nt.links.new(mr.outputs["Result"], mix.inputs["Fac"])
                    nt.links.new(tr.outputs["BSDF"], mix.inputs[1])
                    nt.links.new(em.outputs["Emission"], mix.inputs[2])
                    nt.links.new(mix.outputs["Shader"], out.inputs["Surface"])

        # Import all 7 Orpheus AnmBattle PSAs (default active = BTL0008_BASE_Magic lyre-strum summon!)
        bpy.ops.object.select_all(action="DESELECT")
        arm.select_set(True)
        bpy.context.view_layer.objects.active = arm
        active_act = None
        for psa_path in sorted(OR_PSA_DIR.glob("*.psa")):
            before_a = set(bpy.data.actions)
            bpy.ops.psa.import_all(
                filepath=str(psa_path),
                should_use_fake_user=True,
                should_stash=False,
                should_write_scale_keys=False,
            )
            for a in [x for x in bpy.data.actions if x not in before_a]:
                a.name = f"{arm.name}_{psa_path.stem}"
                if "BTL0008_BASE_Magic" in psa_path.stem:
                    active_act = a
        if active_act:
            if not arm.animation_data:
                arm.animation_data_create()
            arm.animation_data.action = active_act
            if hasattr(active_act, "slots") and len(active_act.slots) > 0:
                arm.animation_data.action_slot = active_act.slots[0]

        scene.frame_start = 0
        scene.frame_end = int(active_act.frame_range[1]) if active_act else 60
        scene.frame_set(min(25, scene.frame_end))
        bpy.context.view_layer.update()

        oc, omn, omx = eval_mesh_bbox(mesh)
        h = max(0.5, omx.z - omn.z)
        print(f"OrpheusF ({mode}) bbox:", omn, omx, "h=", h)
        target = Vector((oc.x, oc.y, omn.z + h * 0.50))
        cam_pos = Vector((oc.x - h * 0.55, oc.y - h * 1.48, omn.z + h * 0.48))
        add_camera(scene, "OrpheusCam", cam_pos, target, fov_deg=42.0, roll_deg=-6.0)

        if mode == "color":
            def add_area(name, energy, color, loc):
                ld = bpy.data.lights.new(name, type="AREA")
                ld.energy = energy; ld.color = color; ld.size = 2.5
                lo = bpy.data.objects.new(name, ld)
                scene.collection.objects.link(lo)
                lo.location = loc
                lo.rotation_euler = (target - Vector(loc)).to_track_quat("-Z", "Y").to_euler()
            add_area("Key", 240.0, (1.0, 0.96, 0.98), (oc.x + 2.0, oc.y - 2.6, omn.z + h * 0.9))
            add_area("PinkRim", 380.0, (1.0, 0.25, 0.62), (oc.x - 2.2, oc.y + 1.8, omn.z + h * 0.85))
            add_area("CyanFill", 220.0, (0.20, 0.80, 1.0), (oc.x - 2.0, oc.y - 1.6, omn.z + h * 0.4))

        bpy.ops.file.pack_all()
        out_b = SCENES / (f"kotone_orpheus_{mode}.blend")
        bpy.ops.wm.save_as_mainfile(filepath=str(out_b))
        scene.render.resolution_x = 760
        scene.render.resolution_y = 920
        scene.render.filepath = str(PREV / f"preview_orpheus_{mode}.png")
        bpy.ops.render.render(write_still=True)
        print("Built:", out_b)


def render_glass_shard_sprites():
    """Renders 6 iridescent P3R glass shard sprites from S_FX_Glass_00.pskx & S_FX_Glass_01.pskx into assets/kotone_3d/vfx/."""
    VFX_DIR.mkdir(parents=True, exist_ok=True)
    for idx, (mname, rots) in enumerate([
        ("S_FX_Glass_00.pskx", [(20, 35, 10), (75, 120, 45), (140, 200, 80)]),
        ("S_FX_Glass_01.pskx", [(15, 50, 25), (90, 160, 60), (160, 260, 15)]),
    ]):
        mp = VFX_MESH_DIR / mname
        if not mp.exists():
            continue
        bpy.ops.wm.read_factory_settings(use_empty=True)
        addon_utils.enable("bl_ext.blender_org.io_scene_psk_psa")
        scene = bpy.context.scene
        scene.view_settings.view_transform = "Standard"
        scene.render.engine = "BLENDER_EEVEE"
        scene.render.film_transparent = True
        scene.render.dither_intensity = 0.0
        scene.render.resolution_x = 192
        scene.render.resolution_y = 192

        before = set(bpy.data.objects)
        bpy.ops.psk.import_file(filepath=str(mp), scale=SCALE)
        mesh = next((o for o in bpy.data.objects if o not in before and o.type == "MESH"), None)
        if not mesh:
            continue

        # Iridescent P3R Persona Summon glass shard shader (cyan/white/magenta Fresnel prism!)
        mat = bpy.data.materials.new("P3R_GlassShard")
        mat.use_nodes = True
        nt = mat.node_tree; nt.nodes.clear()
        out = nt.nodes.new("ShaderNodeOutputMaterial")
        lw = nt.nodes.new("ShaderNodeLayerWeight"); lw.inputs["Blend"].default_value = 0.55
        ramp = nt.nodes.new("ShaderNodeValToRGB")
        ramp.color_ramp.elements[0].position = 0.0; ramp.color_ramp.elements[0].color = (0.15, 0.72, 1.0, 1.0)
        e1 = ramp.color_ramp.elements.new(0.45); e1.color = (0.92, 0.98, 1.0, 1.0)
        ramp.color_ramp.elements[2].position = 0.85; ramp.color_ramp.elements[2].color = (1.0, 0.38, 0.78, 1.0)
        em = nt.nodes.new("ShaderNodeEmission"); em.inputs["Strength"].default_value = 1.35
        nt.links.new(lw.outputs["Facing"], ramp.inputs["Fac"])
        nt.links.new(ramp.outputs["Color"], em.inputs["Color"])
        nt.links.new(em.outputs["Emission"], out.inputs["Surface"])
        mesh.data.materials.clear()
        mesh.data.materials.append(mat)

        c, mn, mx = eval_mesh_bbox(mesh)
        rad = max(0.05, (mx - mn).length * 0.5)
        add_camera(scene, "ShardCam", c + Vector((0, -rad * 3.1, 0)), c, fov_deg=35.0)
        for r_i, (rx, ry, rz) in enumerate(rots):
            mesh.rotation_euler = (math.radians(rx), math.radians(ry), math.radians(rz))
            bpy.context.view_layer.update()
            scene.render.filepath = str(VFX_DIR / f"glass_shard_{idx * 3 + r_i:02d}.png")
            bpy.ops.render.render(write_still=True)
    print("Rendered 6 iridescent P3R glass shard sprites into:", VFX_DIR)


if __name__ == "__main__":
    update_skill_ui_crane()
    build_orpheus_scenes()
    render_glass_shard_sprites()
    print("ALL SCENES & SHARDS READY!")
