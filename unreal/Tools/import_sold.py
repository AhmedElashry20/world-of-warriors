"""Puts what the shops sell before their doors as things of their own (Tools/streets/sold.py), each where the first version's
flat one stood, and takes those out of the blocks' meshes. Run in the editor, after import_streets.py kit sold has made the
things and Tools/make_sold_places.py has read the places:

    import_sold.py beirut [algiers ...]        safe to run again: nothing old is left to take, and the new is set out anew"""

import json
import math
import os
import random
import sys
import zlib

import unreal

HERE = os.path.dirname(os.path.abspath(__file__))
REPO = os.path.dirname(os.path.dirname(HERE))
for p in (HERE, os.path.join(HERE, "streets")):
    if p not in sys.path:
        sys.path.insert(0, p)

import relief  # noqa: E402

EAL = unreal.EditorAssetLibrary
LIB = unreal.WowStreetLibrary
MESHES = "/Game/Streets/Meshes"
FOLDER = "Sold"
# How far each kind is drawn (metres).
SEEN = (("sold_robe", 140), ("sold_rail", 90), ("sold_bracket", 60), ("sold_rod", 90), ("sold_pot", 90), ("sold_bread", 80), ("", 120))
LONG, SHORT = (0, 1, 2, 3, 4, 5, 6, 7, 8, 9), (10, 11, 12, 13)


def say(text):
    unreal.log_warning("[streets] sold: " + text)


def spot(x, y, z):
    """The rules' metres to Unreal's centimetres (Core/WowConvert.h)."""
    return unreal.Vector(-z * 100.0, x * 100.0, y * 100.0)


def way(v):
    return unreal.Vector(-v[2], v[0], v[1])


def set_down(foot, right, front, size=(1.0, 1.0, 1.0)):
    """A thing of the kit with its own +x along `right` and its +z along `front` (the rules' ways)."""
    # (A shape's own +z looks along Unreal's -x, its x is Unreal's y.)
    turn = unreal.MathLibrary.make_rot_from_xy(way([-v for v in front]), way(right))
    return unreal.Transform(spot(*foot), turn, unreal.Vector(size[2], size[0], size[1]))


def dice(foot, what=""):
    return random.Random(zlib.crc32(("%.1f %.1f %s" % (foot[0], foot[2], what)).encode()))


