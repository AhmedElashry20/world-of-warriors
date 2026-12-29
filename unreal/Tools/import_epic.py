"""Epic's motion for its mannequin, put on our soldier (his skeleton is a Character Creator one):
    UnrealEditor-Cmd WorldOfWarriors.uproject -run=pythonscript -script="Tools/import_epic.py" -AllowCommandletRendering
Takes it from the engine's own folder (Templates/TemplateResources), so it stays on this machine:
Content/Characters (as it comes) and Content/Epic (the soldier's clips and the list of them,
/Game/Epic/WowMotionSet, Player/WowMotionSet.h) are both git-ignored. Without them the game plays its
own clips.   Arguments: "dump <folder>" also writes the clips as numbers for Tools/pose (the bench)."""

import json
import math
import os
import shutil
import struct
import sys

import unreal

HERE = os.path.dirname(os.path.abspath(__file__))
CONTENT = os.path.join(os.path.dirname(HERE), "Content")
ENGINE = unreal.Paths.convert_relative_path_to_full(unreal.Paths.root_dir())
THEIRS = os.path.join(ENGINE, "Templates", "TemplateResources", "High", "Characters", "Content", "Mannequins")
SOURCE = "/Game/Characters/Mannequins"
HOME = "/Game/Epic/Soldier"
EAL = unreal.EditorAssetLibrary
TOOLS = unreal.AssetToolsHelpers.get_asset_tools()
OF, TO = unreal.RetargetSourceOrTarget.SOURCE, unreal.RetargetSourceOrTarget.TARGET

WAYS = (("Fwd", "f"), ("Fwd_Left", "fl"), ("Left", "l"), ("Bwd_Left", "bl"), ("Bwd", "b"), ("Bwd_Right", "br"), ("Right", "r"), ("Fwd_Right", "fr"))
# What each is called here, by where it lies there.
CLIPS = {}
for hold, there in (("rifle", "Rifle"), ("pistol", "Pistol"), ("bare", "Unarmed")):
    for gait in ("Walk", "Jog"):
        for way, short in WAYS:
            CLIPS["%s_%s_%s" % (hold, gait.lower(), short)] = "%s/%s/MF_%s_%s_%s" % (there, gait, there, gait, way)
CLIPS.update({
    "rifle_idle": "Rifle/MF_Rifle_Idle_ADS", "pistol_idle": "Pistol/MF_Pistol_Idle_ADS", "bare_idle": "Unarmed/MM_Idle",
    "rifle_level": "Rifle/AIM/MM_Rifle_Idle_ADS_AO_CC", "rifle_up": "Rifle/AIM/MM_Rifle_Idle_ADS_AO_CU", "rifle_down": "Rifle/AIM/MM_Rifle_Idle_ADS_AO_CD",
    "rifle_fire": "Rifle/MM_Rifle_Fire", "pistol_fire": "Pistol/MM_Pistol_Fire",
    "rifle_reload": "Rifle/MM_Rifle_Reload", "pistol_reload": "Pistol/MM_Pistol_Reload",
    "rifle_equip": "Rifle/MM_Rifle_Equip", "pistol_equip": "Pistol/MM_Pistol_Equip",
    "jump": "Rifle/Jump/MM_Rifle_Jump_Start", "apex": "Rifle/Jump/MM_Rifle_Jump_Apex", "fall": "Rifle/Jump/MM_Rifle_Jump_Fall_Loop", "land": "Rifle/Jump/MM_Rifle_Jump_Fall_Land",
    "hit_f_light_1": "Rifle/HitReact/MM_HitReact_Front_Lgt_01", "hit_f_light_2": "Rifle/HitReact/MM_HitReact_Front_Lgt_02",
    "hit_f_light_3": "Rifle/HitReact/MM_HitReact_Front_Lgt_03", "hit_f_light_4": "Rifle/HitReact/MM_HitReact_Front_Lgt_04",
    "hit_f_medium_1": "Rifle/HitReact/MM_HitReact_Front_Med_01", "hit_f_medium_2": "Rifle/HitReact/MM_HitReact_Front_Med_02",
    "hit_f_heavy_1": "Rifle/HitReact/MM_HitReact_Front_Hvy_01", "hit_b_medium_1": "Rifle/HitReact/MM_HitReact_Back_Med_01",
    "die_f_1": "Death/MM_Death_Front_01", "die_f_2": "Death/MM_Death_Front_02", "die_f_3": "Death/MM_Death_Front_03",
    "die_b_1": "Death/MM_Death_Back_01", "die_l_1": "Death/MM_Death_Left_01", "die_r_1": "Death/MM_Death_Right_01",
    "punch_1": "Unarmed/Attack/MM_Attack_01", "punch_2": "Unarmed/Attack/MM_Attack_02", "punch_3": "Unarmed/Attack/MM_Attack_03",
})

