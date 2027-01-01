"""
Extracts P5X Kotone Shiomi (PC079_01) from Downloads\P5X kotone\source\Kotone.zip,
wires all 20 base-color + normal textures cleanly, hides the 4 stacked Naginatas
and holstered gun, organizes all 431 XPS bones into 5 clean Bone Collections
(only ~22 color-coded Stick bones visible + Auto IK enabled), saves a self-contained
animator blend at assets/kotone_3d/scenes/kotone_p5x_animator.blend, and renders
a verification preview!
"""
import math
import zipfile
from pathlib import Path
import bpy
from mathutils import Vector

ZIP_PATH = Path(r"C:\Users\drio6\Downloads\P5X kotone\source\Kotone.zip")
P5X_DIR = Path(r"c:\P3R linux port\assets\kotone_3d\p5x_kotone")
OUT_BLEND = Path(r"c:\P3R linux port\assets\kotone_3d\scenes\kotone_p5x_animator.blend")
PREV_PNG = Path(r"c:\P3R linux port\assets\kotone_3d\scenes\previews\preview_p5x_kotone.png")

P5X_DIR.mkdir(parents=True, exist_ok=True)
PREV_PNG.parent.mkdir(parents=True, exist_ok=True)

# 1. Extract Kotone.fbx + all PNG textures cleanly into assets/kotone_3d/p5x_kotone/
with zipfile.ZipFile(ZIP_PATH) as z:
    for name in z.namelist():
        if name.lower().endswith((".fbx", ".png")):
            target = P5X_DIR / Path(name).name
            if not target.exists():
                target.write_bytes(z.read(name))

TEX_MAP = [
    ("wq-makpon-gun-02", "wq_makpon_gun_02_bc.png", "wq_makpon_gun_02_nm.png"),
    ("pc079-01-qiang_", "wq_makpon_gun_02_bc.png", "wq_makpon_gun_02_nm.png"),
    ("pc079-01-qiangtao", "PC079_01_qiangtao_bc.png", "PC079_01_qiangtao_nmout.png"),
    ("pc079-01-xiuzhang", "PC079_01_xiuzhang_bc.png", "PC079_01_xiuzhang_nmout.png"),
    ("pc079-01-weapon-02", "PC079_01_weapon_02_bc.png", "PC079_01_weapon_02_nmout.png"),
    ("pc079-01-weapon-03", "PC079_01_weapon_03_bc.png", "PC079_01_weapon_03_nmout.png"),
    ("pc079-01-weapon-04", "PC079_01_weapon_04_bc.png", "PC079_01_weapon_04_nmout.png"),
    ("pc079-01-weapon-05", "PC079_01_weapon_05_bc.png", "PC079_01_weapon_05_nmout.png"),
    ("pc079-01-body", "PC079_01_body_bc.png", "PC079_01_body_nmout.png"),
    ("pc079-01-face", "PC079_01_face_bc.png", None),
    ("pc079-01-eye", "PC079_01_eye_bc.png", None),
    ("pc079-01-hair", "PC079_01_hair_bc.png", None),
]

CORE_EXACT = {
    "root hips",
    "spine lower", "spine middle", "spine upper",
    "head neck lower", "head neck upper",
    "arm left shoulder 1", "arm left shoulder 2", "arm left elbow", "arm left wrist",
    "arm right shoulder 1", "arm right shoulder 2", "arm right elbow", "arm right wrist",
    "leg left thigh", "leg left knee", "leg left ankle", "leg left toes",
    "leg right thigh", "leg right knee", "leg right ankle", "leg right toes",
}


def classify_xps_bone(name: str) -> str:
    lo = name.lower()
    if "unused" in lo or lo.endswith("_end") or "adjustment" in lo or lo == "root ground":
        return "05_Unused_Hidden"
    if lo in CORE_EXACT:
        return "01_Main_Body"
    if "finger" in lo or "thumb" in lo:
        return "02_Fingers"
    if any(k in lo for k in ("eye", "brow", "lip", "mouth", "jaw", "cheek", "tongue", "lid", "nose")):
        return "03_Face"
    return "04_Cloth_Hair"


