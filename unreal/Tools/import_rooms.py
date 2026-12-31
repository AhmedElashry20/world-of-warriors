"""The open houses' ground floors furnished, inside the editor: a floor laid in each, the majlis' cushions, rug,
coffee, carpets on the walls, a lantern, a chest or shelves in the corners (Tools/streets/home.py), in the
places where the map had its plain blocks (city_map.gd _furnish: seen only, nobody is held up by them).

    python3 Tools/import_rooms.py                            writes the shapes (outside the editor)
    UnrealEditor-Cmd ... -run=pythonscript -script="Tools/import_rooms.py kit"
    UnrealEditor-Cmd ... -run=pythonscript -script="Tools/import_rooms.py riyadh cairo ..."

Run again after a district's streets are set out anew."""

import json
import math
import os
import random
import struct
import sys
import zlib

HERE = os.path.dirname(os.path.abspath(__file__))
REPO = os.path.normpath(os.path.join(HERE, "..", ".."))
sys.path.insert(0, HERE)
sys.path.insert(0, os.path.join(HERE, "streets"))      # (first: `kit` is the shapes', not the weapons')
FROM = os.path.join(REPO, "unreal", "Import", "Rooms")

from home import RUGS  # noqa: E402      (now: the other tools put this folder's own `kit` before the shapes')

try:
    import unreal
except ImportError:
    unreal = None

FOLDER = "Rooms"
MESHES = "/Game/Streets/Rooms"
TOP = 0.012            # how far a floor lies above the ground it covers
# What each district's floors are of: (kind (Shaders/WowRooms.ush), how many in ten, its tones).
CREAM, GREY, GYPSUM = ("#c2b494", "#b5a482", "#ad9a76"), ("#a09a8c", "#928c7f", "#aa9f8a"), ("#b3946a", "#a3845a", "#b89e76")
OLD = ((5, 5, GYPSUM), (0, 2, CREAM), (4, 2, CREAM), (3, 1, CREAM))
LEVANT = ((1, 3, CREAM), (2, 3, CREAM), (0, 2, GREY), (3, 2, CREAM))
NILE = ((1, 2, CREAM), (2, 2, CREAM), (0, 3, GREY), (3, 2, CREAM), (5, 1, GREY))
GULF = ((4, 5, CREAM), (0, 3, GREY), (3, 2, CREAM))
TILED = ((1, 5, CREAM), (2, 3, CREAM), (3, 1, CREAM), (0, 1, GREY))
FLOORS = {"riyadh": OLD, "town": OLD, "khartoum": OLD, "riyadh_olaya": GULF, "jeddah": LEVANT, "jeddah_hamra": GULF, "dubai": OLD, "deira": GULF, "abudhabi": GULF,
          "cairo": NILE, "cairo_downtown": LEVANT, "damascus": LEVANT, "beirut": LEVANT, "amman": LEVANT, "baghdad": TILED, "tripoli": LEVANT, "algiers": LEVANT}


def say(text):
    unreal.log_warning("[rooms] " + text)


# ---------------------------------------------------------------- The rooms, from the export

def placed(city, folder, mesh):
    """The places the export gives one of its instanced things: (x, z, yaw, along, across, colour)."""
    out = []
    for g in city["instances"]:
        if g["mesh"] != mesh:
            continue
        with open(os.path.join(folder, "city.bin"), "rb") as f:
            f.seek(g["at"])
            for _ in range(g["count"]):
                v = struct.unpack("<20f", f.read(80))
                out.append((v[9], v[11], math.degrees(math.atan2(-v[2], v[0])), math.hypot(v[0], v[2]), math.hypot(v[6], v[8]), v[12:15]))
    return out


def furniture(city):
    """The export's names for the cushion and the rug: (cushion, rug)."""
    cloth = {i for i, m in enumerate(city["materials"]) if m["kind"] == "furniture"}
    many = {g["mesh"] for g in city["instances"]}
    found = [(m["name"], sum(s["vertices"] for s in m["sections"])) for m in city["meshes"] if m["name"] in many and any(s["material"] in cloth for s in m["sections"])]
    found = [n for n, _ in sorted(found, key=lambda t: -t[1])]
    return (found + [None, None])[:2]


