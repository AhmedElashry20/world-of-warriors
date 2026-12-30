"""Sets the roofs' things down on a district's houses (Tools/make_roofs.py made their shapes, city_looks.py
says which city has what), and the coping along the parapets. Needs the houses' heights, which the import
wrote (Import/Cities/<city>/tops.json). Called by import_look.py; or by itself on a level already made (safe to
run again):
    UnrealEditor-Cmd WorldOfWarriors.uproject -run=pythonscript -script="Tools/import_roofs.py cairo" -AllowCommandletRendering
By instances, asleep when far. Nothing on a mosque, a church or a fort."""

import array
import json
import math
import os
import random
import sys

import unreal

HERE = os.path.dirname(os.path.abspath(__file__))
REPO = os.path.dirname(os.path.dirname(HERE))
sys.path.insert(0, HERE)
import city_looks  # noqa: E402
import city_map  # noqa: E402
import city_materials as cm  # noqa: E402
import make_roofs  # noqa: E402

EAL = unreal.EditorAssetLibrary
FOLDER = "Roofs"
PACKAGE = "/Game/Cities/Roofs"
PARAPET = 0.7
HOUSES = ("house", "commercial", "public")
# How much room each takes (its radius, metres), and how far it is seen.
ROOM = {"stairs": 2.0, "stairs2": 2.0, "loft": 2.0, "reeds": 2.2, "sheet": 2.2, "washing": 2.2, "washing2": 1.7, "solar": 1.5, "cement": 1.4, "bricks": 1.2, "junk": 1.4, "junk2": 1.4, "mast": 0.5,
        "bars": 0.4, "bars2": 0.4, "vent": 0.3, "dish_small": 0.6, "cooler": 0.7, "desert": 0.9}
FAR = {"stairs": 1500.0, "stairs2": 1500.0, "loft": 1500.0, "cement": 1200.0, "steel": 1100.0, "black": 1100.0, "white": 1100.0, "blue": 1100.0, "reeds": 1000.0, "sheet": 1000.0, "solar": 900.0,
       "desert": 800.0, "coping": 700.0}
# These stand against the parapet, in line with it.
BY_WALL = ("steel", "black", "white", "blue", "cement", "bricks", "junk", "junk2", "cooler", "desert", "bars", "bars2", "stairs", "stairs2")
# The styles whose walls end in a plain parapet (the others have crests or merlons of their own).
COPED = ("cairene", "damascene", "gulf", "gulf_modern", "baghdadi", "maghrebi")


def say(text):
    unreal.log_warning("[roofs] " + text)


def material(name):
    path = cm.MASTERS + "/M_RoofThing"
    m = EAL.load_asset(path) if EAL.does_asset_exist(path) and name != "riyadh" else None
    if not m:
        class Things(cm.Graph):
            INCLUDE = "/Project/WowThings.ush"
        g = Things("M_RoofThing", two_sided=False)
        g.world()
        g.vertex_colour()
        g.add("Tint", g.node(unreal.MaterialExpressionPerInstanceCustomData3Vector, data_index=0, const_default_value=unreal.LinearColor(1, 1, 1, 1)))
        g.add("Age", g.node(unreal.MaterialExpressionPerInstanceCustomData, data_index=3, const_default_value=0.5))
        g.add("Any", g.node(unreal.MaterialExpressionPerInstanceRandom))
        g.picture("weather_tex", cm.weather(), "plain")
        g.colour("dust", (0.4, 0.3, 0.19, 1))
        m = g.finish("FWowSurface S = WowThing(Pw, Pdx, Pdy, Nw, float4(VRgb, VA), Tint, Age, Any, weather_tex, dust);")
    return m


def shapes(name):
    """{name: mesh}; made with Al-Dirah's, the same for every city."""
    names = list(make_roofs.THINGS)
    made = {n: EAL.load_asset("%s/SM_Roof_%s" % (PACKAGE, n)) for n in names if EAL.does_asset_exist("%s/SM_Roof_%s" % (PACKAGE, n))}
    if len(made) < len(names) or name == "riyadh":
        make_roofs.main()
        file = os.path.join(REPO, "unreal", "Import", "Look", "roofs")
        made = dict(zip(names, unreal.WowLookLibrary.make_meshes(file, PACKAGE, [material(name)], True)))
    return made