def load_img(fname: str, non_color=False):
    if not fname:
        return None
    p = P5X_DIR / fname
    if not p.exists():
        return None
    img = bpy.data.images.load(str(p), check_existing=True)
    if non_color:
        img.colorspace_settings.name = "Non-Color"
    return img


def setup_anime_mat(mat, bc_fname: str, nm_fname: str | None, is_face_or_eye=False):
    mat.use_nodes = True
    mat.use_backface_culling = False
    nt = mat.node_tree; nt.nodes.clear()
    out = nt.nodes.new("ShaderNodeOutputMaterial")
    bsdf = nt.nodes.new("ShaderNodeBsdfPrincipled")
    bsdf.inputs["Roughness"].default_value = 0.72 if is_face_or_eye else 0.58
    if "Specular IOR Level" in bsdf.inputs:
        bsdf.inputs["Specular IOR Level"].default_value = 0.08 if is_face_or_eye else 0.22
    nt.links.new(bsdf.outputs["BSDF"], out.inputs["Surface"])

    bc = load_img(bc_fname, non_color=False)
    if bc:
        t = nt.nodes.new("ShaderNodeTexImage"); t.image = bc
        nt.links.new(t.outputs["Color"], bsdf.inputs["Base Color"])
        # Subtle anime self-illumination so face/skin/uniform look bright and clean (never muddy grey!)
        if "Emission Color" in bsdf.inputs:
            nt.links.new(t.outputs["Color"], bsdf.inputs["Emission Color"])
            bsdf.inputs["Emission Strength"].default_value = 0.35 if is_face_or_eye else 0.22
        if "Alpha" in bsdf.inputs and ("hair" in bc_fname.lower() or "eye" in bc_fname.lower()):
            nt.links.new(t.outputs["Alpha"], bsdf.inputs["Alpha"])

    nm = load_img(nm_fname, non_color=True) if nm_fname else None
    if nm:
        tn = nt.nodes.new("ShaderNodeTexImage"); tn.image = nm
        nmap = nt.nodes.new("ShaderNodeNormalMap")
        nmap.inputs["Strength"].default_value = 0.55
        nt.links.new(tn.outputs["Color"], nmap.inputs["Color"])
        nt.links.new(nmap.outputs["Normal"], bsdf.inputs["Normal"])