def baked(city, folder):
    """Baghdad's furniture is drawn into its houses' meshes (scenes/maps/styles/baghdadi_home.gd): the cushions, the
    carpets and the ceiling fans among it, as placed() gives them, and the box each stands in: {seats, rugs, fans, boxes}."""
    cloth = {i for i, m in enumerate(city["materials"]) if m["kind"] == "furniture"}
    out = {"seats": [], "rugs": [], "fans": [], "boxes": []}
    with open(os.path.join(folder, "city.bin"), "rb") as f:
        for m, s in ((m, s) for m in city["meshes"] for s in m["sections"] if s["material"] in cloth):
            n, o = s["vertices"], m["origin"]
            f.seek(s["at"])
            v = struct.unpack("<%df" % (3 * n), f.read(12 * n))
            f.seek(s["at"] + 24 * n)
            t = struct.unpack("<%df" % (2 * n), f.read(8 * n))
            f.seek(s["at"] + 40 * n)
            c = f.read(4 * n)

            def p(i):
                return tuple(v[3 * i + a] + o[a] for a in range(3))
            k = 0
            while k + 6 <= n:
                a, b, d = p(k), p(k + 1), p(k + 2)
                level = abs(a[1] - b[1]) < 1e-3 and abs(a[1] - d[1]) < 1e-3
                tall = a[1] - min(v[3 * i + 1] + o[1] for i in range(k, k + 30)) if level and k + 30 <= n else 0.0
                if tall < 0.004:
                    if level and abs(t[2 * k + 1] - 0.5) > 0.01:
                        # A carpet: its corners by their place in the picture (the first, along it, across it).
                        at_ = {(t[2 * i] > 0.5, t[2 * i + 1] > 0.5): p(i) for i in range(k, k + 6)}
                        a, b, e, d = at_[False, False], at_[False, True], at_[True, True], at_[True, False]
                        x, z = (a[0] + e[0]) / 2, (a[2] + e[2]) / 2
                        yaw = math.degrees(math.atan2(-(b[2] - a[2]), b[0] - a[0]))
                        one = (x, z, yaw, math.dist(a, b), math.dist(a, d), (1.0, 1.0, 1.0))
                        out["rugs"].append(one)
                        out["boxes"].append((x, a[1], z, yaw, one[3], 0.01, one[4]))
                    k += 6
                    continue
                wide, deep = math.dist(a, b), math.dist(b, d)
                yaw = math.degrees(math.atan2(-(b[2] - a[2]), b[0] - a[0]))
                if abs(wide - 0.98) < 0.006 and abs(tall - 0.13) < 0.006 and abs(deep - 0.7) < 0.006:
                    x, z = (a[0] + b[0]) / 2, (a[2] + b[2]) / 2
                    g = math.radians(yaw)
                    out["seats"].append((x, z, yaw, 1.0, 1.0, tuple(q / 255.0 for q in c[4 * k:4 * k + 3])))
                    out["boxes"].append((x + 0.35 * math.sin(g), a[1] + 0.12, z + 0.35 * math.cos(g), yaw, 0.98, 0.5, 0.7))
                elif abs(wide - 0.04) < 0.003 and abs(tall - 0.42) < 0.006 and abs(deep - 0.04) < 0.003:
                    x, z = (a[0] + d[0]) / 2, (a[2] + d[2]) / 2
                    out["fans"].append((x, z, a[1]))
                    out["boxes"].append((x, a[1] - 0.275, z, 0.0, 1.5, 0.55, 1.5))
                k += 30
    return out


def triangles(poly):
    """A plain outline cut into triangles (ears), the corners' numbers."""
    n = len(poly)
    area = sum(poly[i][0] * poly[(i + 1) % n][1] - poly[(i + 1) % n][0] * poly[i][1] for i in range(n))
    left = list(range(n)) if area > 0 else list(range(n))[::-1]
    out = []

    def turn(a, b, c):
        return (b[0] - a[0]) * (c[1] - a[1]) - (b[1] - a[1]) * (c[0] - a[0])
    guard = 0
    while len(left) > 3 and guard < 4000:
        guard += 1
        for k in range(len(left)):
            i, j, m = left[k - 1], left[k], left[(k + 1) % len(left)]
            a, b, c = poly[i], poly[j], poly[m]
            if turn(a, b, c) <= 1e-9:
                continue
            if any(turn(a, b, poly[q]) >= 0 and turn(b, c, poly[q]) >= 0 and turn(c, a, poly[q]) >= 0 for q in left if q not in (i, j, m)):
                continue
            out.append((i, j, m))
            left.pop(k)
            break
        else:
            left.pop(min(range(len(left)), key=lambda k: abs(turn(poly[left[k - 1]], poly[left[k]], poly[left[(k + 1) % len(left)]]))))
    if len(left) == 3:
        out.append(tuple(left))
    return out