class Street:
    """What is to stand in one district."""

    def __init__(self, rows):
        self.rows, self.out = rows, {}

    def grounded(self, hills):
        """Down to the paving as it lies there, or up to it; what would hang in the air, or be buried, is left out. What lies
        on another goes with that one."""
        robes = [r for r in self.rows if r["kind"].startswith("robe")]
        rest = [r for r in self.rows if not r["kind"].startswith("robe")]
        low, high = [r for r in rest if r["flat"] < 0.12], [r for r in rest if r["flat"] >= 0.12]
        under = floors([(r["at"][0], r["at"][1] - r["flat"], r["at"][2]) for r in robes])
        kept = [r for r, y in zip(robes, under) if -0.9 < y - (r["at"][1] - r["flat"]) < 0.5]
        was = [tuple(r["at"]) for r in low]
        stood = [True] * len(low)
        for again in range(3 if hills else 1):
            # The floor under the middle, and round about it as far as the thing reaches.
            round_ = [(0.0, 0.0)] + ([(0.24 * math.cos(k * math.pi / 4), 0.24 * math.sin(k * math.pi / 4)) for k in range(8)] if hills else [])
            n = len(round_)
            under = floors([(r["at"][0] + x, r["at"][1] - r["flat"], r["at"][2] + z) for r in low for x, z in round_])
            for i, r in enumerate(low):
                ys = under[i * n:i * n + n]
                deep = min(ys)
                edge = ys[0] - deep > 0.1
                if edge and again < 2:
                    # Half over the edge of a doorstep: out from it, to the lower side.
                    x, z = (sum(q[k] for q, y in zip(round_, ys) if ys[0] - y > 0.1) for k in (0, 1))
                    far = math.hypot(x, z) or 1.0
                    r["at"] = [r["at"][0] + 0.2 * x / far, r["at"][1], r["at"][2] + 0.2 * z / far]
                    continue
                by = (ys[0] if edge else deep) - (r["at"][1] - r["flat"])
                stood[i] = -0.45 < by < 0.5 and not edge
                r["at"] = [r["at"][0], r["at"][1] + by, r["at"][2]]
        for r in high:
            x, y, z = r["at"]
            under = [(math.hypot(q[0] - x, q[2] - z), i) for i, q in enumerate(was) if stood[i] and low[i]["kind"].startswith(("crate", "cartons")) and abs(q[0] - x) < 0.4 and abs(q[2] - z) < 0.4 and q[1] < y - 0.1]
            if under:
                i = min(under)[1]
                r["at"] = [v + low[i]["at"][k] - was[i][k] for k, v in enumerate((x, y, z))]
                # (Each was lifted by itself: as high over it as on flat ground.)
                r["at"][1] = low[i]["at"][1] + r["flat"] - low[i]["flat"]
                kept.append(r)
        kept += [r for r, ok in zip(low, stood) if ok]
        order = {id(r): i for i, r in enumerate(self.rows)}
        self.rows = sorted(kept, key=lambda r: order[id(r)])

    def cleared(self, hills):
        """Not where the streets' own things have been stood since: a barrel, a chest or a stall there keeps its place."""
        a, b = [], []
        for r in self.rows:
            hangs = r["kind"].startswith("robe")
            x, y, z = r["at"]
            a.append((x, y + (-0.15 if hangs else 1.15), z))
            b.append((x, y + (-1.0 if hangs else 0.25), z))
        free = [not t for t in taken(a, b, hills)]
        left = len(free) - sum(free)
        self.rows = [r for r, ok in zip(self.rows, free) if ok]
        # (A tray wants the boxes it lies on, a crate that leans the one it leans on.)
        under = [r["at"] for r in self.rows if r["flat"] < 0.12 and r["kind"].startswith(("crate", "cartons"))]
        stands = lambda p: any(abs(q[0] - p[0]) < 0.4 and abs(q[2] - p[2]) < 0.4 and q[1] < p[1] - 0.1 for q in under)  # noqa: E731
        self.rows = [r for r in self.rows if r["flat"] < 0.12 or r["kind"].startswith("robe") or stands(r["at"])]
        return left

    def put(self, name, foot, right, front, size=(1.0, 1.0, 1.0)):
        self.out.setdefault(name, []).append(set_down(foot, right, front, size))

    def facing(self, row, towards):
        """A thing's own ways, turned about so that its front is on the side `towards` tells."""
        right, _, front = row["axes"]
        return (right, front) if towards > 0 else ([-v for v in right], [-v for v in front])

    def things(self):
        fronts = wall_sides([r for r in self.rows if r["kind"].startswith("sack")])
        for row in self.rows:
            kind, foot, by = row["kind"], row["at"], row["size"]
            r = dice(foot, kind)
            what, _, of = kind.partition("_")
            if what == "crate":
                lean = row["axes"][1][0] * row["axes"][2][0] + row["axes"][1][2] * row["axes"][2][2]
                # (The low side of one that leans is the buyer's; of a level one, the pieces' own street side, -z.)
                right, front = self.facing(row, 1 if lean > 0.05 else -1)
                leans = abs(lean) > 0.05
                k = 1 if r.random() < (0.6 if leans else 0.25) else 0
                self.put("sold_crate_%s_%d" % (of, k), [foot[0], foot[1] + (0.045 if leans else 0.0), foot[2]], right, front)
            elif what == "sack":
                f = fronts.get(id(row))
                if f is None:
                    a = r.uniform(0, 6.28)
                    f = (math.cos(a), math.sin(a))
                a = math.atan2(f[1], f[0]) + r.uniform(-0.25, 0.25)
                f = (math.cos(a), 0.0, math.sin(a))
                self.put("sold_sack_%s" % of, foot, (f[2], 0.0, -f[0]), f, (by * r.uniform(0.97, 1.05), by * r.uniform(0.94, 1.08), by * r.uniform(0.97, 1.05)))
            elif what == "pot":
                a, by = r.uniform(0, 6.28), by * r.uniform(0.9, 1.05)
                self.put("sold_pot_%s_%d" % (of, r.randrange(3)), foot, (math.cos(a), 0.0, math.sin(a)), (-math.sin(a), 0.0, math.cos(a)), (by, by, by))
            elif what == "basins":
                a = r.uniform(0, 6.28)
                self.put("sold_basins_%s_%d" % (of, r.random() < 0.4), foot, (math.cos(a), 0.0, math.sin(a)), (-math.sin(a), 0.0, math.cos(a)))
            elif what in ("cloth", "bolts", "bread", "cartons"):
                right, front = self.facing(row, -1)
                k = r.randrange({"cloth": 3, "bolts": 3, "bread": 2, "cartons": 4}[what])
                self.put("sold_%s_%d" % (what, k), foot, right, front)

    def robes(self):
        """The rows of robes: each on a pipe of its own, held out from the wall or hung from what is over it; some rows
        look at the street, in others they hang close, one behind another."""
        rows, last = [], None
        for row in self.rows:
            if not row["kind"].startswith("robe"):
                last = None
                continue
            p = row["at"]
            if last and math.hypot(p[0] - last[0], p[2] - last[2]) < 0.62 and abs(p[1] - last[1]) < 0.05:
                rows[-1].append(row)
            else:
                rows.append([row])
            last = p
        count = 0
        for line in rows:
            a, b = line[0]["at"], line[-1]["at"]
            f = [-sum(r["axes"][2][k] for r in line) for k in (0, 2)]           # (the pieces' street side is -z)
            far = math.hypot(b[0] - a[0], b[2] - a[2])
            if far < 0.3:
                n = math.hypot(*f)
                along = (-f[1] / n, f[0] / n)
            else:
                along = ((b[0] - a[0]) / far, (b[2] - a[2]) / far)
            f = [f[0] - (f[0] * along[0] + f[1] * along[1]) * along[0], f[1] - (f[0] * along[0] + f[1] * along[1]) * along[1]]
            n = math.hypot(*f) or 1.0
            f = (f[0] / n, f[1] / n)
            mid = [sum(r["at"][k] for r in line) / len(line) for k in range(3)]
            long_, y = far + 0.5, mid[1]
            r = dice(mid, "rail")
            # How far behind it the shop's front is, and how near over it something to hang it from.
            back, over = clear_ways([(mid[0], y - 0.05, mid[2]), (mid[0], y + 0.03, mid[2])], [(mid[0] - f[0] * 1.2, y - 0.05, mid[2] - f[1] * 1.2), (mid[0], y + 1.6, mid[2])])
            wall = 1.2 * back if back < 0.98 else None
            out = max(0.0, 0.34 - wall) if wall is not None else 0.0
            if wall is not None and wall > 0.34:
                out = -min(0.12, wall - 0.34)
            mid = [mid[0] + f[0] * out, y, mid[2] + f[1] * out]
            right = (f[1], 0.0, -f[0])                 # (the kit's x when its z looks along `f`)
            front = (f[0], 0.0, f[1])
            self.put("sold_rail", mid, right, front, (long_, 1.0, 1.0))
            ends = [s * (long_ / 2 - 0.12) for s in (-1, 1)] + ([0.0] if long_ > 3.2 else [])
            at = lambda s: [mid[0] + right[0] * s, mid[1], mid[2] + right[2] * s]  # noqa: E731,B023
            if wall is not None and wall < 0.62:
                for s in ends:
                    self.put("sold_bracket", at(s), right, front)
            elif over < 0.98:
                for s in ends:
                    self.put("sold_rod", at(s), right, front, (1.0, 1.6 * over + 0.05, 1.0))
            close = r.random() < 0.5
            step, turn = (0.25, r.choice((-1, 1)) * 58.0) if close else (0.76, 0.0)
            some, s = r.sample(LONG, 4) if close else list(LONG), -long_ / 2 + 0.3
            while s < long_ / 2 - 0.25:
                kind = r.choice(SHORT) if r.random() < 0.22 else r.choice(some)
                g = math.radians(turn + r.gauss(0, 7 if close else 9))
                c, q = math.cos(g), math.sin(g)
                self.put("sold_robe_%d" % kind, at(s), [right[k] * c - front[k] * q for k in range(3)], [front[k] * c + right[k] * q for k in range(3)])
                count += 1
                s += step * r.uniform(0.85, 1.2) if r.random() > 0.1 else step * 2
        return len(rows), count


