"""Opens the mosques' walls and sets the kit's windows, portals and cresting in and on them (Tools/streets/mosque.py), each
in its town's own manner, where the first version had drawn flat ones; those are taken out of the blocks' meshes. Run in the
editor, after import_streets.py kit mosques has made the things and Tools/make_mosque_places.py has read the places:

    import_mosques.py beirut [algiers ...]        safe to run again: nothing drawn is left to take, no wall to cut, and
                                                  the things are set out anew"""

import json
import os
import sys

import unreal

HERE = os.path.dirname(os.path.abspath(__file__))
REPO = os.path.dirname(os.path.dirname(HERE))
if HERE not in sys.path:
    sys.path.insert(0, HERE)

import relief  # noqa: E402
from import_sold import EAL, LIB, MESHES, set_down, spot, way  # noqa: E402

FOLDER = "Mosques"
MANNER = {"damascene": "damascene", "maghrebi": "maghrebi", "baghdadi": "baghdadi", "gulf": "gulf", "gulf_modern": "modern"}
# How far each is drawn (metres; 0: always, for what closes a hole or stands against the sky), and whether light is thrown back by it.
SEEN = {"win": 0, "high": 0, "gate": 0, "over": 0, "crest": 0, "corner": 0, "band": 170, "foot": 120}
BAND, GATE, GATE_HALF = 5.2, 5.2, 1.57


def say(text):
    unreal.log_warning("[streets] mosques: " + text)


def lift(name, rows, look):
    """On hills: how far each was lifted (metres), read off the drawn ones the first time and kept beside the places."""
    kept = os.path.join(REPO, "unreal", "Import", "Cities", name, "mosque_lifts.json")
    if os.path.exists(kept):
        with open(kept, encoding="utf-8") as f:
            up = json.load(f)
    else:
        up = [round(v, 2) for v in unreal.WowCityLibrary.lifts_of(look, [spot(*r["low"]) for r in rows])]
        with open(kept, "w", encoding="utf-8") as f:
            json.dump(up, f)
    for r, v in zip(rows, up):
        r["up"] = v / 100.0
    lost = sum(1 for v in up if v > 1.0e8)
    say("%s: lifted %.1f to %.1f m, %d of %d not found" % (name, min(up) / 100.0, max(v for v in up if v < 1.0e8) / 100.0, lost, len(up)))


