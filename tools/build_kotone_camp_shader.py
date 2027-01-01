"""
Applies the authentic Persona 3 Reload FeMC Camp Menu graphic cel-shader
(blown-out crisp white skin/uniform, warm peach cel-shadow bands, vivid
Kotone crimson-magenta hair & accents, crisp ink lashes, glowing eyes)
and aims the camera at the exact left-third close-up framing from P3R's
Camp menu. Saves assets/kotone_3d/kotone_camp_styled.blend and renders
a 1280x720 preview (both transparent PNG and a composite over P3R sunset-pink).
"""
import math
from pathlib import Path
import bpy
from mathutils import Vector

ROOT = Path(r"c:\P3R linux port\assets\kotone_3d")
SRC_BLEND = ROOT / "kotone_menu.blend"
OUT_BLEND = ROOT / "kotone_camp_styled.blend"
OUT_TRANSPARENT = ROOT / "kotone_camp_transparent.png"
OUT_PREVIEW = ROOT / "kotone_camp_preview.png"
TEX_DIR = ROOT / "textures"

bpy.ops.wm.open_mainfile(filepath=str(SRC_BLEND))

scene = bpy.context.scene
# Critical: Standard view transform keeps #FFFFFF pure white and neon magenta vivid (AgX muddies both!)
scene.view_settings.view_transform = "Standard"
scene.view_settings.look = "None"
scene.view_settings.exposure = 0.0

def load_img(name: str):
    p = TEX_DIR / name
    return bpy.data.images.load(str(p), check_existing=True) if p.exists() else None

face_img = load_img("aheeheehee.png")
eye_img = load_img("kotone_eye_col.png")
hair_img = load_img("kotone_hair_col.png")
body_img = load_img("T_PCFEMC_C002_00_Col.png")

def build_camp_toon_mat(mat, stops, back_cull=False):
    """Pure graphic Diffuse -> ShaderToRGB -> ColorRamp -> Emission shader."""
    mat.use_nodes = True
    mat.use_backface_culling = back_cull
    nt = mat.node_tree
    nt.nodes.clear()
    out = nt.nodes.new("ShaderNodeOutputMaterial")
    diff = nt.nodes.new("ShaderNodeBsdfDiffuse")
    diff.inputs["Color"].default_value = (1.0, 1.0, 1.0, 1.0)
    s2r = nt.nodes.new("ShaderNodeShaderToRGB")
    ramp = nt.nodes.new("ShaderNodeValToRGB")
    ramp.color_ramp.interpolation = "LINEAR"
    elems = ramp.color_ramp.elements
    while len(elems) > 2:
        elems.remove(elems[-1])
    for idx, (pos, col) in enumerate(stops):
        el = elems[idx] if idx < 2 else elems.new(pos)
        el.position = pos
        el.color = col
    em = nt.nodes.new("ShaderNodeEmission")
    em.inputs["Strength"].default_value = 1.0
    nt.links.new(diff.outputs["BSDF"], s2r.inputs["Shader"])
    nt.links.new(s2r.outputs["Color"], ramp.inputs["Fac"])
    nt.links.new(ramp.outputs["Color"], em.inputs["Color"])
    nt.links.new(em.outputs["Emission"], out.inputs["Surface"])

