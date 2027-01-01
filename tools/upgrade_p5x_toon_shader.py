"""
Non-destructively upgrades assets/kotone_3d/scenes/kotone_p5x_animator.blend
(preserving 100% of the user's pose, keyframes, visibility, and Bone Collections!)
from grey PBR Principled BSDF to authentic P5X / P3R EEVEE Anime Toon Shading:
  - Eyes: 100% bright unlit Emission (zero dark socket shadows)
  - Face: Flat warm-lit 2-tone cel shader (warm peach shadow, zero grey PBR shading)
  - Hair / Body / Armband / Holster: Crisp 2-tone cel ramp + normal maps + subtle rim
  - Crisp thin Inverted-Hull anime ink outline (Solidify + Flip Normals + Backface Culling)

Renders full-body & face close-up previews of the user's exact pose!
"""
import math
import shutil
from pathlib import Path
import bpy
from mathutils import Vector

BLEND = Path(r"c:\P3R linux port\assets\kotone_3d\scenes\kotone_p5x_animator.blend")
BACKUP = Path(r"C:\Users\drio6\.gemini\antigravity\brain\e77ad61a-1d4e-4b93-9e3f-6ec99577238d\scratch\kotone_p5x_animator_backup.blend")
PREV_FULL = Path(r"c:\P3R linux port\assets\kotone_3d\scenes\previews\preview_p5x_kotone.png")
PREV_FACE = Path(r"c:\P3R linux port\assets\kotone_3d\scenes\previews\preview_p5x_kotone_face.png")

shutil.copy2(BLEND, BACKUP)


def find_existing_images(mat):
    """Extracts already-packed BaseColor and Normal images from a material's existing node tree."""
    bc_img = None
    nm_img = None
    if mat and mat.node_tree:
        for n in mat.node_tree.nodes:
            if n.type == "TEX_IMAGE" and n.image:
                iname = n.image.name.lower()
                if "_nm" in iname:
                    nm_img = n.image
                else:
                    bc_img = n.image
    return bc_img, nm_img


def make_unlit_eye(mat, bc_img):
    mat.use_backface_culling = False
    nt = mat.node_tree; nt.nodes.clear()
    out = nt.nodes.new("ShaderNodeOutputMaterial")
    em = nt.nodes.new("ShaderNodeEmission")
    em.inputs["Strength"].default_value = 1.02
    if bc_img:
        t = nt.nodes.new("ShaderNodeTexImage"); t.image = bc_img
        nt.links.new(t.outputs["Color"], em.inputs["Color"])
    nt.links.new(em.outputs["Emission"], out.inputs["Surface"])