def clear_ways(starts, ends):
    """How much of each way is clear, 0 to 1."""
    return list(LIB.ways_clear([spot(*p) for p in starts], [spot(*p) for p in ends]))


def floors(feet):
    """The height (metres) of what is under each foot, of several floors one over another the one nearest to it: the first
    version's bodies that stop a soldier are not all drawn, and some lie over the paving."""
    best = [-1.0e9] * len(feet)
    down = [p[1] + 0.6 for p in feet]
    for _ in range(3):
        ys = [y / 100.0 for y in LIB.floors_at([spot(p[0], y, p[2]) for p, y in zip(feet, down)], 0.0, 460.0)]
        best = [y if abs(y - p[1]) < abs(b - p[1]) else b for p, y, b in zip(feet, ys, best)]
        down = [y - 0.02 if y > -1.0e6 else d for y, d in zip(ys, down)]
    return best


def taken(starts, ends, hills):
    """Whether something stands in each way down (not on the hills: there the first version's unseen bodies lie over the
    paving, and only what is drawn counts)."""
    world = unreal.get_editor_subsystem(unreal.UnrealEditorSubsystem).get_editor_world()
    unseen = [a for a in unreal.get_editor_subsystem(unreal.EditorActorSubsystem).get_all_level_actors() if hills and a.get_actor_label().startswith("CitySolid")]
    look = lambda a, b: unreal.SystemLibrary.line_trace_single(world, spot(*a), spot(*b), unreal.TraceTypeQuery.TRACE_TYPE_QUERY1, False, unseen, unreal.DrawDebugTrace.NONE, True)  # noqa: E731
    # (Its middle, and a hand's breadth inside its edge: a barrel beside the middle is in the way too.)
    round_ = [(0.0, 0.0)] + ([] if hills else [(0.2, 0.0), (-0.2, 0.0), (0.0, 0.2), (0.0, -0.2)])
    return [any(look((a[0] + x, a[1], a[2] + z), (b[0] + x, b[1], b[2] + z)) is not None for x, z in round_) for a, b in zip(starts, ends)]


