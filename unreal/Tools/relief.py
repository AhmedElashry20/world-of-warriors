"""The lie of the land under a district. The Godot builder laid every district flat, and every other step reads
it flat; this one works out, from the real heights (Tools/data/heights), the ground's height everywhere, each
house's floor, how far each shop and door stands under it to meet the pavement, and what the slope needs built:
steps, retaining walls, the ruins of a citadel. Source/WorldOfWarriorsEditor/WowRelief.cpp lifts the district by
it while it is brought in (import_city.py calls prepare() just before); the exported files stay as they are.

  python3 Tools/relief.py <city> [...]        (safe to run again; only the cities of Tools/data/relief.json)

What another step may ask, in the map's metres (x east, z south; the flat district's ground is 0):
  height_at(city, x, z)      the ground there (0 where the district lies flat)
  floor_at(city, x, z)       the floor of the house there, or the ground
  on_ground(city, points)    [(x, y, z)] with y up by the ground
In the editor, unreal.WowReliefLibrary.raise_level(folder, ["Streets"]) lifts all that a step set down on the
flat district, by the same rules as the district's own props (raise_level() here)."""

import array
import json
import math
import os
import sys

HERE = os.path.dirname(os.path.abspath(__file__))
REPO = os.path.dirname(os.path.dirname(HERE))
if HERE not in sys.path:
    sys.path.insert(0, HERE)
from hills import build, plan as plans, surface as surfaces     # noqa: E402

HOUSE, EDGE = 8, 13          # numbers a house, a wall (WowRelief.cpp Load)
ROUND = 60.0                 # houses are known one by one this far past the playable square (metres)


def table():
    with open(os.path.join(HERE, "data", "relief.json"), encoding="utf-8") as f:
        return json.load(f)["cities"]


def folder(city):
    return os.path.join(REPO, "unreal", "Import", "Cities", city)


class Land:
    """A district's ground and houses, worked out."""

    def __init__(self, name, city=None):
        self.name, self.spec = name, table()[name]
        with open(os.path.join(REPO, "data", "maps", name + ".json"), encoding="utf-8") as f:
            self.map = json.load(f)
        if city is None:
            with open(os.path.join(folder(name), "city.json"), encoding="utf-8") as f:
                city = json.load(f)
        self.city = city
        (cx, cz), (hx, hz) = city["play"]["centre"], city["play"]["half"]
        self.middle, self.half = (cx, cz), max(hx, hz)
        r = self.half + 330.0
        self.houses = plans.Plan(self.map, (cx - r, cz - r, cx + r, cz + r))
        self.gone = {h.number for h in self.houses.houses if h.name in self.spec.get("gone", ())}
        self.surface = surfaces.Surface(name, self.map, (cx, cz), self.half, self.spec, lambda x, z: self.houses.at(x, z) == plans.NOBODY)
        self._doors()
        self.houses.stand(self.surface)
        self.surface.terraces([h for h in self.houses.here if h.number not in self.gone])
        self.surface.bowls()
        self.surface.shore()
        self.houses.stand(self.surface)

    def _doors(self):
        c = self.city["colliders"]
        a = array.array("f")
        with open(os.path.join(folder(self.name), "city.bin"), "rb") as f:
            f.seek(c["tris_at"])
            a.fromfile(f, c["tris"] * 9)
        plans.doors(self.houses, a)

    def height(self, x, z):
        return self.surface.height(x, z)

    def floor(self, x, z):
        n = self.houses.within(x, z)
        return self.height(x, z) if n == plans.NOBODY else self.houses.houses[n].floor


_known = {}


def land(name):
    """The district's (None: it lies flat), worked out once a run."""
    if name not in _known:
        _known[name] = Land(name) if name in table() and os.path.exists(os.path.join(HERE, "data", "heights", name + ".gz")) else None
    return _known[name]


def height_at(name, x, z):
    it = land(name)
    return it.height(x, z) if it else 0.0


def floor_at(name, x, z):
    it = land(name)
    return it.floor(x, z) if it else 0.0


def on_ground(name, points):
    return [(p[0], p[1] + height_at(name, p[0], p[2]), p[2]) for p in points]


