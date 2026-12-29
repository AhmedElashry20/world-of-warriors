"""Al-Dirah's desert: Tuwaiq and the dunes on the horizon, heaps of sand and stone and worn mud walls
in place of the plain ones, scanned desert stones and bushes about the open ground. After `python3
unreal/Tools/make_desert.py`; called by import_city.py, or by itself on a level already made:
    UnrealEditor-Cmd WorldOfWarriors.uproject -run=pythonscript -script="Tools/import_desert.py riyadh" -AllowCommandletRendering
What is changed near the players is only what is seen: the cover's collision stays the rules' own."""

import json
import math
import os
import random
import sys

import unreal

HERE = os.path.dirname(os.path.abspath(__file__))
REPO = os.path.dirname(os.path.dirname(HERE))
sys.path.insert(0, HERE)
import city_materials as cm  # noqa: E402

EAL = unreal.EditorAssetLibrary
CITY = unreal.WowCityLibrary
SHAPES = os.path.join(REPO, "unreal", "Import", "Desert")
HOME = "/Game/Cities/Desert"
FOLDER = "Cities/Desert"
PICTURES = "res://assets/textures/%s/%s_%s_%s.jpg"
SCANS = "res://assets/models/%s/textures/%s_%s_1k.jpg"


def say(text):
    unreal.log_warning("[desert] " + text)


def mesh(name, looks, solid=False, thin=False, nanite=True):
    """A shape of make_desert.py's as a Nanite mesh (or a plain one)."""
    path = "%s/%s" % (HOME, name)
    task = unreal.AssetImportTask()
    for k, v in dict(filename=os.path.join(SHAPES, name + ".gltf"), destination_path=HOME + "/New", automated=True, replace_existing=True, save=False).items():
        task.set_editor_property(k, v)
    cm.TOOLS.import_asset_tasks([task])
    made = [EAL.load_asset(a) for a in EAL.list_assets(HOME + "/New", recursive=True)]
    made = [a for a in made if isinstance(a, unreal.StaticMesh)]
    if len(made) != 1:
        unreal.log_error("[desert] %s: %d meshes came in" % (name, len(made)))
        return None
    if EAL.does_asset_exist(path):
        EAL.consolidate_assets(made[0], [EAL.load_asset(path)])
        EAL.delete_asset(path)
    EAL.rename_loaded_asset(made[0], path)
    EAL.delete_directory(HOME + "/New")
    m = EAL.load_asset(path)
    m.set_material(0, looks)
    n = m.get_editor_property("nanite_settings")
    n.set_editor_property("enabled", nanite)
    if thin:      # (leaves and blades: they keep their mass far off, where they would thin out to nothing)
        for k, v in (("preserve_area", True), ("shape_preservation", getattr(getattr(unreal, "NaniteShapePreservation", None), "PRESERVE_AREA", None))):
            try:
                n.set_editor_property(k, v)
                break
            except Exception:  # noqa: BLE001 (this engine version has the other)
                pass
        else:
            say("%s: nothing to keep its leaves by" % name)
    m.set_editor_property("nanite_settings", n)
    CITY.set_solid(m, solid)
    EAL.save_loaded_asset(m)
    return m