FINGERS = (("Thumb", "thumb"), ("Index", "index"), ("Middle", "middle"), ("Ring", "ring"), ("Pinky", "pinky"))


def chains(ours):
    """(name, first bone, last bone, goal): the same parts on both skeletons."""
    out = []
    if ours:
        out += [("Spine", "CC_Base_Waist", "CC_Base_Spine02", ""), ("Neck", "CC_Base_NeckTwist01", "CC_Base_NeckTwist02", ""), ("Head", "CC_Base_Head", "CC_Base_Head", "")]
    else:
        out += [("Spine", "spine_01", "spine_05", ""), ("Neck", "neck_01", "neck_02", ""), ("Head", "head", "head", "")]
    for side, s in (("L", "l"), ("R", "r")):
        if ours:
            b = "CC_Base_%s_" % side
            out += [("Clavicle" + side, b + "Clavicle", b + "Clavicle", ""), ("Arm" + side, b + "Upperarm", b + "Hand", ""), ("Leg" + side, b + "Thigh", b + "Foot", "Foot" + side), ("Toe" + side, b + "ToeBase", b + "ToeBase", "")]
            out += [(name + side, "%s%s1" % (b, "Mid" if name == "Middle" else name), "%s%s3" % (b, "Mid" if name == "Middle" else name), "") for name, _ in FINGERS]
        else:
            out += [("Clavicle" + side, "clavicle_" + s, "clavicle_" + s, ""), ("Arm" + side, "upperarm_" + s, "hand_" + s, ""), ("Leg" + side, "thigh_" + s, "foot_" + s, "Foot" + side), ("Toe" + side, "ball_" + s, "ball_" + s, "")]
            out += [(name + side, "%s_01_%s" % (low, s), "%s_03_%s" % (low, s), "") for name, low in FINGERS]
    return out


def say(text):
    unreal.log_warning("[epic] " + text)


def bring():
    into = os.path.join(CONTENT, "Characters", "Mannequins")
    if not os.path.isdir(THEIRS):
        raise RuntimeError("[epic] this engine has no " + THEIRS)
    new = 0
    for folder, _, files in os.walk(THEIRS):
        for f in files:
            at = os.path.join(into, os.path.relpath(folder, THEIRS), f)
            if not os.path.exists(at):
                os.makedirs(os.path.dirname(at), exist_ok=True)
                shutil.copyfile(os.path.join(folder, f), at)
                new += 1
    say("%d files brought from the engine" % new)
    unreal.AssetRegistryHelpers.get_asset_registry().scan_paths_synchronous(["/Game/Characters"], True)


def fresh(name, folder, cls, factory):
    a = TOOLS.create_asset(name, folder, cls, factory)
    if not a:
        raise RuntimeError("[epic] not made: %s/%s" % (folder, name))
    return a


def rig(name, mesh, ours):
    r = fresh(name, "/Game/Epic/Rigs", unreal.IKRigDefinition, unreal.IKRigDefinitionFactory())
    c = unreal.IKRigController.get_controller(r)
    c.set_skeletal_mesh(mesh)
    c.set_retarget_root("CC_Base_Hip" if ours else "pelvis")
    # The feet are put where theirs were (their height over the ground kept), by a limb solver a leg.
    for side, s in (("L", "l"), ("R", "r")):
        foot, thigh = ("CC_Base_%s_Foot" % side, "CC_Base_%s_Thigh" % side) if ours else ("foot_" + s, "thigh_" + s)
        c.add_new_goal("Foot" + side, foot)
        if ours:
            i = c.add_solver("/Script/IKRig.IKRigLimbSolver")
            c.set_start_bone(thigh, i)
            c.connect_goal_to_solver("Foot" + side, i)
    for chain, first, last, goal in chains(ours):
        if str(c.add_retarget_chain(chain, first, last, goal)) != chain:
            unreal.log_error("[epic] %s: no chain %s" % (name, chain))
    return r