def make_anime_cel(mat, bc_img, nm_img, shadow_tint, ramp_lo=0.30, ramp_hi=0.38, lit_boost=1.0, rim_strength=0.0):
    mat.use_backface_culling = False
    nt = mat.node_tree; nt.nodes.clear()
    out = nt.nodes.new("ShaderNodeOutputMaterial")

    # Diffuse BSDF -> Shader to RGB -> Crisp Anime Cel Ramp
    diff = nt.nodes.new("ShaderNodeBsdfDiffuse")
    diff.inputs["Color"].default_value = (1.0, 1.0, 1.0, 1.0)
    if nm_img:
        tn = nt.nodes.new("ShaderNodeTexImage"); tn.image = nm_img
        nmap = nt.nodes.new("ShaderNodeNormalMap"); nmap.inputs["Strength"].default_value = 0.45
        nt.links.new(tn.outputs["Color"], nmap.inputs["Color"])
        nt.links.new(nmap.outputs["Normal"], diff.inputs["Normal"])

    s2rgb = nt.nodes.new("ShaderNodeShaderToRGB")
    nt.links.new(diff.outputs["BSDF"], s2rgb.inputs["Shader"])

    ramp = nt.nodes.new("ShaderNodeValToRGB")
    ramp.color_ramp.elements[0].position = ramp_lo
    ramp.color_ramp.elements[0].color = (0.0, 0.0, 0.0, 1.0)
    ramp.color_ramp.elements[1].position = ramp_hi
    ramp.color_ramp.elements[1].color = (1.0, 1.0, 1.0, 1.0)
    nt.links.new(s2rgb.outputs["Color"], ramp.inputs["Fac"])

    em = nt.nodes.new("ShaderNodeEmission")
    em.inputs["Strength"].default_value = lit_boost

    if bc_img:
        t = nt.nodes.new("ShaderNodeTexImage"); t.image = bc_img
        # Shadow color = BaseColor * shadow_tint
        sh_mul = nt.nodes.new("ShaderNodeMix"); sh_mul.data_type = "RGBA"; sh_mul.blend_type = "MULTIPLY"
        sh_mul.inputs[0].default_value = 1.0
        sh_mul.inputs[7].default_value = shadow_tint
        nt.links.new(t.outputs["Color"], sh_mul.inputs[6])

        # Mix(Shadow, Lit, CelRamp)
        cel_mix = nt.nodes.new("ShaderNodeMix"); cel_mix.data_type = "RGBA"
        nt.links.new(ramp.outputs["Color"], cel_mix.inputs[0])
        nt.links.new(sh_mul.outputs[2], cel_mix.inputs[6])
        nt.links.new(t.outputs["Color"], cel_mix.inputs[7])

        if rim_strength > 0.0:
            lw = nt.nodes.new("ShaderNodeLayerWeight"); lw.inputs["Blend"].default_value = 0.22
            rm_ramp = nt.nodes.new("ShaderNodeValToRGB")
            rm_ramp.color_ramp.elements[0].position = 0.55; rm_ramp.color_ramp.elements[0].color = (0.0, 0.0, 0.0, 1.0)
            rm_ramp.color_ramp.elements[1].position = 0.72; rm_ramp.color_ramp.elements[1].color = (1.0, 1.0, 1.0, 1.0)
            nt.links.new(lw.outputs["Facing"], rm_ramp.inputs["Fac"])

            rim_add = nt.nodes.new("ShaderNodeMix"); rim_add.data_type = "RGBA"; rim_add.blend_type = "ADD"
            rim_add.inputs[7].default_value = (rim_strength, rim_strength * 0.92, rim_strength * 0.88, 1.0)
            nt.links.new(rm_ramp.outputs["Color"], rim_add.inputs[0])
            nt.links.new(cel_mix.outputs[2], rim_add.inputs[6])
            nt.links.new(rim_add.outputs[2], em.inputs["Color"])
        else:
            nt.links.new(cel_mix.outputs[2], em.inputs["Color"])
    else:
        em.inputs["Color"].default_value = (1.0, 1.0, 1.0, 1.0)

    nt.links.new(em.outputs["Emission"], out.inputs["Surface"])


def get_or_create_ink_mat():
    mat = bpy.data.materials.get("P5X_Anime_Ink_Outline")
    if not mat:
        mat = bpy.data.materials.new("P5X_Anime_Ink_Outline")
    mat.use_nodes = True
    mat.use_backface_culling = True
    if hasattr(mat, "use_backface_culling_shadow"):
        mat.use_backface_culling_shadow = True
    nt = mat.node_tree; nt.nodes.clear()
    out = nt.nodes.new("ShaderNodeOutputMaterial")
    em = nt.nodes.new("ShaderNodeEmission")
    em.inputs["Color"].default_value = (0.032, 0.016, 0.018, 1.0)  # Deep warm anime ink brown-black
    em.inputs["Strength"].default_value = 1.0
    nt.links.new(em.outputs["Emission"], out.inputs["Surface"])
    return mat