class Mosques:
    def __init__(self, name, hills):
        self.name, self.hills, self.out, self.boxes, self.holes = name, hills, {}, [], []

    def put(self, what, at, out, size=(1.0, 1.0, 1.0)):
        right = (out[1], 0.0, -out[0])
        self.out.setdefault(what, []).append(set_down(at, right, (out[0], 0.0, out[1]), size))

    def turn(self, out):
        return unreal.MathLibrary.make_rot_from_xz(way((-out[0], 0.0, -out[1])), way((0.0, 1.0, 0.0)))

    def take(self, at, out, y0, y1, wide, z0, z1):
        """What was drawn from y0 to y1, z0 to z1 before the wall."""
        z = (z0 + z1) / 2
        mid = spot(at[0] + out[0] * z, (y0 + y1) / 2, at[1] + out[1] * z)
        self.boxes.append(unreal.Transform(mid, self.turn(out), unreal.Vector((z1 - z0) * 100, wide * 100, (y1 - y0) * 100)))

    def cut(self, at, out, y0, y1, wide):
        self.holes.append(unreal.Transform(spot(at[0], y0, at[1]), self.turn(out), unreal.Vector(12.0, wide * 100, (y1 - y0) * 100)))

    def wall_of(self, walls, o):
        """The wall an opening is in, and how far along it."""
        best = None
        for w in walls:
            if o["out"][0] * w["out"][0] + o["out"][1] * w["out"][1] < 0.999:
                continue
            dx, dz = o["at"][0] - w["a"][0], o["at"][1] - w["a"][1]
            off, run = dx * w["out"][0] + dz * w["out"][1], dx * w["along"][0] + dz * w["along"][1]
            if abs(off) < 0.06 and -0.1 < run < w["long"] + 0.1 and (best is None or abs(off) < best[0]):
                best = (abs(off), w, run)
        return best[1:] if best else (None, 0.0)

    def stands(self, w, walls):
        """Whether a wall is there, as the first version drew it: far blocks have none, and those the kit has built anew
        (Tools/kit) have their own windows."""
        world, unseen = unreal.get_editor_subsystem(unreal.UnrealEditorSubsystem).get_editor_world(), self.unseen
        y = w["up"] + (5.0 if w["h"] > 5.8 else w["h"] - 0.85)
        for t in (0.23, 0.5, 0.77, 0.1, 0.9):
            x, z = (w["a"][i] + (w["b"][i] - w["a"][i]) * t for i in (0, 1))
            o = w["out"]
            hit = unreal.SystemLibrary.line_trace_single(world, spot(x + o[0] * 0.5, y, z + o[1] * 0.5), spot(x - o[0] * 0.3, y, z - o[1] * 0.3), unreal.TraceTypeQuery.TRACE_TYPE_QUERY1, True, unseen, unreal.DrawDebugTrace.NONE, True)
            part = hit.to_tuple()[10] if hit else None
            if part and any(m in walls for m in part.get_materials()):
                return True
        return False

    def blocked(self, w, walls):
        """How far along the wall something of the building's own stands out from it (a minaret's foot, a brick pier)."""
        world, out = unreal.get_editor_subsystem(unreal.UnrealEditorSubsystem).get_editor_world(), []
        o, many = w["out"], int(w["long"] / 0.12)
        for k in range(many + 1):
            t = w["long"] * k / max(1, many)
            x, z = w["a"][0] + w["along"][0] * t, w["a"][1] + w["along"][1] * t
            for y in (1.7, 4.0):
                hit = unreal.SystemLibrary.line_trace_single(world, spot(x + o[0] * 1.3, w["up"] + y, z + o[1] * 1.3), spot(x + o[0] * 0.03, w["up"] + y, z + o[1] * 0.03), unreal.TraceTypeQuery.TRACE_TYPE_QUERY1, True, self.unseen, unreal.DrawDebugTrace.NONE, True)
                part = hit.to_tuple()[10] if hit else None
                if part and any(m in walls for m in part.get_materials()):
                    out.append(t)
                    break
        return out

    @staticmethod
    def room_for(w, run, half, far):
        """Where along the wall an opening fits, nearest to `run` and no further off than `far`; None where nowhere."""
        for k in range(int(far / 0.1) + 1):
            for s in ((1, -1) if k else (1,)):
                t = run + s * k * 0.1
                if half + 0.05 < t < w["long"] - half - 0.05 and all(abs(b - t) > half for b in w["blocked"]) and all(abs(b - t) > half + h for b, h in w["taken"]):
                    return t
        return None

    def stand(self, places, of):
        walls = [w for w in places["walls"] if w["up"] < 1.0e6]
        whole = len(walls)
        walls = [w for w in walls if self.stands(w, of)]
        say("%s: %d of %d walls stand as they were drawn" % (self.name, len(walls), whole))
        for w in walls:
            # (Along it as one sees it from outside: from its left end to its right.)
            right = (w["out"][1], -w["out"][0])
            if (w["b"][0] - w["a"][0]) * right[0] + (w["b"][1] - w["a"][1]) * right[1] < 0:
                w["a"], w["b"] = w["b"], w["a"]
            w["long"] = ((w["b"][0] - w["a"][0]) ** 2 + (w["b"][1] - w["a"][1]) ** 2) ** 0.5
            w["along"], w["gates"], w["taken"] = right, [], []
            w["blocked"] = self.blocked(w, of)
        on = lambda w, t: (w["a"][0] + w["along"][0] * t, w["a"][1] + w["along"][1] * t)  # noqa: E731
        alone = left = 0
        for g in places["portals"]:
            if g["up"] > 1.0e6:
                continue
            w, run = self.wall_of(walls, g)
            if not w:
                alone += 1
                continue
            y = g["up"]
            self.take(g["at"], g["out"], y - (3.0 if self.hills else 0.2), y + 5.25, 2.8, 0.02, 0.16)
            run = self.room_for(w, run, GATE_HALF, 3.0)
            if run is None:
                left += 1
                continue
            g["at"] = on(w, run)
            w["taken"].append((run, GATE_HALF))
            self.cut(g["at"], g["out"], y - 0.05, y + 4.74, 2.3)
            self.put("gate", (g["at"][0], y, g["at"][1]), g["out"])
            w["gates"].append(run)
            if w["h"] + w["up"] - y > 8.75:
                self.put("over", (g["at"][0], y + GATE, g["at"][1]), g["out"])
                self.cut(g["at"], g["out"], y + GATE + 0.83, y + GATE + 2.07, 2.88)
        for o in places["windows"]:
            if o["up"] > 1.0e6:
                continue
            w, run = self.wall_of(walls, o)
            if not w:
                alone += 1
                continue
            y, s = o["up"], (o["spring"] - 0.28) / 3.52
            foot = y + 1.24 * (1.0 - s)
            self.take(o["at"], o["out"], y + 0.85, y + o["spring"] + 1.1, 1.7, 0.02, 0.2)
            run = self.room_for(w, run, 0.82, 1.4)
            if run is None:
                left += 1
                continue
            o["at"] = on(w, run)
            w["taken"].append((run, 0.82))
            self.cut(o["at"], o["out"], foot + 1.38 * s, foot + 4.48 * s, 1.13)
            self.put("win", (o["at"][0], foot, o["at"][1]), o["out"], (1.0, s, 1.0))
            if w["h"] < 7.9:
                continue
            # The small ones over it: one between the band and the cornice, more where the wall goes on up.
            room = w["h"] - 0.62 - BAND - 0.15
            rows = max(1, int(room / 3.2))
            for k in range(rows):
                at = BAND + 0.15 + room * (k + 0.5) / rows - 0.75
                self.put("high", (o["at"][0], y + at, o["at"][1]), o["out"])
                round_ = MANNER[self.style] in ("damascene", "baghdadi")
                self.cut(o["at"], o["out"], y + at + (0.27 if round_ else 0.09), y + at + (1.23 if round_ else 1.5), 0.96 if round_ else 0.82)
        for w in walls:
            y, n, long_ = w["up"], max(1, w["teeth"]), w["long"]
            self.take(on(w, long_ / 2), w["out"], y + w["h"] - 0.6, y + w["h"] + 0.75, long_ + 0.1, -0.34, 0.2)
            for k in range(n):
                p = on(w, long_ * (k + 0.5) / n)
                self.put("crest", (p[0], y + w["h"], p[1]), w["out"], (long_ / n, 1.0, 1.0))
            p = on(w, long_)
            self.put("corner", (p[0], y + w["h"], p[1]), w["out"])
            # The band and the foot, either side of the portals.
            for what, at, ok in (("band", BAND, w["h"] > 7.5), ("foot", 0.0, not self.hills)):
                if not ok:
                    continue
                edges = [0.0] + [e for g in sorted(w["gates"]) for e in (g - GATE_HALF, g + GATE_HALF)] + [long_ + 0.07]
                for a, b in zip(edges[::2], edges[1::2]):
                    many = max(1, round(b - a))
                    if b - a < 0.2:
                        continue
                    for k in range(many):
                        p = on(w, a + (b - a) * (k + 0.5) / many)
                        self.put(what, (p[0], y + at, p[1]), w["out"], ((b - a) / many, 1.0, 1.0))
        if left:
            say("%s: %d openings left out, no room for them between what stands out from the wall" % (self.name, left))
        return alone