def main():
    bpy.ops.wm.read_factory_settings(use_empty=True)
    scene = bpy.context.scene
    scene.view_settings.view_transform = "Standard"
    scene.view_settings.look = "None"
    scene.render.engine = "BLENDER_EEVEE"
    scene.render.resolution_x = 1280
    scene.render.resolution_y = 1440
    scene.render.film_transparent = False

    # Soft neutral studio world
    world = bpy.data.worlds.new("P5XStudioWorld")
    scene.world = world
    world.use_nodes = True
    wnt = world.node_tree; wnt.nodes.clear()
    wout = wnt.nodes.new("ShaderNodeOutputWorld")
    wbg = wnt.nodes.new("ShaderNodeBackground")
    wbg.inputs["Color"].default_value = (0.14, 0.14, 0.18, 1.0)
    wbg.inputs["Strength"].default_value = 0.75
    wnt.links.new(wbg.outputs["Background"], wout.inputs["Surface"])

    # Import P5X Kotone FBX
    bpy.ops.import_scene.fbx(filepath=str(P5X_DIR / "Kotone.fbx"))

    arm = next((o for o in bpy.data.objects if o.type == "ARMATURE"), None)
    meshes = [o for o in bpy.data.objects if o.type == "MESH"]

    # Wire every mesh's textures + hide the 4 stacked Naginatas & holstered gun by default!
    for m_obj in meshes:
        lo = m_obj.name.lower()
        if "weapon" in lo or "holster gun" in lo:
            m_obj.hide_set(True)
            m_obj.hide_render = True
        for mat in m_obj.data.materials:
            if not mat:
                continue
            mlo = mat.name.lower()
            matched = None
            for key, bc_f, nm_f in TEX_MAP:
                if key in mlo:
                    matched = (bc_f, nm_f)
                    break
            if matched:
                is_fe = ("face" in mlo or "eye" in mlo)
                setup_anime_mat(mat, matched[0], matched[1], is_face_or_eye=is_fe)
                print(f"  [TEX] {m_obj.name} -> {matched[0]}" + (f" + {matched[1]}" if matched[1] else ""))

    # Clean up 431 XPS bones into 5 neat Bone Collections!
    if arm:
        arm.name = "P5X_Kotone_Armature"
        arm.data.display_type = "STICK"
        arm.show_in_front = True

        bcolls = arm.data.collections
        while len(bcolls) > 0:
            bcolls.remove(bcolls[0])

        cmap = {
            "01_Main_Body": bcolls.new("01_Main_Body"),
            "02_Fingers": bcolls.new("02_Fingers"),
            "03_Face": bcolls.new("03_Face"),
            "04_Cloth_Hair": bcolls.new("04_Cloth_Hair"),
            "05_Unused_Hidden": bcolls.new("05_Unused_Hidden"),
        }
        cmap["01_Main_Body"].is_visible = True
        for k in ("02_Fingers", "03_Face", "04_Cloth_Hair", "05_Unused_Hidden"):
            cmap[k].is_visible = False

        counts = {k: [] for k in cmap}
        for b in arm.data.bones:
            cat = classify_xps_bone(b.name)
            cmap[cat].assign(b)
            counts[cat].append(b.name)

        # Color-code pose bones: Left=Blue, Right=Red, Center=Yellow
        for pb in arm.pose.bones:
            lo = pb.name.lower()
            if "left" in lo:
                pb.color.palette = "THEME04"
            elif "right" in lo:
                pb.color.palette = "THEME01"
            else:
                pb.color.palette = "THEME09"

        if hasattr(arm.pose, "use_auto_ik"):
            arm.pose.use_auto_ik = True

        for k, arr in counts.items():
            print(f"  BoneColl {k}: {len(arr)} bones")
        print("  01_Main_Body:", counts["01_Main_Body"])

    # Compute Kotone's exact world bounding box so we place studio key light & preview camera cleanly!
    bpy.context.view_layer.update()
    pts = []
    for m_obj in meshes:
        if m_obj.hide_render:
            continue
        for corner in m_obj.bound_box:
            pts.append(m_obj.matrix_world @ Vector(corner))
    zmin = min(p.z for p in pts)
    zmax = max(p.z for p in pts)
    h = max(0.1, zmax - zmin)
    cx = sum(p.x for p in pts) / len(pts)
    cy = sum(p.y for p in pts) / len(pts)
    cz = (zmin + zmax) * 0.52
    print(f"Kotone bbox: h={h:.3f}, center=({cx:.3f}, {cy:.3f}, {cz:.3f})")

    # Key light + soft rim light
    ld = bpy.data.lights.new("KeyLight", type="SUN")
    ld.energy = 2.8; ld.color = (1.0, 0.98, 0.96)
    lo = bpy.data.objects.new("KeyLight", ld)
    scene.collection.objects.link(lo)
    lo.rotation_euler = (math.radians(48), math.radians(-18), math.radians(28))

    cd = bpy.data.cameras.new("PreviewCam")
    cd.lens = 65.0
    co = bpy.data.objects.new("PreviewCam", cd)
    scene.collection.objects.link(co)
    # Face front (-Y in Blender after FBX import)
    co.location = Vector((cx, cy - h * 2.15, cz + h * 0.04))
    co.rotation_euler = (Vector((cx, cy, cz)) - co.location).to_track_quat("-Z", "Y").to_euler()
    scene.camera = co

    # Pack all 20 textures into the .blend so nothing can ever break or go pink!
    bpy.ops.file.pack_all()

    if arm:
        bpy.ops.object.select_all(action="DESELECT")
        arm.select_set(True)
        bpy.context.view_layer.objects.active = arm

    bpy.ops.wm.save_as_mainfile(filepath=str(OUT_BLEND))

    scene.render.filepath = str(PREV_PNG)
    bpy.ops.render.render(write_still=True)
    print("DONE! Saved:", OUT_BLEND)


if __name__ == "__main__":
    main()
