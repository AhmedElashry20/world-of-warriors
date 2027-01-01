"""The map a district was built from. Godot grew nine of them past their first edges: data/maps_grow/<city>.json
holds only what was added (the streets and houses round the district and between its own), and its game joined
the two as it loaded them (scenes/maps/styles/gulf.gd, cairene.gd, riyadh_city.gd: grow()). The same join is
made here and left beside the export (Import/Cities/<city>/map.json); whoever sets things out by the map, the
editor's code too (WowCityLibrary.cpp), reads that one. The houses Godot made up as it built a district (three
in four of Al-Balad's) are in no file: their outlines are read off the feet of their walls."""

import json
import math
import os


def joined(repo, name):
    """The district's map with what was added to it, or None: no map."""
    def read(*path):
        path = os.path.join(repo, *path)
        if not os.path.exists(path):
            return None
        with open(path, encoding="utf-8") as f:
            return json.load(f)
    own, more, city = read("data", "maps", name + ".json"), read("data", "maps_grow", name + ".json"), read("unreal", "Import", "Cities", name, "city.json")
    if not own or not more or not city or more["size"] != city["size"]:
        return own
    for k, pts in more.get("street_corners", {}).items():
        if 0 <= int(k) < len(own["streets"]):
            own["streets"][int(k)]["pts"] = pts
    own["streets"] += more["streets"]
    own["buildings"] += more["buildings"]
    own["water"] = more["water"] if more.get("water") else own.get("water", [])
    own["size"], own["focus"] = more["size"], more["focus"]
    return own


def _inside(x, z, poly):
    odd = False
    for (ax, az), (bx, bz) in zip(poly, poly[1:] + poly[:1]):
        if (az > z) != (bz > z) and x < ax + (z - az) / (bz - az) * (bx - ax):
            odd = not odd
    return odd


def _area(poly):
    return sum(a[0] * b[1] - b[0] * a[1] for a, b in zip(poly, poly[1:] + poly[:1])) / 2


