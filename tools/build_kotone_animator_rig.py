"""
Creates a clean, animator-ready copy of Kotone's Persona Summon rig:
  assets/kotone_3d/scenes/kotone_summon_animator.blend
(Leaves kotone_skill_ui.blend completely untouched; ZERO AI keyframes!)

Cleanup applied:
  - Organizes ~200+ UE4 bones into 4 Blender 5.3 Bone Collections:
      01_Main_Body      (VISIBLE: ~22 core humanoid bones only!)
      02_Fingers        (HIDDEN, 1-click toggle for posing her chest hand!)
      03_Skirt_Coat     (HIDDEN, 1-click toggle for skirt/jacket/ribbon swoosh)
      04_Helpers_Hidden (HIDDEN: root pyramid, Loc_Cam sphere, twist/roll/IK/attach)
  - Sets Armature display to clean STICK bones, In Front = True
  - Color-codes bones: Left = Blue (THEME04), Right = Red (THEME01), Center = Yellow (THEME09)
  - Hides spiky Face & Hair armature objects in viewport (meshes still deform normally!)
  - Enables Auto IK so you can drag her hands directly to her chest / temple
  - Duplicates SummonActStart into a fresh editable Action: Kotone_Custom_Summon
"""
from pathlib import Path
import bpy

SRC_BLEND = Path(r"c:\P3R linux port\assets\kotone_3d\scenes\kotone_skill_ui.blend")
OUT_BLEND = Path(r"c:\P3R linux port\assets\kotone_3d\scenes\kotone_summon_animator.blend")

CORE_EXACT_TOKENS = (
    "Hips", "Spine", "Spine01", "Spine02", "Spine1", "Spine2", "Chest",
    "Neck", "Neck00", "Head", "Head00",
    "Shoulder", "Clavicle", "Arm", "UpperArm", "ForeArm", "Hand",
    "UpLeg", "Thigh", "Leg", "Calf", "Foot", "ToeBase", "Toe",
)
EXCLUDE_FROM_CORE = (
    "Roll", "Twist", "Helper", "Attach", "IK_", "_End", "End", "Elbow", "Knee",
    "Skirt", "Jacket", "Ribbon", "Tie", "Collar", "Hair", "Breast", "Belt",
    "Pocket", "Bag", "Evoker", "Weapon", "Loc_", "Root", "root", "ExRoot",
    "Thumb", "Index", "Middle", "Ring", "Pinky", "Finger", "Eye", "Jaw", "Lip",
    "Brow", "Cheek", "Tongue", "Ear", "Nose", "Lid", "Iris", "Pupil", "Face",
)
FINGER_TOKENS = ("Thumb", "Index", "Middle", "Ring", "Pinky", "Finger")
CLOTH_TOKENS = ("Skirt", "Jacket", "LongJacket", "Ribbon", "Tie", "Collar", "Belt", "Sleeve", "Breast", "Coat", "Cloth")


def classify_bone(name: str) -> str:
    # 1. Check cloth/physics first
    if any(t in name for t in CLOTH_TOKENS):
        return "03_Skirt_Coat"
    # 2. Check fingers (excluding _End / Attach)
    if any(t in name for t in FINGER_TOKENS) and not any(x in name for x in ("_End", "Attach", "IK_")):
        return "02_Fingers"
    # 3. Check core humanoid bones
    if not any(x in name for x in EXCLUDE_FROM_CORE):
        # Match tokens cleanly (e.g. Jnt_C_Hips, Jnt_L_ForeArm, Jnt_R_Hand_00, etc.)
        parts = name.replace("-", "_").split("_")
        for tok in CORE_EXACT_TOKENS:
            if tok in parts or any(p == tok or p == f"{tok}00" for p in parts):
                return "01_Main_Body"
    return "04_Helpers_Hidden"