def rooms(name, city, folder):
    """The furnished houses: [{poly, seats, rug}]."""
    import city_map
    path = city_map.path_of(REPO, name)
    if os.path.exists(path):
        with open(path, encoding="utf-8") as f:
            houses = json.load(f)["buildings"]
    else:
        # (The walled town was drawn by hand: its houses are read off their walls' feet.)
        houses = [{"poly": city_map._straight(ring)} for ring, _ in city_map.standing(folder)]
    cushion, carpet = furniture(city)
    grid = {}
    for k, h in enumerate(houses):
        xs, zs = [p[0] for p in h["poly"]], [p[1] for p in h["poly"]]
        for i in range(int(min(xs) // 16), int(max(xs) // 16) + 1):
            for j in range(int(min(zs) // 16), int(max(zs) // 16) + 1):
                grid.setdefault((i, j), []).append(k)

    def house(x, z):
        return next((k for k in grid.get((int(x // 16), int(z // 16)), []) if city_map._inside(x, z, houses[k]["poly"])), None)
    out, lost = {}, 0
    own = {} if cushion or carpet else baked(city, folder)
    for what, mesh in (("seats", cushion), ("rugs", carpet)):
        for p in own[what] if own else placed(city, folder, mesh) if mesh else []:
            k = house(p[0], p[1])
            if k is None:
                lost += 1
                continue
            out.setdefault(k, {"poly": [tuple(q) for q in houses[k]["poly"]], "seats": [], "rugs": []})[what].append(p)
    return list(out.values()), lost, own


TIMBER = ("riyadh", "town", "khartoum", "dubai")       # (where a ceiling is of beams and palm)


def timbered(name, h):
    return name in TIMBER and h["even"]


def frame(poly):
    """The house's own directions: a corner, and the way its longest wall runs."""
    n = len(poly)
    a, b = max(((poly[i], poly[(i + 1) % n]) for i in range(n)), key=lambda e: math.dist(*e))
    run = math.dist(a, b)
    return a, (b[0] - a[0]) / run, (b[1] - a[1]) / run


def across(poly, a, ux, uz, u):
    """The stretches of the line across the house, `u` metres along its longest wall, that lie in it."""
    own = [((x - a[0]) * ux + (z - a[1]) * uz, (z - a[1]) * ux - (x - a[0]) * uz) for x, z in poly]
    cuts = sorted(v0 + (u - u0) / (u1 - u0) * (v1 - v0) for (u0, v0), (u1, v1) in zip(own, own[1:] + own[:1]) if (u0 > u) != (u1 > u))
    return list(zip(cuts[::2], cuts[1::2]))


def stations(h, step):
    a, ux, uz = h["frame"]
    us = [(x - a[0]) * ux + (z - a[1]) * uz for x, z in h["poly"]]
    n = max(1, int((max(us) - min(us)) / step))
    first = min(us) + (max(us) - min(us) - (n - 1) * step) / 2
    return [first + i * step for i in range(n)]


def beams(h):
    """The ceiling's beams, the short way over: (x, z, length, yaw)."""
    a, ux, uz = h["frame"]
    out = []
    for u in stations(h, 0.62):
        for v0, v1 in across(h["poly"], a, ux, uz, u):
            v = (v0 + v1) / 2
            if v1 - v0 > 0.6:
                out.append((a[0] + u * ux - v * uz, a[1] + u * uz + v * ux, v1 - v0 - 0.04, math.degrees(math.atan2(-uz, ux))))
    return out


def inside_spots(h):
    """Places all over the room, 0.4 m off its walls."""
    a, ux, uz = h["frame"]
    out = []
    for u in stations(h, 0.9):
        for v0, v1 in across(h["poly"], a, ux, uz, u):
            n = max(1, int((v1 - v0 - 0.8) / 0.9))
            for i in range(n + 1):
                v = v0 + 0.4 + (v1 - v0 - 0.8) * i / n
                if v1 - v0 > 0.9:
                    out.append((a[0] + u * ux - v * uz, a[1] + u * uz + v * ux))
    return out[:400]


# ---------------------------------------------------------------- In the editor

def floor_material():
    import street_materials as sm
    from looks import LAYERS

    class Rooms(sm.Graph):
        INCLUDE = "/Project/WowRooms.ush"
    g = Rooms("M_RoomFloor")
    g.vertex_colour()
    g.uv()
    g.uv("Share", 1, slope=False)
    g.array("Grain", unreal.EditorAssetLibrary.load_asset(sm.TEXTURES + "/T_StreetGrain"))
    g.array("Relief", unreal.EditorAssetLibrary.load_asset(sm.TEXTURES + "/T_StreetRelief"), True)
    n = [LAYERS.index(k) for k in ("concrete", "dirt", "plaster")]
    g.finish("FWowSurface S = WowRoomFloor(Uv, Uvx, Uvy, WowLinear(VRgb), Share, Grain, Relief, %d.0f, %d.0f, %d.0f);" % tuple(n), tangent=True)
    # A painted wall, and the wardrobes and beds along it (Baghdad's, which are in its houses' own meshes).
    g = Rooms("M_RoomWall")
    g.vertex_colour()
    g.world()
    g.array("Grain", unreal.EditorAssetLibrary.load_asset(sm.TEXTURES + "/T_StreetGrain"))
    g.array("Relief", unreal.EditorAssetLibrary.load_asset(sm.TEXTURES + "/T_StreetRelief"), True)
    g.finish("FWowSurface S = WowRoomWall(Pw, Pdx, Pdy, Nw, WowLinear(VRgb), Grain, Relief, %d.0f, %d.0f);" % (n[2], n[1]))


def kit():
    import import_streets as st
    floor_material()
    said = st.LIB.make_meshes(os.path.join(FROM, "rooms"), MESHES, st.materials(), st.surfaces(), [])
    say(said or "NO shapes were made")


def level_folder(name):
    return "/Game/Cities/" + name


def lay_floors(name, homes, folder):
    """All the district's floors as one mesh, each in its house's own directions."""
    import import_streets as st
    from kit import Shape, rgb, write
    s = Shape("Floors_%s" % name, "concrete")
    s.of("floor")
    kinds = [(k, tones) for k, n, tones in FLOORS.get(name, OLD) for _ in range(n)]
    for h in homes:
        r = random.Random(zlib.crc32(("%.1f %.1f" % h["poly"][0]).encode()))
        kind, tones = r.choice(kinds)
        if timbered(name, h):
            # Its ceiling: split palm trunks over the beams.
            s.paint, s.sway, s.col = 6 / 8.0, r.random(), rgb(r.choice(("#8a6440", "#7a5636", "#94704a")))
            a, ux, uz = h["frame"]
            k = [s.corner((x, y + h["roof"] - 0.012, z), (0, -1, 0), ((x - a[0]) * ux + (z - a[1]) * uz, (z - a[1]) * ux - (x - a[0]) * uz)) for (x, z), y in zip(h["poly"], h["heights"])]
            for t in triangles(h["poly"]):
                s.face(k[t[0]], k[t[1]], k[t[2]])
        s.paint, s.sway, s.col = kind / 8.0, r.random(), rgb(r.choice(tones))
        poly = h["poly"]
        a, ux, uz = h["frame"]
        k = [s.corner((x, y + TOP, z), (0, 1, 0), ((x - a[0]) * ux + (z - a[1]) * uz, (z - a[1]) * ux - (x - a[0]) * uz)) for (x, z), y in zip(poly, h["heights"])]
        for t in triangles(poly):
            # (Seen from above: x to the right and z towards one, a turn from x to z is the under side.)
            s.face(k[t[0]], k[t[2]], k[t[1]])
    os.makedirs(FROM, exist_ok=True)
    write([s], os.path.join(FROM, "floors_" + name))
    looks_ = dict(st.materials(), floor=unreal.EditorAssetLibrary.load_asset("/Game/Streets/Materials/M_RoomFloor"))
    said = st.LIB.make_meshes(os.path.join(FROM, "floors_" + name), "/Game/Cities/%s/Meshes" % name, looks_, st.surfaces(), [])
    if not said:
        unreal.log_error("[rooms] %s: no floors were made" % name)
    return unreal.EditorAssetLibrary.load_asset("/Game/Cities/%s/Meshes/Floors_%s" % (name, name))


def window_backs(name, homes, things):
    """The street's windows and shops come through an open house's wall into its room, as a bare board (Tools/kit/parts.py,
    back_of): each gets its room's side, a window's leaves and curtains or the planks of a shop's door."""
    import city_map
    n = 0
    for a in unreal.get_editor_subsystem(unreal.EditorActorSubsystem).get_all_level_actors():
        for c in a.get_components_by_class(unreal.InstancedStaticMeshComponent):
            mesh = c.get_editor_property("static_mesh")
            if not mesh or "/Fronts/" not in mesh.get_path_name() or not mesh.get_name().endswith("_thin"):
                continue
            box = mesh.get_bounding_box()
            wide, low, high = box.max.y - box.min.y, box.min.z, box.max.z
            shop = high > 280.0
            for i in range(c.get_instance_count()):
                t = c.get_instance_transform(i, True)
                if t.translation.z + (low + high) / 2 > 260.0 + 100.0 * min(h["y"] for h in homes):
                    continue
                back = t.transform_location(unreal.Vector(box.max.x if box.max.x < 16.0 else 14.6, 0.0, 0.0))
                into = t.transform_location(unreal.Vector(box.max.x + 30.0, 0.0, 0.0))
                x, z = into.y / 100.0, -into.x / 100.0
                home = next((h for h in near_homes(homes, x, z) if city_map._inside(x, z, h["poly"])), None)
                if home is None or not -30.0 < t.translation.z - 100.0 * home["y"] < 230.0:
                    continue
                yaw = t.rotation.rotator().yaw + 180.0
                s = t.scale3d
                if shop:
                    kind, size = "home_shopback", unreal.Vector(1.0, s.y * wide / 272.0, s.z * (high - low) / 331.0)
                else:
                    kind = "home_window_%d" % (zlib.crc32(("%.0f %.0f w" % home["poly"][0]).encode()) % 3)
                    size = unreal.Vector(1.0, s.y * wide / 132.0, s.z * (high - low) / 170.0)
                    # (The shape's foot is at 0, as the board's is but for its margin.)
                    back.z += (low + 6.0) * s.z
                things.setdefault(kind, []).append(unreal.Transform(back, unreal.Rotator(0.0, 0.0, yaw), size))
                n += 1
    say("%s: %d windows and shops seen from their rooms" % (name, n))
    return n


def near_homes(homes, x, z, size=16.0):
    """The open houses about a place."""
    if not hasattr(near_homes, "grid") or near_homes.of is not homes:
        near_homes.of, near_homes.grid = homes, {}
        for h in homes:
            xs, zs = [p[0] for p in h["poly"]], [p[1] for p in h["poly"]]
            for i in range(int(min(xs) // size), int(max(xs) // size) + 1):
                for j in range(int(min(zs) // size), int(max(zs) // size) + 1):
                    near_homes.grid.setdefault((i, j), []).append(h)
    return near_homes.grid.get((int(x // size), int(z // size)), [])


def main(name):
    import import_city as ic
    import import_streets as st
    import layout
    import relief
    LIB, at = st.LIB, st.place_at
    level = ic.level_of(name)
    levels = unreal.get_editor_subsystem(unreal.LevelEditorSubsystem)
    if not unreal.EditorAssetLibrary.does_asset_exist(level):
        return unreal.log_error("[rooms] no level %s" % level)
    levels.load_level(level)
    folder = os.path.join(REPO, "unreal", "Import", "Cities", name)
    with open(os.path.join(folder, "city.json"), encoding="utf-8") as f:
        city = json.load(f)
    actors = st.level_actors()
    actors.destroy_actors([a for a in actors.get_all_level_actors() if str(a.get_folder_path()).split("/")[0] == FOLDER])
    LIB.make_ready()
    homes, lost, drawn = rooms(name, city, folder)
    if not homes:
        return say("%s: no open houses" % name)
    # The map's own blocks go.
    gone, old = 0, set(furniture(city)) - {None}
    for a in actors.get_all_level_actors():
        for c in a.get_components_by_class(unreal.InstancedStaticMeshComponent):
            mesh = c.get_editor_property("static_mesh")
            if mesh and mesh.get_name() in old and "/Cities/" in mesh.get_path_name():
                gone += c.get_instance_count()
                c.clear_instances()
    if drawn.get("boxes"):
        # (And what is drawn into the houses themselves, whose walls take a painter's hand.)
        look = "%s/Materials/MI_%02d_furniture" % (level_folder(name), next(i for i, m in enumerate(city["materials"]) if m["kind"] == "furniture"))
        paint = unreal.EditorAssetLibrary.load_asset(look)
        boxes = [unreal.Transform(at(x, y, z), unreal.Rotator(0.0, 0.0, -yaw), unreal.Vector(100 * deep, 100 * wide, 100 * tall)) for x, y, z, yaw, wide, tall, deep in drawn["boxes"]]
        gone = unreal.WowCityLibrary.take_pieces(paint, boxes)
        unreal.MaterialEditingLibrary.set_material_instance_parent(paint, unreal.EditorAssetLibrary.load_asset("/Game/Streets/Materials/M_RoomWall"))
        unreal.MaterialEditingLibrary.update_material_instance(paint)
        unreal.EditorAssetLibrary.save_loaded_asset(paint)
    # How high each stands.
    for h in homes:
        spots = h["rugs"] or h["seats"]
        h["at"] = (sum(p[0] for p in spots) / len(spots), sum(p[1] for p in spots) / len(spots)) if h["rugs"] else (h["seats"][0][0], h["seats"][0][1])
    for h in homes:
        # (0 in a flat district; over Baghdad's own tiles.)
        h["y"] = y = relief.floor_at(name, *h["at"]) + (0.022 if drawn else 0.0)
        h["heights"] = [y] * len(h["poly"])
        h["frame"] = frame(h["poly"])
        h["spots"] = inside_spots(h)

    def ceilings(spots):
        """How high over the floor each place's ceiling is (metres; 9.5: none)."""
        ways = LIB.ways_clear([at(x, y + 0.9, z) for x, y, z in spots], [at(x, y + 9.5, z) for x, y, z in spots])
        return [0.9 + 8.6 * w for w in ways]
    every = [(x, h["y"], z) for h in homes for x, z in h["spots"]]
    lies = iter(LIB.floors_at([at(*p) for p in every], 100.0, 150.0))
    found = iter(ceilings(every))
    for h, own in zip(homes, ceilings([(h["at"][0], h["y"], h["at"][1]) for h in homes])):
        heights = [next(found) for _ in h["spots"]]
        h["roof"] = own if 2.2 < own < 7.0 else None
        # (Where a stair goes up through it, or a beam's own shape hangs: left as it is.)
        h["even"] = h["roof"] is not None and all(abs(v - own) < 0.06 for v in heights)
        # (Where a street's paving runs on into the house, a hand's thickness of it: the floor goes over it.)
        paved = [v for v in (next(lies) / 100.0 - h["y"] for _ in h["spots"]) if 0.015 < v < 0.05]
        if len(paved) > 0.04 * len(h["spots"]) and not drawn:
            up = max(paved) + 0.004 - TOP
            h["y"] += up
            h["heights"] = [v + up for v in h["heights"]]
            h["roof"] = h["roof"] and h["roof"] - up
    floors = lay_floors(name, homes, folder)
    if floors:
        LIB.place(floors, [unreal.Transform(at(0, 0, 0), unreal.Rotator(), unreal.Vector(1, 1, 1))], [], {}, "Floors", FOLDER, 0.0, False, False)
    things = {}

    def put(n, x, y, z, yaw, size=(1.0, 1.0, 1.0)):
        things.setdefault(n, []).append(unreal.Transform(at(x, y, z), unreal.Rotator(0.0, 0.0, -yaw), unreal.Vector(size[2], size[0], size[1])))
    corners, hung = [], []
    for h in homes:
        r = random.Random(zlib.crc32(("%.1f %.1f x" % h["poly"][0]).encode()))
        y = h["y"] + TOP
        colour = h["seats"][0][5] if h["seats"] else None
        # (The map's five colours, known by their hue.)
        mine = [(0.78, 0.16, 0.12), (0.62, 0.1, 0.16), (0.26, 0.46, 0.3), (0.86, 0.6, 0.2), (0.26, 0.34, 0.62)]
        k = min(range(5), key=lambda i: sum((a - b) ** 2 for a, b in zip(mine[i], colour))) if colour else 0
        walls = {}
        for x, z, yaw, _, _, _ in h["seats"]:
            put("home_seat_%d" % k, x, y, z, yaw)
            a = math.radians(yaw)
            # A wall is its direction and how far off it lies; along it, in order.
            walls.setdefault((round(yaw), round((x * math.sin(a) + z * math.cos(a)) * 5)), []).append((x * math.cos(a) - z * math.sin(a), x, z, yaw))
        for wall in walls.values():
            wall.sort()
            for i in range(2, len(wall), 3):
                if abs(wall[i][0] - wall[i - 1][0] - 1.02) < 0.05:
                    put("home_rest_%d" % k, (wall[i][1] + wall[i - 1][1]) / 2, y, (wall[i][2] + wall[i - 1][2]) / 2, wall[i][3])
            if len(wall) >= 3 and r.random() < 0.7:
                _, x, z, yaw = wall[len(wall) // 2]
                a = math.radians(yaw)
                off = 0.058 if drawn else 0.075          # (Baghdad's walls have a skin of plaster)
                hung.append(("home_hanging_%d" % r.randrange(5), x - off * math.sin(a), y + 2.45, z - off * math.cos(a), yaw))
        for x, z, yaw, along, across, _ in h["rugs"]:
            put("home_rug_%d" % r.randrange(len(RUGS) + 2), x, y, z, yaw, (along, 1.0, across))
            put("home_coffee_%d" % (r.random() < 0.45), x, y + 0.018, z, yaw + r.choice((0, 180)) + r.uniform(-12, 12))
            if h["roof"] and not drawn:
                put("home_lamp_%d" % r.randrange(3), x, h["y"] + h["roof"] - (0.03 if timbered(name, h) else 0.0), z, r.uniform(0, 90))
        if timbered(name, h):
            for x, z, long_, yaw in beams(h):
                put("home_beam_%d" % r.randrange(3), x, h["y"] + h["roof"] - 0.075, z, yaw, (1.0, 1.0, long_))
        if drawn:
            continue            # (its corners have their wardrobe, their television, their fridge)
        poly, n = h["poly"], len(h["poly"])
        side = 1.0 if ground_area(poly) > 0 else -1.0
        for i in range(n):
            a, b, c = poly[i - 1], poly[i], poly[(i + 1) % n]
            p, q = math.dist(a, b), math.dist(b, c)
            if p < 1.8 or q < 1.8:
                continue
            u, v = ((b[0] - a[0]) / p, (b[1] - a[1]) / p), ((c[0] - b[0]) / q, (c[1] - b[1]) / q)
            if (u[0] * v[1] - u[1] * v[0]) * side < 0.7:
                continue            # (only a square inner corner takes a chest)
            m = (-v[1] * side, v[0] * side)            # into the room, off the wall b-c
            corners.append((h, r, (b[0] + v[0] * 0.95 + m[0] * 0.26, b[1] + v[1] * 0.95 + m[1] * 0.26), m, (b, v, m)))
    turn = random.Random(17)
    for x, z, y in drawn.get("fans", []):
        put("home_fan", x, y, z, turn.uniform(0, 90))
    # A carpet where the wall is bare from end to end: nothing of a window or a bay comes through it there.
    ways = []
    for _, x, y, z, yaw in hung:
        a = math.radians(yaw)
        for side in (-0.75, -0.3, 0.3, 0.75):
            for low in (0.15, 0.8, 1.5):
                q = (x + side * math.cos(a), y - low, z - side * math.sin(a))
                ways.append((at(q[0] + 1.4 * math.sin(a), q[1], q[2] + 1.4 * math.cos(a)), at(q[0] + 0.03 * math.sin(a), q[1], q[2] + 0.03 * math.cos(a))))
    free = LIB.ways_clear([w[0] for w in ways], [w[1] for w in ways])
    for k, one in enumerate(hung):
        if min(free[12 * k:12 * k + 12]) > 0.995:
            put(*one)
    window_backs(name, homes, things)
    doors = layout.make(name, REPO).g.doors
    near = {}
    for x, z, _, _ in doors:
        near.setdefault((int(x // 4), int(z // 4)), []).append((x, z))
    over = ceilings([(p[0], h["y"], p[1]) for h, _, p, _, _ in corners])
    under = LIB.floors_at([at(p[0], h["y"], p[1]) for h, _, p, _, _ in corners], 200.0, 300.0)
    clear = LIB.ways_clear([at(h["at"][0], h["y"] + 0.9, h["at"][1]) for h, _, _, _, _ in corners], [at(p[0], h["y"] + 0.9, p[1]) for h, _, p, _, _ in corners])
    used, why = {}, {}
    for (h, r, p, m, _), roof, floor, way in zip(corners, over, under, clear):
        why["looked at"] = why.get("looked at", 0) + 1
        if used.get(id(h), 0) >= 3 or abs(roof - (h["roof"] or 0.0)) > 0.25 or abs(floor / 100.0 - h["y"]) > 0.06 or way < 0.98:
            for k, bad in (("ceiling", abs(roof - (h["roof"] or 0.0)) > 0.25), ("floor", abs(floor / 100.0 - h["y"]) > 0.06), ("way", way < 0.98)):
                why[k] = why.get(k, 0) + bool(bad)
            continue
        if any(math.dist(p, s[:2]) < 0.98 for s in h["seats"]) or any(math.dist(p, s[:2]) < 0.6 + s[3] / 2 for s in h["rugs"]):
            why["seats"] = why.get("seats", 0) + 1
            continue
        if any(math.dist(p, d) < 1.7 for i in (-1, 0, 1) for j in (-1, 0, 1) for d in near.get((int(p[0] // 4) + i, int(p[1] // 4) + j), [])):
            why["door"] = why.get("door", 0) + 1
            continue
        what = ("home_chest", "home_shelf_0", "home_shelf_1", "home_table")[(used.get(id(h), 0) + r.randrange(4)) % 4]
        used[id(h)] = used.get(id(h), 0) + 1
        put(what, p[0] - m[0] * 0.1, h["y"] + TOP, p[1] - m[1] * 0.1, math.degrees(math.atan2(m[0], m[1])))
    count = 0
    for n, places in sorted(things.items()):
        mesh = unreal.EditorAssetLibrary.load_asset("%s/%s" % (MESHES, n))
        if not mesh:
            unreal.log_error("[rooms] no shape %s: run import_rooms.py kit" % n)
            continue
        LIB.place(mesh, places, [], {}, "Rooms", FOLDER, 60.0 if n.startswith(("home_coffee", "home_table")) else 90.0, False, not n.startswith(("home_seat", "home_rug", "home_hanging")))
        count += len(places)
    import import_doors
    import_doors.light(level.split("/")[-1])
    levels.save_current_level()
    say("%s: %d houses (%d things in none), %d blocks gone, %d things put in, %d in corners (%s), %d timbered; saved" % (name, len(homes), lost, gone, count, sum(used.values()), why, sum(timbered(name, h) for h in homes)))


def ground_area(poly):
    return sum(a[0] * b[1] - b[0] * a[1] for a, b in zip(poly, poly[1:] + poly[:1])) / 2


if __name__ == "__main__":
    if unreal is None:
        import home
        from kit import write
        os.makedirs(FROM, exist_ok=True)
        every = home.make()
        write(every, os.path.join(FROM, "rooms"))
        print("%d shapes, %d triangles" % (len(every), sum(len(x.i) // 3 for s in every for x in s.sections.values())))
    elif "kit" in sys.argv[1:]:
        kit()
    else:
        for district in sys.argv[1:]:
            main(district)