def standing(folder):
    """Each house of the export as its walls stand on the ground: (outline, height). The walls' lowest edges run
    round their house in one direction; they are walked from corner to corner until they close."""
    import dry_land
    with open(os.path.join(folder, "city.json"), encoding="utf-8") as f:
        city = json.load(f)
    after, count = {}, 0
    with open(os.path.join(folder, "city.bin"), "rb") as f:
        for mesh, s, at in dry_land._sections(city, lambda kind: kind == "building"):
            v, i = dry_land._read(f, s["at"], "f", s["vertices"] * 3), dry_land._read(f, at, "i", s["indices"])
            ox, oy, oz = mesh["origin"]
            for k in range(0, len(i), 3):
                p = [(round(v[3 * a] + ox, 2), v[3 * a + 1] + oy, round(v[3 * a + 2] + oz, 2)) for a in i[k:k + 3]]
                low, high = min(q[1] for q in p), max(q[1] for q in p)
                feet = [m for m in range(3) if p[m][1] < low + 0.02]
                if low > 0.6 or high - low < 0.3 or len(feet) != 2:
                    continue
                top = 3 - sum(feet)
                a, b = p[(top + 1) % 3], p[(top + 2) % 3]
                count += 1
                if (a[0], a[2]) != (b[0], b[2]):
                    after.setdefault((a[0], a[2]), []).append(((b[0], b[2]), high, count))
    # (Where a door breaks the wall's foot: on along it to where it goes on.)
    starts = {}
    for q in after:
        starts.setdefault((int(q[0] // 4), int(q[1] // 4)), []).append(q)

    def over(a, b):
        run = math.hypot(b[0] - a[0], b[1] - a[1])
        ux, uz, best = (b[0] - a[0]) / run, (b[1] - a[1]) / run, None
        for i in range(int(b[0] // 4) - 1, int(b[0] // 4) + 2):
            for j in range(int(b[1] // 4) - 1, int(b[1] // 4) + 2):
                for q in starts.get((i, j), ()):
                    dx, dz = q[0] - b[0], q[1] - b[1]
                    on = dx * ux + dz * uz
                    if 0.05 < on < 3.6 and abs(dx * uz - dz * ux) < 0.06 and after.get(q) and (best is None or on < best[0]) \
                            and any((e[0][0] - q[0]) * ux + (e[0][1] - q[1]) * uz > -0.05 for e in after[q]):
                        best = (on, q)
        return best and best[1]

    found = []
    for first in list(after):
        while after.get(first):
            path, walls, at = [first], [], first
            while len(path) < 400:
                nexts = after.get(at, [])
                if walls:
                    # (Never back along the wall's own inner face; and houses that touch share corners: the wall of
                    # the same height, made next.)
                    last = path[-2] if len(path) > 1 else None
                    good = [e for e in nexts if e[0] != last]
                    if not good:
                        on = over(last, at) if last else None
                        if on is None or on in path[1:]:
                            break
                        walls.append((on, walls[-1][1], walls[-1][2]))
                        if on == first:
                            if len(path) > 2 and abs(_area(path)) > 8.0:
                                found.append((path, max(w[1] for w in walls)))
                            break
                        path.append(on)
                        at = on
                        continue
                    wall = min(good, key=lambda e: (abs(e[1] - walls[-1][1]) > 0.05, abs(e[2] - walls[-1][2])))
                    nexts.remove(wall)
                elif nexts:
                    wall = nexts.pop()
                else:
                    break
                walls.append(wall)
                at = wall[0]
                if at not in path:
                    path.append(at)
                    continue
                k = path.index(at)
                ring = path[k:]
                if len(ring) > 2 and abs(_area(ring)) > 8.0:
                    found.append((ring, max(w[1] for w in walls[k:])))
                path, walls = path[:k + 1], walls[:k]
                if k == 0:
                    break
    return found


def _straight(ring):
    """Without the points that lie on a straight run."""
    out = []
    for a, b, c in zip(ring[-1:] + ring[:-1], ring, ring[1:] + ring[:1]):
        run = math.hypot(c[0] - a[0], c[1] - a[1])
        if run < 0.01 or abs((b[0] - a[0]) * (c[1] - a[1]) - (b[1] - a[1]) * (c[0] - a[0])) / run > 0.03:
            out.append(b)
    return out


def _add_standing(own, folder):
    """The houses of the export that the map does not know."""
    known, added = {}, 0
    for b in own["buildings"]:
        xs, zs = [p[0] for p in b["poly"]], [p[1] for p in b["poly"]]
        for i in range(int(min(xs) // 32), int(max(xs) // 32) + 1):
            for j in range(int(min(zs) // 32), int(max(zs) // 32) + 1):
                known.setdefault((i, j), []).append(b["poly"])
    for ring, high in standing(folder):
        ring = _straight(ring)
        if len(ring) < 3 or _area(ring) < 12.0 or high < 2.4:       # (the other way round: a parapet's inner face)
            continue
        # (Known, when most of its walls stand in a house of the map: looked at a little way in from each.)
        n = hit = 0
        for a, b in zip(ring, ring[1:] + ring[:1]):
            run = math.hypot(b[0] - a[0], b[1] - a[1])
            if run > 0.5:
                x, z = (a[0] + b[0]) / 2 - (b[1] - a[1]) / run * 0.5, (a[1] + b[1]) / 2 + (b[0] - a[0]) / run * 0.5
                n += 1
                hit += any(_inside(x, z, p) for p in known.get((int(x // 32), int(z // 32)), []))
        if hit * 2 >= n:
            continue
        # (A small ring of many sides is a minaret or a tower: nothing is hung on it.)
        round_ = len(ring) >= 12 and _area(ring) < 120.0
        own["buildings"].append({"poly": [list(p) for p in ring], "levels": max(1, int(round((high - 1.0) / 3.4))), "height": round(high, 1), "kind": "worship" if round_ else "house", "src": "walls"})
        added += 1
    return added


def path_of(repo, name):
    """The joined map's file, written when it is not there yet or older than what it is made of."""
    first = os.path.join(repo, "data", "maps", name + ".json")
    folder = os.path.join(repo, "unreal", "Import", "Cities", name)
    if not os.path.exists(first) or not os.path.isdir(folder):
        # (A modern district's plan is written whole by its own builder: Tools/modern/build.py.)
        made = os.path.join(folder, "map.json")
        return made if os.path.exists(made) else first
    path = os.path.join(folder, "map.json")
    sources = [first, os.path.join(repo, "data", "maps_grow", name + ".json"), os.path.join(folder, "city.json"), os.path.abspath(__file__)]
    if not os.path.exists(path) or os.path.getmtime(path) < max(os.path.getmtime(p) for p in sources if os.path.exists(p)):
        plan = joined(repo, name)
        _add_standing(plan, folder)
        with open(path, "w", encoding="utf-8") as f:
            json.dump(plan, f, ensure_ascii=False)
    return path
