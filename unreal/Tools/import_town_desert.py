"""Brings in the open desert round Najd's walled town (make_town_desert.py's shapes and places), with
Al-Dirah's boulders, worn walls, heaps, dry grass, palms and Tuwaiq. Called by import_city.py town."""

import json
import math
import os
import random
import sys

import unreal

HERE = os.path.dirname(os.path.abspath(__file__))
sys.path.insert(0, HERE)
import city_materials as cm  # noqa: E402
import import_desert  # noqa: E402

EAL = unreal.EditorAssetLibrary
CITY = unreal.WowCityLibrary
FOLDER = "Cities/TownDesert"


# The two sides start out in the dunes, this far from the square (metres): the walls stand 124 m from it.
STARTS_NEAR = 110.0


def places():
    with open(os.path.join(import_desert.SHAPES, "TownDesert.json"), encoding="utf-8") as f:
        return json.load(f)


def widen(city):
    """The match's ground out into the dunes, with somewhere to stand there and things to find; and the
    dunes' own sand among the town's materials (last)."""
    more = places()
    land = next(m for m in city["materials"] if m["kind"] == "terrain")
    sand = {"albedo_tex": "diff_2k", "normal_tex": "nor_gl_2k", "rough_tex": "rough_2k"}
    city["materials"].append(dict(land, name="dunes", params=dict(land["params"], town_radius=0.0),
                                  textures=dict(land["textures"], **{k: "res://assets/textures/desert_sand_ripples/desert_sand_ripples_%s.jpg" % v for k, v in sand.items()})))
    city["play"]["half"] = [more["play"]] * 2
    city["size"] = [more["play"] * 2 + 40] * 2
    city["starts_near"] = STARTS_NEAR
    city["streets"] = city["streets"] + more["stand"]
    city["loot"] = city["loot"] + more["loot"]


def solid(name, looks):
    """A copy of one of Al-Dirah's that stops soldiers (there the cover's boxes do)."""
    path = "/Game/Cities/town/Meshes/Ruin%s" % name
    if EAL.does_asset_exist(path):
        EAL.delete_asset(path)
    m = EAL.duplicate_asset("%s/%s" % (import_desert.HOME, name), path)
    if looks:
        m.set_material(0, looks)
    CITY.set_solid(m, True)
    EAL.save_loaded_asset(m)
    return m


def main(city):
    p = places()
    rand = random.Random(3)
    looks = {}
    for i, m in enumerate(city["materials"]):
        if m["kind"] == "terrain":
            looks["sand"] = "MI_%02d_terrain" % i      # (the last)
        elif m["kind"] == "building" and "clay" in m["textures"].get("albedo_tex", ""):
            looks["mud"] = "MI_%02d_building" % i
    looks = {k: EAL.load_asset("/Game/Cities/town/Materials/" + v) for k, v in looks.items()}
    actors = unreal.get_editor_subsystem(unreal.EditorActorSubsystem)
    actors.destroy_actors([a for a in actors.get_all_level_actors() if str(a.get_folder_path()) == FOLDER])
    at = lambda x, y, z: unreal.Vector(-z * 100.0, x * 100.0, y * 100.0)
    one = [unreal.Transform()]
    # (Not Nanite: what is walked on is exactly what is seen.)
    CITY.scatter(import_desert.mesh("TownDunes", looks["sand"], solid=True, nanite=False), one, "Dunes", FOLDER, 0.0, True)
    CITY.scatter(import_desert.mesh("TownFar", looks["sand"]), one, "DunesFar", FOLDER, 0.0, False)
    CITY.scatter(EAL.load_asset(import_desert.HOME + "/Tuwaiq"), one, "Tuwaiq", FOLDER, 0.0, False)

    def turned(q, yaw, size, lean=0.0, sink=0.0):
        s = unreal.Vector(size, size, size) if not isinstance(size, tuple) else unreal.Vector(*size)
        return unreal.Transform(at(q[0], q[1] - sink, q[2]), unreal.Rotator(rand.uniform(-lean, lean), rand.uniform(-lean, lean), yaw), s)

    wall = solid("MudWall", looks["mud"])
    # (Its length lies along Unreal's y; a turn in the rules' plan is the same turn there.)
    CITY.scatter(wall, [turned(q, math.degrees(q[3]), (1.15, 1.0, q[4]), 1.5, 0.12) for q in p["walls"]], "Ruins", FOLDER, 0.0, True)
    heaps = [solid("Heap_%d" % k, None) for k in range(3)]
    for k, m in enumerate(heaps):
        CITY.scatter(m, [turned(q, math.degrees(q[3]), q[4], 0.0, 0.05) for q in p["heaps"][k::3]], "Heaps_%d" % k, FOLDER, 0.0, True)
    for k in range(3):
        CITY.scatter(EAL.load_asset("%s/Boulder_%d" % (import_desert.HOME, k)), [turned(q, q[3], q[4], 12.0, 0.12 * q[4]) for q in p["boulders"][k::3]], "Boulders_%d" % k, FOLDER, 0.0, True)
    green = ["Bush_%d" % k for k in range(3)] + ["Grass_%d" % k for k in range(3)]
    grown = [[] for _ in green]
    for q in p["plants"]:
        grown[rand.choice((0, 1, 2, 3, 3, 4, 4, 5, 5))].append(turned(q, q[3], q[4]))
    for n, where in zip(green, grown):
        CITY.scatter(EAL.load_asset("%s/%s" % (import_desert.HOME, n)), where, n, FOLDER, 0.0, False)
    for s in (0, 1):
        stand = [turned(q, rand.uniform(0, 360), q[3]) for q in p["palms"][s::2]]
        CITY.scatter(EAL.load_asset("%s/PalmTrunk_%d" % (import_desert.HOME, s)), stand, "PalmTrunks_%d" % s, FOLDER, 0.0, False)
        for k in (0, 1):
            CITY.scatter(EAL.load_asset("%s/PalmCrown_%d_%d" % (import_desert.HOME, s, k)), stand[k::2], "PalmCrowns_%d_%d" % (s, k), FOLDER, 0.0, False)
    import_desert.say("the town's: " + ", ".join("%d %s" % (len(v), k) for k, v in p.items() if isinstance(v, list)))