def build_face_camp_mat(mat, img):
    """Crisp white skin + warm peach shadow, preserving dark lashes/brows/mouth from face atlas."""
    mat.use_nodes = True
    mat.use_backface_culling = False
    nt = mat.node_tree
    nt.nodes.clear()
    out = nt.nodes.new("ShaderNodeOutputMaterial")

    # Lighting cel-ramp for skin (pure white lit, soft warm peach shadow)
    diff = nt.nodes.new("ShaderNodeBsdfDiffuse")
    diff.inputs["Color"].default_value = (1.0, 1.0, 1.0, 1.0)
    s2r = nt.nodes.new("ShaderNodeShaderToRGB")
    skin_ramp = nt.nodes.new("ShaderNodeValToRGB")
    skin_ramp.color_ramp.interpolation = "LINEAR"
    e0 = skin_ramp.color_ramp.elements[0]
    e0.position = 0.15
    e0.color = (0.96, 0.50, 0.32, 1.0)   # warm peach shadow (linear)
    e1 = skin_ramp.color_ramp.elements[1]
    e1.position = 0.24
    e1.color = (1.0, 0.995, 0.99, 1.0)   # blown-out P3R Camp white

    # Extract dark linework (lashes, brows, mouth crease) in LINEAR space (skin is >0.55, ink is <0.12)
    tex = nt.nodes.new("ShaderNodeTexImage")
    tex.image = img
    bw = nt.nodes.new("ShaderNodeRGBToBW")
    ink_ramp = nt.nodes.new("ShaderNodeValToRGB")
    ink_ramp.color_ramp.interpolation = "LINEAR"
    ie0 = ink_ramp.color_ramp.elements[0]
    ie0.position = 0.10
    ie0.color = (0.0, 0.0, 0.0, 1.0)     # dark ink mask
    ie1 = ink_ramp.color_ramp.elements[1]
    ie1.position = 0.22
    ie1.color = (1.0, 1.0, 1.0, 1.0)     # skin mask

    # Mix ink color (#14060C) with blown-out skin
    mix = nt.nodes.new("ShaderNodeMix")
    mix.data_type = "RGBA"
    mix.inputs[6].default_value = (0.04, 0.01, 0.02, 1.0)  # A = crisp ink black-plum

    em = nt.nodes.new("ShaderNodeEmission")
    em.inputs["Strength"].default_value = 1.0

    nt.links.new(diff.outputs["BSDF"], s2r.inputs["Shader"])
    nt.links.new(s2r.outputs["Color"], skin_ramp.inputs["Fac"])
    nt.links.new(tex.outputs["Color"], bw.inputs["Color"])
    nt.links.new(bw.outputs["Val"], ink_ramp.inputs["Fac"])
    nt.links.new(ink_ramp.outputs["Color"], mix.inputs[0])       # Factor
    nt.links.new(skin_ramp.outputs["Color"], mix.inputs[7])      # B = white/peach skin
    nt.links.new(mix.outputs[2], em.inputs["Color"])
    nt.links.new(em.outputs["Emission"], out.inputs["Surface"])

def build_eye_camp_mat(mat, img):
    """Bright unlit crimson/amber anime eyes that cut sharply through the white face."""
    mat.use_nodes = True
    mat.use_backface_culling = False
    nt = mat.node_tree
    nt.nodes.clear()
    out = nt.nodes.new("ShaderNodeOutputMaterial")
    tex = nt.nodes.new("ShaderNodeTexImage")
    tex.image = img
    hsv = nt.nodes.new("ShaderNodeHueSaturation")
    hsv.inputs["Hue"].default_value = 0.52       # slight warm golden-crimson shift
    hsv.inputs["Saturation"].default_value = 1.25
    hsv.inputs["Value"].default_value = 1.45
    em = nt.nodes.new("ShaderNodeEmission")
    em.inputs["Strength"].default_value = 1.05
    nt.links.new(tex.outputs["Color"], hsv.inputs["Color"])
    nt.links.new(hsv.outputs["Color"], em.inputs["Color"])
    nt.links.new(em.outputs["Emission"], out.inputs["Surface"])

def build_outline_mat(mat, color):
    mat.use_nodes = True
    mat.use_backface_culling = True
    nt = mat.node_tree
    nt.nodes.clear()
    out = nt.nodes.new("ShaderNodeOutputMaterial")
    em = nt.nodes.new("ShaderNodeEmission")
    em.inputs["Color"].default_value = color
    em.inputs["Strength"].default_value = 1.0
    nt.links.new(em.outputs["Emission"], out.inputs["Surface"])

def build_transparent_mat(mat):
    mat.use_nodes = True
    mat.use_backface_culling = True
    nt = mat.node_tree
    nt.nodes.clear()
    out = nt.nodes.new("ShaderNodeOutputMaterial")
    tr = nt.nodes.new("ShaderNodeBsdfTransparent")
    nt.links.new(tr.outputs["BSDF"], out.inputs["Surface"])

# Apply P3R Camp shaders across Body, Face, Hair
face_obj = bpy.data.objects["Kotone_Face"]
for i, mat in enumerate(face_obj.data.materials):
    if not mat:
        continue
    if i == 3:
        build_eye_camp_mat(mat, eye_img)
    elif i == 4:
        build_outline_mat(mat, (0.35, 0.05, 0.14, 1.0))  # thin crimson-plum jawline/nose ink
    elif i == 1:
        build_transparent_mat(mat)
    else:
        build_face_camp_mat(mat, face_img)

hair_obj = bpy.data.objects["Kotone_Hair"]
for i, mat in enumerate(hair_obj.data.materials):
    if not mat:
        continue
    if i == 3:
        build_outline_mat(mat, (0.45, 0.02, 0.16, 1.0))
    elif i == 2:
        build_transparent_mat(mat)
    else:
        # Vivid Kotone crimson-magenta hair (linear RGB -> #C81458 / #7D0A36 in sRGB!)
        build_camp_toon_mat(mat, [
            (0.00, (0.20, 0.004, 0.045, 1.0)),  # deep crimson-berry shadow
            (0.28, (0.20, 0.004, 0.045, 1.0)),
            (0.32, (0.56, 0.008, 0.105, 1.0)),  # vibrant P3R FeMC crimson-magenta
            (0.85, (0.76, 0.035, 0.20, 1.0)),   # bright pink-red highlight
        ])