def looks(export):
    def picture(set_, what, size="1k"):
        return cm.texture(PICTURES % (set_, set_, what, size), REPO, export)

    noise = cm.texture("textures/made_00.png", REPO, export)
    sand = [picture("gravelly_sand", k, "2k") for k in ("diff", "nor_gl", "rough")]
    out = {}

    g = cm.Graph("M_CityHills")
    g.world()
    g.picture("rock", picture("rock_face_03", "diff"), "colour")
    g.picture("rock_nor", picture("rock_face_03", "nor_gl"), "normal")
    g.picture("sand", sand[0], "colour")
    g.picture("noise_tex", noise, "mask")
    out["hills"] = g.finish("FWowSurface S = WowHills(Pw, Pdx, Pdy, Nw, rock, rock_nor, sand, noise_tex);")

    g = cm.Graph("M_CityHeap")
    g.world(eye=True)
    g.picture("grit", picture("dry_ground_rocks", "diff"), "colour")
    g.picture("grit_nor", picture("dry_ground_rocks", "nor_gl"), "normal")
    for n, t, k in zip(("sand", "sand_nor", "sand_rough"), sand, ("colour", "normal", "mask")):
        g.picture(n, t, k)
    g.picture("noise_tex", noise, "mask")
    out["heap"] = g.finish("FWowSurface S = WowHeap(Pw, Pdx, Pdy, Nw, Eye, grit, grit_nor, sand, sand_nor, sand_rough, noise_tex);")

    # The scans: their own pictures on their own places, the street's dust on them.
    scans = ["namaqualand_boulder_02", "namaqualand_boulder_04", "namaqualand_boulder_05", "namaqualand_stones_01"]
    own = {s: [cm.texture(SCANS % (s, s, k), REPO, export) for k in ("diff", "nor_gl", "arm")] for s in scans}
    g = cm.Graph("M_CityStone")
    g.world()
    g.uv()
    for n, t, k in zip(("albedo_tex", "normal_tex", "arm_tex"), own[scans[0]], ("colour", "normal", "mask")):
        g.picture(n, t, k)
    g.picture("sand", sand[0], "colour")
    g.colour("tint")
    g.scalar("dust", 1.0)
    stone = g.finish("""FWowSurface S = (FWowSurface)0;
S.Color = albedo_tex.SampleGrad(WOW_WRAP, Uv, Uvx, Uvy).rgb * tint;
float2 B = normal_tex.SampleGrad(WOW_WRAP, Uv, Uvx, Uvy).rg * 2.0 - 1.0; B.y = -B.y;
S.Normal = float3(B, sqrt(saturate(1.0 - dot(B, B))));
float3 R = arm_tex.SampleGrad(WOW_WRAP, Uv, Uvx, Uvy).rgb;
S.Rough = R.g; S.AO = R.r; S.Spec = 0.35;
WowDust(S, Pw, Pdx, Pdy, Nw, sand, dust);""", tangent=True)
    # The scan's stones are dark shale; Najd's lie in the same sun as its limestone.
    pale = dict(zip(scans, ((2.2, 1.9, 1.5), (1.8, 1.65, 1.35), (1.1, 1.05, 0.9), (1.15, 1.08, 0.95))))
    for s in scans:
        path = "%s/MI_%s" % (HOME, s)
        m = EAL.load_asset(path) if EAL.does_asset_exist(path) else cm.TOOLS.create_asset("MI_" + s, HOME, unreal.MaterialInstanceConstant, unreal.MaterialInstanceConstantFactoryNew())
        cm.MEL.set_material_instance_parent(m, stone)
        for n, t in zip(("albedo_tex", "normal_tex", "arm_tex"), own[s]):
            cm.MEL.set_material_instance_texture_parameter_value(m, n, t)
        cm.MEL.set_material_instance_vector_parameter_value(m, "tint", unreal.LinearColor(*pale[s], 1.0))
        cm.MEL.update_material_instance(m)
        EAL.save_loaded_asset(m)
        out[s] = m

    # The scanned bush: its twigs and leaves are cut out of black.
    bush = "wild_rooibos_bush"
    g = cm.Graph("M_CityBush", blend_mode=unreal.BlendMode.BLEND_MASKED, two_sided=True, opacity_mask_clip_value=0.4, shading_model=unreal.MaterialShadingModel.MSM_TWO_SIDED_FOLIAGE)
    g.world()
    g.uv()
    for n, what, k in (("albedo_tex", "diff", "colour"), ("normal_tex", "nor_gl", "normal")):
        g.picture(n, cm.texture(SCANS % (bush, bush, what), REPO, export), k)
    g.picture("noise_tex", noise, "mask")
    through = cm.MEL.create_material_expression(g.m, unreal.MaterialExpressionConstant3Vector, -300, 500)
    through.set_editor_property("constant", unreal.LinearColor(0.07, 0.07, 0.03, 1))
    cm.MEL.connect_material_property(through, "", cm.P.MP_SUBSURFACE_COLOR)
    out["bush"] = g.finish("""FWowSurface S = (FWowSurface)0;
float3 A = albedo_tex.SampleGrad(WOW_WRAP, Uv, Uvx, Uvy).rgb;
OutMask = saturate(WowLuma(A) * 14.0);
// Dusty, and each a little drier or greener than the next.
float Dry = noise_tex.SampleLevel(WOW_WRAP, WowPoint(Pw).xz / 5.0, 0).r;
S.Color = lerp(A * 1.5, WowLuma(A) * float3(2.3, 1.95, 1.3), 0.3 + 0.5 * smoothstep(0.35, 0.65, Dry)) + 0.02;
float2 B = normal_tex.SampleGrad(WOW_WRAP, Uv, Uvx, Uvy).rg * 2.0 - 1.0; B.y = -B.y;
S.Normal = float3(B, sqrt(saturate(1.0 - dot(B, B))));
S.Rough = 0.85; S.AO = 1; S.Spec = 0.2;""", tangent=True, mask=True)

    # Dry grass: straw, greyer at the foot, some of it still green, each clump its own.
    g = cm.Graph("M_CityGrass", two_sided=True, shading_model=unreal.MaterialShadingModel.MSM_TWO_SIDED_FOLIAGE)
    g.world()
    g.uv(slope=False)
    g.picture("noise_tex", noise, "mask")
    through = cm.MEL.create_material_expression(g.m, unreal.MaterialExpressionConstant3Vector, -300, 500)
    through.set_editor_property("constant", unreal.LinearColor(0.09, 0.068, 0.028, 1))
    cm.MEL.connect_material_property(through, "", cm.P.MP_SUBSURFACE_COLOR)
    out["grass"] = g.finish("""FWowSurface S = (FWowSurface)0;
float Green = smoothstep(0.5, 0.72, noise_tex.SampleLevel(WOW_WRAP, WowPoint(Pw).xz / 7.0, 0).r + 0.18 * (Uv.x - 0.5));
float3 Straw = lerp(float3(0.25, 0.18, 0.085), float3(0.38, 0.29, 0.15), Uv.x);
S.Color = lerp(Straw, float3(0.2, 0.22, 0.1), Green * 0.75) * lerp(0.4, 1.05, smoothstep(0.0, 0.45, Uv.y));
S.Normal = normalize(Nw); S.Rough = 0.8; S.AO = lerp(0.5, 1.0, Uv.y); S.Spec = 0.2;""")
    return out