def wall_sides(sacks):
    """Which way each sack's front looks: away from the shop they stand along. {id: (x, z)}."""
    ways = [(math.cos(k * math.pi / 8), math.sin(k * math.pi / 8)) for k in range(16)]
    a = [(s["at"][0], s["at"][1] + 0.9, s["at"][2]) for s in sacks for _ in ways]
    b = [(s["at"][0] + w[0] * 1.3, s["at"][1] + 0.9, s["at"][2] + w[1] * 1.3) for s in sacks for w in ways]
    clear, out = clear_ways(a, b) if a else [], {}
    for k, s in enumerate(sacks):
        mine = clear[k * 16:k * 16 + 16]
        x, z = (sum((c - 1.0) * -w[i] for c, w in zip(mine, ways)) for i in (0, 1))
        n = math.hypot(x, z)
        if n > 0.15:
            out[id(s)] = (-x / n, -z / n)
    return out


def lift(name, rows, looks):
    """On hills each piece was lifted with the shop it stands before. How far, is read off the meshes themselves the first
    time, while they still have the old ones, and kept beside the places for the times after."""
    kept = os.path.join(REPO, "unreal", "Import", "Cities", name, "sold_lifts.json")
    if os.path.exists(kept):
        with open(kept, encoding="utf-8") as f:
            up = json.load(f)
    else:
        up = [1.0e9] * len(rows)
        for look in looks:
            up = [min(a, b) for a, b in zip(up, unreal.WowCityLibrary.lifts_of(look, [spot(*r["low"]) for r in rows]))]
        with open(kept, "w", encoding="utf-8") as f:
            json.dump([round(v, 2) for v in up], f)
    for r, v in zip(rows, up):
        for k in ("at", "mid"):
            r[k][1] += v / 100.0
    here = [r for r, v in zip(rows, up) if v < 1.0e8]
    say("%s: %d of %d old pieces found on the hills, lifted %.1f to %.1f m" % (name, len(here), len(rows), min(v for v in up) / 100.0, max(v for v in up if v < 1.0e8) / 100.0))
    rows[:] = here