body_obj = bpy.data.objects["Kotone_Body"]
for i, mat in enumerate(body_obj.data.materials):
    if not mat:
        continue
    if i in (5, 6, 8, 11):
        # Magenta-pink graphic linework on clothes/headphone wire
        build_outline_mat(mat, (0.78, 0.05, 0.30, 1.0))
    elif i == 10:
        # Headphone wire / dark strap accents -> vivid Kotone magenta
        build_camp_toon_mat(mat, [
            (0.0, (0.62, 0.03, 0.24, 1.0)),
            (0.5, (0.85, 0.08, 0.36, 1.0)),
        ])
    else:
        # Blown-out P3R Camp white uniform + warm golden-peach cel shadows!
        build_camp_toon_mat(mat, [
            (0.00, (0.85, 0.12, 0.40, 1.0)),    # deepest crease: hot rose-pink
            (0.14, (0.98, 0.62, 0.38, 1.0)),    # mid shadow: warm sunset peach
            (0.34, (0.99, 0.78, 0.56, 1.0)),    # soft peach edge
            (0.39, (1.00, 0.995, 0.99, 1.0)),   # blown-out pure crisp white
        ])

# Replace lights with a single crisp directional Sun for clean graphic cel-shadow bands
for obj in list(bpy.data.objects):
    if obj.type == "LIGHT":
        bpy.data.objects.remove(obj, do_unlink=True)

sun_data = bpy.data.lights.new("CampSun", type="SUN")
sun_data.energy = 3.2
sun_data.angle = 0.02  # razor-sharp cel edges
sun_obj = bpy.data.objects.new("CampSun", sun_data)
scene.collection.objects.link(sun_obj)

# Evaluate frame 20 of CampTopLoop and compute Kotone's Head + Chest world coords
scene.frame_set(20)
bpy.context.view_layer.update()
depsgraph = bpy.context.evaluated_depsgraph_get()

body_arm = bpy.data.objects["Kotone_Body_Armature"]
arm_eval = body_arm.evaluated_get(depsgraph)

def bone_world_pos(arm_obj, keywords):
    for pb in arm_obj.pose.bones:
        lname = pb.name.lower()
        if any(k in lname for k in keywords):
            return arm_obj.matrix_world @ pb.head
    return None

head_pos = bone_world_pos(arm_eval, ["head"])
chest_pos = bone_world_pos(arm_eval, ["spine_02", "spine_01", "chest"])
print("Head pos:", head_pos, "Chest pos:", chest_pos)

# Compute exact face center & forward direction from Kotone_Face mesh
f_eval = face_obj.evaluated_get(depsgraph)
fm = f_eval.to_mesh()
verts_w = [f_eval.matrix_world @ v.co for v in fm.vertices]
f_eval.to_mesh_clear()
face_center = sum(verts_w, Vector((0, 0, 0))) / max(1, len(verts_w))

# Position camera at Kotone's FRONT-3/4 angle (both eyes visible!), shifted into LEFT THIRD of 16:9!
cam_obj = bpy.data.objects["CampCamera"]
cam_data = cam_obj.data
cam_data.lens = 42.0
cam_data.shift_x = 0.24   # shifts Kotone cleanly into the left third of the 16:9 frame!
cam_data.shift_y = -0.02

look_target = face_center + Vector((0.02, 0.0, 0.12))
cam_pos = face_center + Vector((-0.52, -0.44, -0.08))
cam_obj.location = cam_pos
cam_obj.rotation_euler = (look_target - cam_pos).to_track_quat("-Z", "Y").to_euler()

# Aim the CampSun from slightly above-front-left for authentic P3R peach neck shadows
sun_dir = (look_target - (cam_pos + Vector((-0.3, -0.5, 0.6)))).normalized()
sun_obj.rotation_euler = sun_dir.to_track_quat("-Z", "Y").to_euler()

# Save styled .blend
bpy.ops.file.pack_all()
bpy.ops.wm.save_as_mainfile(filepath=str(OUT_BLEND))
print(f"Saved {OUT_BLEND}")

# Render 16:9 transparent PNG
scene.render.engine = "BLENDER_EEVEE"
scene.render.resolution_x = 1280
scene.render.resolution_y = 720
scene.render.film_transparent = True
scene.render.image_settings.file_format = "PNG"
scene.render.filepath = str(OUT_TRANSPARENT)
bpy.ops.render.render(write_still=True)
print(f"Rendered {OUT_TRANSPARENT}")