def retargeter(theirs, ours, their_rig, our_rig):
    t = fresh("RTG_Soldier", "/Game/Epic/Rigs", unreal.IKRetargeter, unreal.IKRetargetFactory())
    c = unreal.IKRetargeterController.get_controller(t)
    c.set_ik_rig(OF, their_rig)
    c.set_ik_rig(TO, our_rig)
    c.set_preview_mesh(OF, theirs)
    c.set_preview_mesh(TO, ours)
    if c.get_num_retarget_ops() == 0:
        c.add_default_ops()
    c.assign_ik_rig_to_all_ops(OF, their_rig)
    c.assign_ik_rig_to_all_ops(TO, our_rig)
    c.auto_map_chains(unreal.AutoMapChainType.EXACT, True)
    # Our T-pose turned to theirs (an A-pose), bone by bone down each chain.
    c.auto_align_all_bones(TO, unreal.RetargetAutoAlignMethod.CHAIN_TO_CHAIN)
    for i in range(c.get_num_retarget_ops()):
        say("op %d %s" % (i, c.get_op_name(i)))
    return t


def main():
    args = sys.argv[1:]
    bring()
    # Afresh each time (the clips first: they and the retargeter hold the rigs).
    for folder in (HOME, "/Game/Epic/Rigs"):
        if EAL.does_directory_exist(folder):
            EAL.delete_directory(folder)
    theirs = unreal.load_asset(SOURCE + "/Meshes/SKM_Manny_Simple")
    ours = unreal.load_asset("/Game/Soldier/Meshes/SK_Body")
    their_rig, our_rig = rig("IK_Mannequin", theirs, False), rig("IK_Soldier", ours, True)
    t = retargeter(theirs, ours, their_rig, our_rig)
    made = {}
    for name, there in CLIPS.items():
        path = "%s/Anims/%s" % (SOURCE, there)
        data = EAL.find_asset_data(path)
        if not data.is_valid():
            unreal.log_error("[epic] no " + path)
            continue
        i = unreal.IKRetargetBatchOperationInputs()
        i.assets_to_retarget = [data]
        i.source_mesh, i.target_mesh, i.ik_retarget_asset = theirs, ours, t
        i.search, i.replace = there.split("/")[-1], name
        i.target_path = HOME
        i.include_referenced_assets = False
        i.overwrite_existing_files = True
        i.retain_additive_flags = False
        got = unreal.IKRetargetBatchOperation.run_batch_retarget(i)
        if not got:
            unreal.log_error("[epic] not made: " + name)
            continue
        made[name] = got[0].get_asset()
    say("%d clips of %d" % (len(made), len(CLIPS)))
    steps = {name: facts(a) for name, a in made.items()}
    keep = listed(made, steps)
    for a in list(made.values()) + [their_rig, our_rig, t, keep]:
        EAL.save_loaded_asset(a, False)
    if len(args) == 2 and args[0] == "dump":
        for name, a in made.items():
            dump(a, os.path.join(args[1], name + ".clip"))
        for name in ("rifle_idle", "rifle_jog_f", "die_f_1", "rifle_walk_f"):
            dump(unreal.load_asset("%s/Anims/%s" % (SOURCE, CLIPS[name])), os.path.join(args[1], "their_%s.clip" % name))
        with open(os.path.join(args[1], "facts.json"), "w") as f:
            json.dump(steps, f, indent=1, sort_keys=True)
        say("dumped")