def taken(export, city):
    """The square metres of roof the map's own tanks and boxes stand on already."""
    out = set()
    kinds = {i for i, m in enumerate(city["materials"]) if m["kind"] == "roof_props"}
    with open(os.path.join(export, "city.bin"), "rb") as f:
        for m in city["meshes"]:
            for s in m["sections"]:
                if s["material"] in kinds:
                    f.seek(s["at"])
                    v = array.array("f")
                    v.frombytes(f.read(12 * s["vertices"]))
                    ox, oz = m["origin"][0], m["origin"][2]
                    out.update((math.floor(v[k] + ox), math.floor(v[k + 2] + oz)) for k in range(0, len(v), 3))
    return out


def main(name):
    """In the open level."""
    actors = unreal.get_editor_subsystem(unreal.EditorActorSubsystem)
    actors.destroy_actors([a for a in actors.get_all_level_actors() if str(a.get_folder_path()).split("/")[0] == FOLDER])
    export = os.path.join(REPO, "unreal", "Import", "Cities", name)
    plan, tops = city_map.path_of(REPO, name), os.path.join(export, "tops.json")
    if not os.path.exists(plan) or not os.path.exists(tops):
        return say("%s: no plan, or its houses' heights not known: nothing set down" % name)
    with open(plan, encoding="utf-8") as f:
        houses = json.load(f)["buildings"]
    with open(tops, encoding="utf-8") as f:
        tops = json.load(f)
    with open(os.path.join(export, "city.json"), encoding="utf-8") as f:
        city = json.load(f)
    houses = [b for b in houses if len(b["poly"]) >= 3]      # (FWowPlan leaves the others out, and tops.json with it)
    if len(houses) != len(tops):
        return unreal.log_error("[roofs] %s: %d houses, %d heights" % (name, len(houses), len(tops)))
    looks, meshes, full = city_looks.row(name), shapes(name), taken(export, city)
    (cx, cz), (hx, hz) = city["play"]["centre"], city["play"]["half"]
    reach = math.hypot(min(hx, city["size"][0] / 2.0), min(hz, city["size"][1] / 2.0)) + 60.0
    folder = "/Game/Cities/%s/Look" % name
    look = cm.dressed(94, "roof_things", folder, material(name), {}, {"dust": (city_looks.linear(looks["dust"]) + [1.0],)}, {}, REPO, export)
    rng = random.Random("roofs " + name)
    out = {n: ([], []) for n in meshes}
    up = {k: v for k, v in looks["up"].items() if k in meshes}
    paints, total = looks["paint"], float(sum(w for w, _ in looks["paint"]))
    cap = [v / 0.52 for v in city_looks.linear("#c4b89f")[:3]]

    def lay(thing, x, y, z, yaw, scale=(1.0, 1.0, 1.0), tint=(1.0, 1.0, 1.0), age=0.5):
        out[thing][0].append(unreal.Transform(unreal.Vector(-z * 100.0, x * 100.0, y * 100.0), unreal.Rotator(0.0, 0.0, math.degrees(yaw)), unreal.Vector(scale[2], scale[0], scale[1])))
        out[thing][1].extend((*tint, age))

    roofs = 0
    for b, top in zip(houses, tops):
        p = b["poly"]
        n = len(p)
        mx, mz = sum(q[0] for q in p) / n, sum(q[1] for q in p) / n
        if b["kind"] not in HOUSES or top < 2.5 or math.hypot(mx - cx, mz - cz) > reach:
            continue
        area = sum(p[i][0] * p[(i + 1) % n][1] - p[(i + 1) % n][0] * p[i][1] for i in range(n)) / 2.0
        way = 1.0 if area > 0 else -1.0
        area = abs(area)
        if area < 14.0:
            continue
        edges = []
        for i in range(n):
            a, q = p[i], p[(i + 1) % n]
            long = math.dist(a, q)
            if long > 0.3:
                ux, uz = (q[0] - a[0]) / long, (q[1] - a[1]) / long
                edges.append((a, long, ux, uz, -uz * way, ux * way))        # (the last two: into the house)
        k, paint = rng.random() * total, paints[0][1]
        for w, c in paints:
            paint = c
            k -= w
            if k <= 0:
                break
        coat = [0.25 + 0.75 * v / c for v, c in zip(city_looks.linear(paint), cap)]
        if city.get("style") in COPED:
            for a, long, ux, uz, ix, iz in edges:
                lay("coping", a[0] + ux * long / 2 + ix * 0.10, top - 0.012, a[1] + uz * long / 2 + iz * 0.10, math.atan2(uz, ux), (long + 0.10, 1.0, 1.0), coat, 0.4 + 0.5 * rng.random())
        roofs += 1
        y, here = top - PARAPET, []

        def free(x, z, room):
            hit, j = False, n - 1
            for i in range(n):
                (ax, az), (qx, qz) = p[i], p[j]
                if (az > z) != (qz > z) and x < (qx - ax) * (z - az) / (qz - az) + ax:
                    hit = not hit
                j = i
            if not hit or any(math.hypot(x - h[0], z - h[1]) < room + h[2] for h in here):
                return False
            for a, long, ux, uz, ix, iz in edges:
                t = min(max((x - a[0]) * ux + (z - a[1]) * uz, 0.0), long)
                if math.hypot(x - a[0] - ux * t, z - a[1] - uz * t) < room * 0.8 + 0.12:
                    return False
            r = int(room + 0.5)
            return not any((math.floor(x) + i, math.floor(z) + j) in full for i in range(-r, r + 1) for j in range(-r, r + 1))

        wanted = []
        if rng.random() < looks["stairs"] and area > 45:
            wanted.append(rng.choice(["stairs", "stairs2"]))
        for thing, often in up.items():
            # (A wide roof is not fuller in the same measure: they gather where the stair comes out.)
            mean = often * min(area, 90.0 + 0.35 * area) / 100.0
            many = int(mean) + (1 if rng.random() < mean - int(mean) else 0)
            wanted.extend([thing] * min(many, 5))
        for thing in wanted[:1] + rng.sample(wanted[1:], len(wanted) - 1) if wanted else []:
            room = ROOM.get(thing, 0.8)
            for _ in range(8):
                if thing in BY_WALL and edges:
                    a, long, ux, uz, ix, iz = rng.choice(edges)
                    if long < 2.0 * room + 0.4:
                        continue
                    t, off = rng.uniform(room, long - room), room * 0.8 + 0.2 + (rng.random() ** 2) * 1.2
                    x, z, yaw = a[0] + ux * t + ix * off, a[1] + uz * t + iz * off, math.atan2(uz, ux)
                    if ix * -math.sin(yaw) + iz * math.cos(yaw) < 0:
                        yaw += math.pi                                      # (its front to the roof, its back to the parapet)
                    yaw += rng.gauss(0.0, 0.05)
                else:
                    x, z = rng.uniform(min(q[0] for q in p), max(q[0] for q in p)), rng.uniform(min(q[1] for q in p), max(q[1] for q in p))
                    yaw = math.atan2(edges[0][3], edges[0][2]) + math.pi / 2 * rng.randrange(4) + rng.gauss(0.0, 0.08)
                if thing.startswith("dish"):
                    yaw = math.radians(38.0) + rng.gauss(0.0, 0.10)         # (all to the same few satellites, south-west)
                elif thing == "solar":
                    yaw = rng.gauss(0.0, 0.08)
                if free(x, z, room):
                    here.append((x, z, room))
                    big = 1.0 + rng.uniform(-0.08, 0.10)
                    lay(thing, x, y, z, yaw, (big, big, big), coat if thing.startswith("stairs") else (1.0, 1.0, 1.0), rng.random())
                    break
    count = 0
    for thing, (where, numbers) in out.items():
        mesh = meshes.get(thing)
        if not mesh or not where:
            continue
        count += len(where)
        unreal.WowLookLibrary.strew(mesh, where, numbers, "Roof_" + thing, FOLDER, FAR.get(thing, 450.0), thing not in ("vent", "mast"))
    for a in actors.get_all_level_actors():
        if str(a.get_folder_path()) == FOLDER:
            for c in a.get_components_by_class(unreal.InstancedStaticMeshComponent):
                c.set_material(0, look)
    say("%s: %d roofs, %d things on them" % (name, roofs, count))


if __name__ == "__main__":
    which = sys.argv[1] if len(sys.argv) > 1 else "riyadh"
    levels = unreal.get_editor_subsystem(unreal.LevelEditorSubsystem)
    levels.load_level("/Game/Maps/" + "".join(w.capitalize() for w in which.split("_")))
    main(which)
    levels.save_current_level()
    say("saved")