def lamps(actors, gates, shape):
    """The lantern in each portal is a real light where the eye is near (AWowStreetLife's bulbs; import_streets.py lays those anew)."""
    life = next((a for a in actors.get_all_level_actors() if isinstance(a, unreal.WowStreetLife)), None)
    with open(os.path.join(REPO, "unreal", "Import", "Streets", "streets.json"), encoding="utf-8") as f:
        hung = next(m["bulbs"] for m in json.load(f)["meshes"] if m["name"] == shape)
    if not life or not hung:
        return unreal.log_error("[streets] mosques: no street life or no lantern")
    x, y, z = hung[0][:3]
    new = [unreal.MathLibrary.transform_location(g, unreal.Vector(-z * 100.0, x * 100.0, y * 100.0)) for g in gates]
    # (Those of an earlier time go: they hang straight over a portal's own foot.)
    near = lambda p: any((p.x - n.x) ** 2 + (p.y - n.y) ** 2 < 40.0 ** 2 for n in new)  # noqa: E731
    kept = [(p, c) for p, c in zip(life.get_editor_property("bulbs"), life.get_editor_property("bulb_looks")) if not near(p)]
    life.set_editor_property("bulbs", [p for p, _ in kept] + new)
    life.set_editor_property("bulb_looks", [c for _, c in kept] + [unreal.LinearColor(1.0, 0.74, 0.42, 0.0)] * len(new))
    say("%d lanterns lit among %d bulbs" % (len(new), len(kept)))