def main():
    bpy.ops.wm.open_mainfile(filepath=str(BLEND))
    scene = bpy.context.scene
    scene.view_settings.view_transform = "Standard"
    scene.view_settings.look = "None"
    scene.render.engine = "BLENDER_EEVEE"

    ink_mat = get_or_create_ink_mat()

    for m_obj in [o for o in bpy.data.objects if o.type == "MESH"]:
        lo = m_obj.name.lower()
        # Strip any old ink slot / solidify before adding cleanly
        for mod in list(m_obj.modifiers):
            if mod.name == "P5X_InkOutline":
                m_obj.modifiers.remove(mod)

        # Upgrade base material (slot 0)
        if len(m_obj.data.materials) > 0 and m_obj.data.materials[0]:
            mat = m_obj.data.materials[0]
            bc_img, nm_img = find_existing_images(mat)
            if "eye" in lo:
                make_unlit_eye(mat, bc_img)
            elif "face" in lo:
                # Warm flat-lit anime face (almost zero grey shadow, soft warm peach tint on far side!)
                make_anime_cel(mat, bc_img, None, shadow_tint=(0.94, 0.78, 0.74, 1.0), ramp_lo=0.06, ramp_hi=0.14, lit_boost=1.02)
            elif "hair" in lo:
                # Warm chestnut cel hair + subtle anime rim highlight!
                make_anime_cel(mat, bc_img, None, shadow_tint=(0.66, 0.50, 0.46, 1.0), ramp_lo=0.22, ramp_hi=0.32, lit_boost=1.04, rim_strength=0.14)
            else:
                # Body, armband, holster, Evoker, weapons: crisp 2-tone cel + subtle rim
                make_anime_cel(mat, bc_img, nm_img, shadow_tint=(0.64, 0.60, 0.68, 1.0), ramp_lo=0.25, ramp_hi=0.35, lit_boost=1.02, rim_strength=0.08)

        # Add crisp thin inverted-hull ink outline to body, hair, face, armband, holster (NOT eyes!)
        if any(k in lo for k in ("body", "hair", "face", "armband", "holster")) and "holster gun" not in lo:
            # Ensure ink_mat is slot 1
            if len(m_obj.data.materials) < 2:
                m_obj.data.materials.append(ink_mat)
            else:
                m_obj.data.materials[1] = ink_mat
            mod = m_obj.modifiers.new("P5X_InkOutline", "SOLIDIFY")
            mod.thickness = 0.0014 if "face" in lo else 0.0020
            mod.offset = 1.0
            mod.use_flip_normals = True
            mod.material_offset = 1
            mod.use_rim = False

    # Aim KeyLight cleanly from front-top-left so face is warmly & evenly lit
    kl = bpy.data.objects.get("KeyLight")
    if kl:
        kl.data.energy = 3.0
        kl.data.color = (1.0, 0.98, 0.96)
        kl.rotation_euler = (math.radians(38), math.radians(-14), math.radians(26))

    # Save updated .blend (user's exact pose 100% preserved!)
    bpy.ops.wm.save_as_mainfile(filepath=str(BLEND))

    # Render full-body & close-up face previews using temporary camera (do NOT overwrite user's PreviewCam!)
    arm = bpy.data.objects.get("P5X_Kotone_Armature")
    head_pos = Vector((0.0, 0.0, 1.48))
    if arm and "head neck upper" in arm.pose.bones:
        pb = arm.pose.bones["head neck upper"]
        head_pos = arm.matrix_world @ pb.head + Vector((0.0, 0.0, 0.08))

    orig_cam = scene.camera
    cd = bpy.data.cameras.new("_TempQA")
    cd.lens = 75.0
    co = bpy.data.objects.new("_TempQA", cd)
    scene.collection.objects.link(co)
    scene.camera = co

    # 1. Full body preview
    scene.render.resolution_x = 1080
    scene.render.resolution_y = 1350
    co.location = Vector((-0.55, -2.55, 1.02))
    co.rotation_euler = (Vector((0.0, 0.0, 0.92)) - co.location).to_track_quat("-Z", "Y").to_euler()
    scene.render.filepath = str(PREV_FULL)
    bpy.ops.render.render(write_still=True)

    # 2. Close-up face preview
    scene.render.resolution_x = 960
    scene.render.resolution_y = 960
    co.location = head_pos + Vector((-0.24, -0.78, 0.02))
    co.rotation_euler = (head_pos - co.location).to_track_quat("-Z", "Y").to_euler()
    scene.render.filepath = str(PREV_FACE)
    bpy.ops.render.render(write_still=True)

    # Clean up temp camera & re-save? No, we already saved before creating _TempQA!
    print("DONE! Upgraded P5X anime toon shader + ink outline on:", BLEND)


if __name__ == "__main__":
    main()