def span(name):
    """The ground's lowest and highest in the playable part, and its lowest anywhere."""
    it = land(name)
    if not it:
        return 0.0, 0.0, 0.0
    h = it.surface.grids[0].h
    return min(h), max(h), min(min(g.h) for g in it.surface.grids) - 1.0


def raise_level(name, folders):
    """In the editor: lifts what stands flat in the open level's outliner folders."""
    import unreal
    return unreal.WowReliefLibrary.raise_level(folder(name), list(folders)) if name in table() else 0


def lies(it):
    """How each of the district's materials lies, by its kind and how high its surfaces reach."""
    top = {}
    with open(os.path.join(folder(it.name), "city.bin"), "rb") as f:
        for m in it.city["meshes"]:
            if "origin" not in m:
                continue
            for s in m["sections"]:
                a = array.array("f")
                f.seek(s["at"])
                a.fromfile(f, min(s["vertices"], 4000) * 3)
                top[s["material"]] = max(top.get(s["material"], -9.0), max(a[1::3]))
    out = []
    for i, m in enumerate(it.city["materials"]):
        k = m["kind"]
        out.append("water" if k == "city_water" else "far" if k.startswith("skyline") else "walls" if k == "building"
                   else "ground" if k == "ground" or top.get(i, 9.0) < 0.5 else "fronts")
    return out


def write(it):
    """relief.json and relief.bin beside the district's own files."""
    s = it.surface
    out = open(os.path.join(folder(it.name), "relief.bin"), "wb")

    def put(kind, values):
        at = out.tell()
        (values if isinstance(values, array.array) and values.typecode == kind else array.array(kind, values)).tofile(out)
        return at

    wild = build.wild(it)
    grids = [{"x0": g.x0, "z0": g.z0, "nx": g.nx, "nz": g.nz, "cell": g.cell, "at": put("f", g.h), "wild": put("f", w)} for g, w in zip(s.grids, wild)]
    houses, edges, moves = [], [], []
    style = it.map.get("style", "")
    for h in it.houses.houses:
        walls = plans.shifts(h, style, s)
        shops = plans.has_shops(it.map, h)
        for a, b, long, d, o, bays, wins, door in walls:
            edges += [a[0], a[1], d[0], d[1], o[0], o[1], long, h.number, len(bays), len(moves), len(wins), door, 1.0 if shops else 0.0]
            moves += bays + wins
        houses += [h.floor, h.low, h.height / max(h.storeys, 1) if h.kind != "mosque" else h.height, h.height, 1.0 if h.door else 0.0, 1.0 if h.number in it.gone else 0.0, 1.0 if h.kind == "roof" else 0.0, len(walls)]
    built, solid = build.everything(it)
    told = {"city": it.name, "lies": lies(it), "grids": grids, "houses": {"at": put("f", houses), "count": len(houses) // HOUSE}, "edges": {"at": put("f", edges), "count": len(edges) // EDGE},
            "shifts": {"at": put("f", moves), "count": len(moves)}, "built": [], "solid": {"at": put("f", solid), "tris": len(solid) // 9}}
    for name, m in built.items():
        if m.i:
            told["built"].append({"material": name, "vertices": len(m.v) // 3, "indices": len(m.i), "v": put("f", m.v), "n": put("f", m.n), "uv": put("f", m.uv), "c": put("B", m.c), "i": put("i", m.i)})
    told["scatter"] = it.told.get("scatter", {})
    out.close()
    with open(os.path.join(folder(it.name), "relief.json"), "w") as f:
        json.dump(told, f)
    return told


def prepare(name):
    """Before the district is brought in: its relief beside its files. A line saying what it has (None: it lies flat,
    and a relief of an earlier run is taken away)."""
    if name not in table():
        for n in ("relief.json", "relief.bin"):
            if os.path.exists(os.path.join(folder(name), n)):
                os.remove(os.path.join(folder(name), n))
        return None
    it = land(name)
    told = write(it)
    g = it.surface.grids[0]
    return "%s: the ground from %.0f to %.0f m in the playable part, %s built, %d faces to collide with" % (
        name, min(g.h), max(g.h), ", ".join("%s %d" % (b["material"], b["indices"] // 3) for b in told["built"]), told["solid"]["tris"])


if __name__ == "__main__":
    for city_name in sys.argv[1:] or sorted(table()):
        print(prepare(city_name))