def old(city, meshes, what, least=0, most=1 << 30):
    """The district's own prop of one material, whose picture is `what`: the name the export gave it."""
    for m in city["meshes"]:
        if m["name"].startswith("Prop_") and len(m["sections"]) == 1 and m["sections"][0]["vertices"] in range(least, most):
            look = city["materials"][m["sections"][0]["material"]]
            if what in str(look["textures"].get("albedo_tex", "")) or look["kind"] == what:
                return EAL.load_asset("%s/%s" % (meshes, m["name"]))
    unreal.log_error("[desert] no prop of %s in the export" % what)
    return None


def main(name, cx, cz, play):
    export = os.path.join(REPO, "unreal", "Import", "Cities", name)
    with open(os.path.join(export, "city.json"), encoding="utf-8") as f:
        city = json.load(f)
    meshes = "/Game/Cities/%s/Meshes" % name
    levels = unreal.get_editor_subsystem(unreal.LevelEditorSubsystem)
    actors = unreal.get_editor_subsystem(unreal.EditorActorSubsystem)
    levels.load_level("/Game/Maps/%s" % name.capitalize())
    CITY.settle()     # (the walls answer the traces below)
    look = looks(export)
    heaps = [mesh("Heap_%d" % k, look["heap"]) for k in range(3)]
    mud = EAL.load_asset("/Game/Cities/%s/Materials/MI_%02d_building" % (name, next(i for i, m in enumerate(city["materials"]) if m["kind"] == "building" and "najdi_mud" in m["textures"]["albedo_tex"])))
    wall, lump = mesh("MudWall", mud), mesh("MudLump", mud)
    boulders = [mesh("Boulder_%d" % k, look[s], solid=True) for k, s in enumerate(("namaqualand_boulder_02", "namaqualand_boulder_04", "namaqualand_boulder_05"))]
    stones = [mesh("Stone_%d" % k, look["namaqualand_stones_01"]) for k in range(5)]
    bushes = [mesh("Bush_%d" % k, look["bush"], thin=True) for k in range(3)]
    tufts = [mesh("Grass_%d" % k, look["grass"], thin=True) for k in range(3)]
    land = mesh("Tuwaiq", look["hills"])
    if not all(heaps + tufts + bushes + boulders + stones + [wall, lump, land]):
        return

    rand = random.Random(1902)
    # The plain ones out (or, on a second run, the last run's), the new ones in the same places.
    piles = [t for m in [old(city, meshes, "dry_ground_rocks")] + heaps for t in CITY.instances_of(m, True)]
    walls = [t for m in (old(city, meshes, "najdi_mud_plaster", 100), wall) for t in CITY.instances_of(m, True)]
    lumps = [t for m in (old(city, meshes, "najdi_mud_plaster", most=100), lump) for t in CITY.instances_of(m, True)]
    green = bushes + tufts
    grow = [list(CITY.instances_of(m, True)) for m in green]
    actors.destroy_actors([a for a in actors.get_all_level_actors() if str(a.get_folder_path()) == FOLDER])
    for k in range(3):
        CITY.scatter(heaps[k], piles[k::3], "Heaps_%d" % k, FOLDER, 0.0, False)
    CITY.scatter(wall, walls, "MudWalls", FOLDER, 0.0, False)
    CITY.scatter(lump, lumps, "MudLumps", FOLDER, 0.0, False)

    lie = [[] for _ in stones]
    big = [[] for _ in boulders]

    def drop(x, y, z, size, into, sink=0.12):
        k = rand.randrange(len(into))
        s = size * rand.uniform(0.75, 1.35)
        turn = unreal.Rotator(rand.uniform(-14, 14), rand.uniform(-14, 14), rand.uniform(0, 360))
        into[k].append(unreal.Transform(unreal.Vector(x, y, z - sink * size * 10), turn, unreal.Vector(s, s, s * rand.uniform(0.8, 1.05))))

    # Stones rolled down from each heap, most by its foot.
    for t in piles:
        p = t.translation
        yaw = math.radians(t.rotation.rotator().yaw)
        for _ in range(26):
            a, out = rand.uniform(0, 2 * math.pi), rand.triangular(0.8, 1.7, 0.98)
            # (The heap's length, 1.55 m, lies along Unreal's y.)
            u, v = math.cos(a) * 105 * out, math.sin(a) * 155 * out
            drop(p.x + u * math.cos(yaw) - v * math.sin(yaw), p.y + u * math.sin(yaw) + v * math.cos(yaw), p.z, rand.triangular(0.7, 2.6, 1.0), lie)
        for _ in range(3):
            a, out = rand.uniform(0, 2 * math.pi), rand.uniform(0.8, 1.05)
            u, v = math.cos(a) * 105 * out, math.sin(a) * 155 * out
            drop(p.x + u * math.cos(yaw) - v * math.sin(yaw), p.y + u * math.sin(yaw) + v * math.cos(yaw), p.z, rand.uniform(0.1, 0.24), [big[0], big[2]], 3.0)
    # Stones about the open ground, where the district's plants say it is open; none a boot would trip on.
    middle = unreal.Vector(-cz * 100, cx * 100, 0)
    rocks = 0
    # The district's painted plants give way to the scanned bush and to blades of grass, in the same places.
    for t in CITY.instances_of(old(city, meshes, "grass"), True):
        # (The woody ones, which the export spreads wider than they are high, are all bushes.)
        s = t.scale3d
        woody = s.x > s.z * 1.2
        bush = woody or rand.random() < 0.3
        k = min(2, int(rand.random() * 3.2)) if bush else 3 + rand.choice((0, 0, 1, 1, 2))
        size = s.z * (rand.uniform(1.0, 1.7) if woody else rand.uniform(0.5, 1.0) if bush else rand.uniform(0.75, 1.3))
        grow[k].append(unreal.Transform(t.translation, unreal.Rotator(0, 0, rand.uniform(0, 360)), unreal.Vector(size, size, size * rand.uniform(0.85, 1.1))))
    for p in [t.translation for k in grow for t in k]:
        if rand.random() < 0.3:
            for _ in range(rand.randint(2, 7)):
                drop(p.x + rand.gauss(0, 90), p.y + rand.gauss(0, 90), p.z, rand.triangular(0.5, 1.7, 0.8), lie)
        # And boulders past the match's own ground, solid, clear of walls.
        if (p - middle).length() > play * 100 + 500 and rand.random() < 0.05:
            at = unreal.Vector(p.x, p.y, p.z + 190)
            hit = unreal.SystemLibrary.capsule_trace_single(unreal.get_editor_subsystem(unreal.UnrealEditorSubsystem).get_editor_world(), at, at + unreal.Vector(0, 0, 5), 170, 175,
                                                            unreal.TraceTypeQuery.TRACE_TYPE_QUERY1, False, [], unreal.DrawDebugTrace.NONE, True)
            if hit is None:
                drop(p.x, p.y, p.z, rand.triangular(0.35, 1.1, 0.5), big, 1.2)
                rocks += 1
    for k, m in enumerate(green):
        CITY.scatter(m, grow[k], "Plants_%d" % k, FOLDER, 0.0, False)
    for k, m in enumerate(stones):
        CITY.scatter(m, lie[k], "Stones_%d" % k, FOLDER, 90.0, False)
    # (The small ones by the heaps lie inside the heap's own collision: the boulders' blocks nothing new there.)
    for k, m in enumerate(boulders):
        CITY.scatter(m, [t for t in big[k] if t.scale3d.x < 0.33], "HeapRocks_%d" % k, FOLDER, 0.0, False)
        CITY.scatter(m, [t for t in big[k] if t.scale3d.x >= 0.33], "Boulders_%d" % k, FOLDER, 0.0, True)

    a = actors.spawn_actor_from_class(unreal.StaticMeshActor, unreal.Vector(0, 0, 0), unreal.Rotator())
    a.set_actor_label("Tuwaiq")
    a.set_folder_path(FOLDER)
    c = a.static_mesh_component
    c.set_static_mesh(land)
    c.set_collision_profile_name("NoCollision")
    for k, v in dict(cast_shadow=False, can_ever_affect_navigation=False, affect_distance_field_lighting=False, affect_dynamic_indirect_lighting=False).items():
        c.set_editor_property(k, v)
    say("%d heaps, %d mud walls, %d lumps, %d stones, %d boulders, %d bushes, %d clumps of grass" % (len(piles), len(walls), len(lumps), sum(map(len, lie)), rocks, sum(map(len, grow[:3])), sum(map(len, grow[3:]))))
    levels.save_current_level()
    say("saved")
    # Nothing new may stand where a soldier comes in: the level as it will be played, asked again.
    levels.load_level("/Game/Maps/%s" % name.capitalize())
    CITY.settle()
    world = unreal.get_editor_subsystem(unreal.UnrealEditorSubsystem).get_editor_world()
    for start in unreal.GameplayStatics.get_all_actors_of_class(world, unreal.PlayerStart):
        p = start.get_actor_location()
        hit = unreal.SystemLibrary.capsule_trace_single(world, p, p + unreal.Vector(0, 0, 1), 34, 88, unreal.TraceTypeQuery.TRACE_TYPE_QUERY1, False, [], unreal.DrawDebugTrace.NONE, True)
        if hit is not None:
            unreal.log_error("[desert] %s is blocked by %s" % (start.get_actor_label(), hit.to_tuple()[9].get_actor_label()))


if __name__ == "__main__":
    import import_city
    town = sys.argv[1] if len(sys.argv) > 1 else "riyadh"
    with open(os.path.join(REPO, "unreal", "Import", "Cities", town, "city.json"), encoding="utf-8") as f:
        ground = import_city.ground_of(json.load(f))
    main(town, ground[0], ground[1], import_city.DESERT_CLEAR)    # (then import_city.py scene: the navigation knows nothing of the new boulders)