def main():
    bpy.ops.wm.open_mainfile(filepath=str(SRC_BLEND))
    scene = bpy.context.scene

    # Find body, face, hair armatures
    arm_objs = [o for o in bpy.data.objects if o.type == "ARMATURE"]
    print("Found armatures:", [o.name for o in arm_objs])

    body_arm = next((o for o in arm_objs if "Body" in o.name or "Battle" in o.name), arm_objs[0] if arm_objs else None)
    if not body_arm:
        raise RuntimeError("No Body armature found!")

    # Hide Face, Hair & Evoker armatures via hide_set(True) (hides viewport bones while keeping depsgraph 100% active!)
    for o in arm_objs:
        if o != body_arm:
            o.hide_viewport = False
            o.hide_set(True)
            print(f"  Hid helper armature bones in viewport: {o.name}")

    # Clean stick display + In Front on Body armature
    body_arm.data.display_type = "STICK"
    body_arm.show_in_front = True
    body_arm.hide_viewport = False
    body_arm.hide_set(False)

    # Clear existing bone collections and create 4 clean ones (Blender 5.3 API)
    bcolls = body_arm.data.collections
    while len(bcolls) > 0:
        bcolls.remove(bcolls[0])

    c_main = bcolls.new("01_Main_Body"); c_main.is_visible = True
    c_fing = bcolls.new("02_Fingers"); c_fing.is_visible = False
    c_cloth = bcolls.new("03_Skirt_Coat"); c_cloth.is_visible = False
    c_help = bcolls.new("04_Helpers_Hidden"); c_help.is_visible = False

    cmap = {
        "01_Main_Body": c_main,
        "02_Fingers": c_fing,
        "03_Skirt_Coat": c_cloth,
        "04_Helpers_Hidden": c_help,
    }
    counts = {k: [] for k in cmap}

    for bone in body_arm.data.bones:
        cat = classify_bone(bone.name)
        cmap[cat].assign(bone)
        counts[cat].append(bone.name)

    # Color-code pose bones (Left=Blue, Right=Red, Center=Yellow)
    for pb in body_arm.pose.bones:
        nm = pb.name
        if "_L_" in nm or nm.startswith("L_") or ".L" in nm:
            pb.color.palette = "THEME04"  # Blue
        elif "_R_" in nm or nm.startswith("R_") or ".R" in nm:
            pb.color.palette = "THEME01"  # Red
        else:
            pb.color.palette = "THEME09"  # Yellow

    # Enable Auto IK on the pose rig so dragging hands moves elbows & shoulders naturally!
    if hasattr(body_arm.pose, "use_auto_ik"):
        body_arm.pose.use_auto_ik = True
    if hasattr(scene.tool_settings, "use_auto_ik"):
        scene.tool_settings.use_auto_ik = True

    # Duplicate the SummonActStart action into a safe editable copy: Kotone_Custom_Summon
    summon_act = next((a for a in bpy.data.actions if "SummonActStart" in a.name and "Body" in a.name), None)
    if not summon_act:
        summon_act = next((a for a in bpy.data.actions if "SummonActStart" in a.name), None)
    if summon_act:
        custom_act = summon_act.copy()
        custom_act.name = "Kotone_Custom_Summon"
        custom_act.use_fake_user = True
        if not body_arm.animation_data:
            body_arm.animation_data_create()
        body_arm.animation_data.action = custom_act
        if hasattr(custom_act, "slots") and len(custom_act.slots) > 0:
            body_arm.animation_data.action_slot = custom_act.slots[0]
        print(f"Bound editable action: {custom_act.name} (copied from {summon_act.name})")

    # Select Body armature as active & set frame to 0
    bpy.ops.object.select_all(action="DESELECT")
    body_arm.select_set(True)
    bpy.context.view_layer.objects.active = body_arm
    scene.frame_set(0)

    # Print exact breakdown so we verify 0 clutter in 01_Main_Body!
    for k, arr in counts.items():
        print(f"  {k}: {len(arr)} bones")
    print("  01_Main_Body bones:", counts["01_Main_Body"])

    bpy.ops.wm.save_as_mainfile(filepath=str(OUT_BLEND))
    print("SAVED CLEAN ANIMATOR RIG:", OUT_BLEND)


if __name__ == "__main__":
    main()