def listed(made, steps):
    """The set the game reads (Player/WowMotionSet.h)."""
    path = "/Game/Epic/WowMotionSet"
    the_set = unreal.load_asset(path) if EAL.does_asset_exist(path) else None
    if not the_set:
        factory = unreal.DataAssetFactory()
        factory.set_editor_property("data_asset_class", unreal.WowMotionSet)
        the_set = fresh("WowMotionSet", "/Game/Epic", unreal.WowMotionSet, factory)
    clips = {}
    for name, a in made.items():
        m = unreal.WowMotion()
        m.set_editor_property("clip", a)
        m.set_editor_property("pace", steps[name]["pace"])
        m.set_editor_property("cycles", float(steps[name]["cycles"]))
        m.set_editor_property("at", steps[name]["at"])
        clips[name] = m
    the_set.set_editor_property("clips", clips)
    return the_set


def facts(clip):
    """How a clip steps: its pace (m/s), its whole cycles, and where in the first the left foot comes
    down (0..1): so that clips laid over each other keep step."""
    lib, world = unreal.AnimPoseExtensions, unreal.AnimPoseSpaces.WORLD
    options = unreal.AnimPoseEvaluationOptions()
    options.evaluation_type = unreal.AnimDataEvalType.SOURCE
    seconds = clip.get_play_length()
    n = max(8, int(round(seconds * 60)))
    root, hip, foot = [], [], []
    for i in range(n + 1):
        p = lib.get_anim_pose_at_time(clip, min(seconds, i * seconds / n), options)
        for into, bone in ((root, "RL_BoneRoot"), (hip, "CC_Base_Hip"), (foot, "CC_Base_L_Foot")):
            t = lib.get_bone_pose(p, bone, world).translation
            into.append((t.x, t.y, t.z))
    went = (root[-1][0] - root[0][0], root[-1][1] - root[0][1])
    far = math.hypot(*went)
    if far < 50.0:
        return {"seconds": seconds, "pace": 0.0, "cycles": 1, "at": 0.0}
    way = (went[0] / far, went[1] / far)
    ahead = [(f[0] - h[0]) * way[0] + (f[1] - h[1]) * way[1] for f, h in zip(foot, hip)][:-1]
    high = [f[2] for f in foot][:-1]

    # The most of the foot's swing is at its step's own rate.
    def swing(c):
        return (sum(x * math.cos(2 * math.pi * c * i / n) for i, x in enumerate(ahead)), sum(x * math.sin(2 * math.pi * c * i / n) for i, x in enumerate(ahead)))
    cycles = max(range(1, 6), key=lambda c: math.hypot(*swing(c)))
    a, b = swing(cycles)
    pace = far / 100.0 / seconds
    # (One of them has its root going twice as far as its feet do: the foot on the ground tells.)
    low = min(high) + 0.15 * (max(high) - min(high))
    back = sorted((ahead[i] - ahead[(i + 1) % n]) * n / seconds / 100.0 for i in range(n) if high[i] < low)
    if back and pace > 1.5 * back[len(back) // 2]:
        pace *= 0.5
    return {"seconds": seconds, "pace": pace, "cycles": cycles, "at": (math.atan2(b, a) / (2 * math.pi)) % 1.0}


def dump(clip, path):
    """Every bone's place in its parent, 30 times a second (Tools/pose reads it): text bones, then floats."""
    os.makedirs(os.path.dirname(path), exist_ok=True)
    lib = unreal.AnimPoseExtensions
    options = unreal.AnimPoseEvaluationOptions()
    options.evaluation_type = unreal.AnimDataEvalType.SOURCE
    seconds = clip.get_play_length()
    n = max(1, int(round(seconds * 30)))
    poses = [lib.get_anim_pose_at_time(clip, min(seconds, i * seconds / n), options) for i in range(n + 1)]
    names = [str(b) for b in lib.get_bone_names(poses[0])]
    with open(path, "wb") as f:
        head = "%d %d %.6f\n%s\n" % (len(names), len(poses), seconds, " ".join(names))
        f.write(head.encode())
        for p in poses:
            for b in names:
                x = lib.get_bone_pose(p, b, unreal.AnimPoseSpaces.LOCAL)
                f.write(struct.pack("<7f", x.translation.x, x.translation.y, x.translation.z, x.rotation.x, x.rotation.y, x.rotation.z, x.rotation.w))


main()