def main(name):
    import import_city as ic
    level = ic.level_of(name)
    places = os.path.join(REPO, "unreal", "Import", "Cities", name, "mosques.json")
    if not EAL.does_asset_exist(level) or not os.path.exists(places):
        return unreal.log_error("[streets] mosques: no level or no places for %s" % name)
    with open(places, encoding="utf-8") as f:
        places = json.load(f)
    with open(os.path.join(REPO, "unreal", "Import", "Cities", name, "city.json"), encoding="utf-8") as f:
        city = json.load(f)
    if not places["windows"] or city["style"] not in MANNER:
        return say("%s: none of this kind (Cairo's and Khartoum's are built by Tools/kit; Najd's and the Hijaz's have no arches)" % name)
    unreal.get_editor_subsystem(unreal.LevelEditorSubsystem).load_level(level)
    LIB.make_ready()
    look = lambda kind: [EAL.load_asset("/Game/Cities/%s/Materials/MI_%02d_%s" % (name, i, kind)) for i, m in enumerate(city["materials"]) if m["kind"] == kind]  # noqa: E731
    drawn, walls = [m for m in look("openings") if m], [m for m in look("building") if m]
    rows, hills = places["windows"] + places["portals"] + places["walls"], name in relief.table()
    for r in rows:
        r["up"] = 0.0
    if hills:
        lift(name, rows, drawn[0])
    here = Mosques(name, hills)
    here.style = city["style"]
    actors = unreal.get_editor_subsystem(unreal.EditorActorSubsystem)
    here.unseen = [a for a in actors.get_all_level_actors() if a.get_actor_label().startswith("CitySolid")]
    alone = here.stand(places, walls)
    gone = sum(unreal.WowCityLibrary.take_pieces(m, here.boxes) for m in drawn)
    cut = unreal.WowCityLibrary.cut_walls(walls, here.holes)
    actors.destroy_actors([a for a in actors.get_all_level_actors() if str(a.get_folder_path()).split("/")[0] == FOLDER])
    for what, at in here.out.items():
        shape = "mosq_%s_%s" % (what, MANNER[here.style])
        mesh = EAL.load_asset("%s/%s" % (MESHES, shape))
        if not mesh:
            unreal.log_error("[streets] mosques: no shape %s: run import_streets.py kit mosques" % shape)
            continue
        LIB.place(mesh, at, [], {}, "Mosques", FOLDER, float(SEEN[what]), False, what not in ("gate", "crest"))
    lamps(actors, here.out.get("gate", []), "mosq_gate_%s" % MANNER[here.style])
    unreal.get_editor_subsystem(unreal.LevelEditorSubsystem).save_current_level()
    say("%s: %d drawn triangles taken out, %d of the walls' cut for %d openings; set out: %s; %d openings left as they are, their walls not there or built anew" % (
        name, gone, cut, len(here.holes), ", ".join("%d %s" % (len(v), k) for k, v in here.out.items()), alone))


if __name__ == "__main__":
    for district in sys.argv[1:]:
        main(district)