def main(name):
    import import_city as ic
    level = ic.level_of(name)
    levels = unreal.get_editor_subsystem(unreal.LevelEditorSubsystem)
    places = os.path.join(REPO, "unreal", "Import", "Cities", name, "sold.json")
    if not EAL.does_asset_exist(level) or not os.path.exists(places):
        return unreal.log_error("[streets] sold: no level or no places for %s" % name)
    levels.load_level(level)
    LIB.make_ready()          # (else nothing that is probed for is there yet)
    with open(places, encoding="utf-8") as f:
        rows = json.load(f)
    with open(os.path.join(REPO, "unreal", "Import", "Cities", name, "city.json"), encoding="utf-8") as f:
        kinds = [m["kind"] for m in json.load(f)["materials"]]
    for r in rows:
        r["flat"] = max(0.0, r["at"][1])          # (how high over the paving of a flat district)
    looks = [EAL.load_asset("/Game/Cities/%s/Materials/MI_%02d_own_wares" % (name, i)) for i, k in enumerate(kinds) if k == "own_wares"]
    if name in relief.table():
        lift(name, rows, looks)
    # The old ones go: whatever of the wares' picture lies wholly in the space one filled.
    gone, boxes = 0, []
    hills = name in relief.table()
    for r in rows:
        right, up, front = r["axes"]
        w, h, d = r["wide"]
        if hills:
            # (The parts of one piece were lifted each by itself: whatever stands over or under its place, from side to side.)
            tip = math.hypot(front[0], front[2])
            d, h = d * tip + h * abs(front[1]), h + 2.4
            up, front = (0.0, 1.0, 0.0), (front[0] / tip, 0.0, front[2] / tip)
        turn = unreal.MathLibrary.make_rot_from_xz(way([-v for v in front]), way(up))
        boxes.append(unreal.Transform(spot(*r["mid"]), turn, unreal.Vector(d * 100 + 0.6, w * 100 + 0.6, h * 100 + 0.6)))
    for look in looks:
        gone += unreal.WowCityLibrary.take_pieces(look, boxes)
    actors = unreal.get_editor_subsystem(unreal.EditorActorSubsystem)
    actors.destroy_actors([a for a in actors.get_all_level_actors() if str(a.get_folder_path()).split("/")[0] == FOLDER])
    LIB.make_ready()
    street = Street(rows)
    street.grounded(hills)
    left = street.cleared(hills)
    street.things()
    lines, robes = street.robes()
    count = 0
    for n, at in sorted(street.out.items()):
        mesh = EAL.load_asset("%s/%s" % (MESHES, n))
        if not mesh:
            unreal.log_error("[streets] sold: no shape %s: run import_streets.py kit sold" % n)
            continue
        LIB.place(mesh, at, [], {}, "Sold", FOLDER, float(next(d for k, d in SEEN if n.startswith(k))), False, True)
        count += len(at)
    levels.save_current_level()
    say("%s: %d old triangles taken out, %d things of %d shapes set out, %d robes on %d rails; %d old places taken by something else" % (name, gone, count, len(street.out), robes, lines, left))


if __name__ == "__main__":
    for district in sys.argv[1:]:
        main(district)
