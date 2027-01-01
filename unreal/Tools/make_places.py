"""The places a force would fight for in a city: crossings, gates, bridges, roundabouts, markets and
squares between the two sides' starts, by their real names, out of the city's own map (data/maps) and the
export of its level (unreal/Import/Cities/<name>/city.json). Never at a mosque or a church.
    python3 unreal/Tools/make_places.py [cairo ...]      prints what it finds (nothing is written)
import_modes.py asks find() and puts them in the level: Domination's three flags, Hardpoint's five places
and the war's front of five, in a row from one side to the other."""

import json
import math
import os
import re
import sys

sys.path.insert(0, os.path.dirname(os.path.abspath(__file__)))
import city_map  # noqa: E402

REPO = os.path.dirname(os.path.dirname(os.path.dirname(os.path.abspath(__file__))))
CLEAR_OF_WORSHIP = 26.0   # metres from a mosque's or a church's walls to a place's middle
ROOM = 4.5                # metres from any wall; TIGHT in an old town's lanes, where nothing wider is to be had
TIGHT = 1.3
REACH = 125.0             # metres from the landmark, each way across the line between the sides
APART = 34.0              # metres between two places
ARABIC = re.compile("[\u0621-\u064a]")
LATIN = re.compile("[A-Za-z]")
CAR = ("primary", "secondary", "tertiary", "residential", "trunk", "unclassified", "service", "living_street", "pedestrian")


def clean(text, letters):
    """A name as it may be shown: no direction marks, in its own letters, or nothing."""
    text = re.sub("[\u200e\u200f\u202a-\u202e\u2066-\u2069]", "", text or "").strip()
    return text if letters.search(text) and not (letters is ARABIC and LATIN.search(text)) else ""


def names(thing):
    return clean(thing.get("name_ar"), ARABIC), clean(thing.get("name"), LATIN)


def inside(p, poly):
    hit = False
    j = len(poly) - 1
    for i in range(len(poly)):
        (xi, yi), (xj, yj) = poly[i][:2], poly[j][:2]
        if (yi > p[1]) != (yj > p[1]) and p[0] < (xj - xi) * (p[1] - yi) / (yj - yi) + xi:
            hit = not hit
        j = i
    return hit


def to_segment(p, a, b):
    dx, dy = b[0] - a[0], b[1] - a[1]
    l2 = dx * dx + dy * dy
    t = 0.0 if l2 < 1e-9 else max(0.0, min(1.0, ((p[0] - a[0]) * dx + (p[1] - a[1]) * dy) / l2))
    return math.hypot(p[0] - a[0] - dx * t, p[1] - a[1] - dy * t)


def to_poly(p, poly):
    if inside(p, poly):
        return 0.0
    return min(to_segment(p, poly[i - 1], poly[i]) for i in range(len(poly)))


def middle(points):
    return [sum(p[0] for p in points) / len(points), sum(p[-1] for p in points) / len(points)]


# Buildings worth naming a place after, by how the name begins: never a company's, a school's or a hospital's.
KNOWN = (
    ("market", ("سوق ", "السوق ", "خان ", "قيسارية ")),
    ("gate", ("باب ", "دروازة ", "قوس ")),
    ("square", ("ساحة ", "ميدان ")),
    ("landmark", ("قلعة ", "حصن ", "قصر ", "القصر ", "السراي ", "حمام ", "سبيل ", "دار ", "مبنى القشلة")),
)
ROUND = ("دوار", "ميدان", "ساحة", "roundabout", "square", "circle", "midan")
BRIDGE = ("جسر", "كوبري", "قنطرة", "bridge")
SOUQ = ("سوق", "souq", "souk", "market")


def kind_of(ar):
    for kind, words in KNOWN:
        if any(ar.startswith(w) for w in words):
            return kind
    return ""


def compass(at, mark):
    """Which way from the landmark: in both languages."""
    turn = round(math.atan2(at[0] - mark[0], mark[1] - at[1]) / (math.pi / 4)) % 8
    return (("الشمال", "north"), ("الشمال الشرقي", "north-east"), ("الشرق", "east"), ("الجنوب الشرقي", "south-east"),
            ("الجنوب", "south"), ("الجنوب الغربي", "south-west"), ("الغرب", "west"), ("الشمال الغربي", "north-west"))[turn]


def load(name, repo=REPO):
    data = json.load(open(city_map.path_of(repo, name), encoding="utf-8"))
    city = json.load(open(os.path.join(repo, "unreal", "Import", "Cities", name, "city.json"), encoding="utf-8"))
    return data, city


def find(name, repo=REPO, stand=None, sides=None):
    """The places, each {at, kind, ar, en, share, flag, zone, front}. `stand(x, z)`: whether a man can stand
    there and walk to it (the level's navigation mesh; None: not asked). `sides`: where the two sides start, by the level
    (a district of today has them there only: import_city.py chose them)."""
    data, city = load(name, repo)
    if "sides" not in city["landmark"]:
        city["landmark"]["sides"] = sides or [[], []]
    mark = city["landmark"]["at"]
    sides = [middle(s) if s else mark for s in city["landmark"]["sides"]]
    way = [sides[1][0] - sides[0][0], sides[1][1] - sides[0][1]]
    long = math.hypot(*way) or 1.0
    on = [way[0] / long, way[1] / long]

    def share(p):
        return ((p[0] - sides[0][0]) * on[0] + (p[1] - sides[0][1]) * on[1]) / long

    def across(p):
        return -(p[0] - sides[0][0]) * on[1] + (p[1] - sides[0][1]) * on[0]

    near = [b for b in data["buildings"] if any(math.hypot(q[0] - mark[0], q[1] - mark[1]) < 330 for q in b["poly"])]
    holy = [b["poly"] for b in near if b["kind"] in ("mosque", "worship")]
    streets = [s for s in data["streets"] if s["kind"] != "steps"]

    # Where streets meet: their arms, by the grid.
    cells = {}
    for s in streets:
        pts = s["pts"]
        for i, p in enumerate(pts):
            arms = []
            if i > 0:
                arms.append(math.atan2(pts[i - 1][1] - p[1], pts[i - 1][0] - p[0]))
            if i + 1 < len(pts):
                arms.append(math.atan2(pts[i + 1][1] - p[1], pts[i + 1][0] - p[0]))
            cells.setdefault((round(p[0] / 1.0), round(p[1] / 1.0)), []).append((p, arms, s))
    meets = []
    for here in cells.values():
        if len(here) < 2:
            continue
        p = middle([h[0] for h in here])
        arms = []
        for _, each, s in here:
            for a in each:
                if all(abs(math.remainder(a - b[0], math.tau)) > 0.5 for b in arms):
                    arms.append((a, s))
        if len(arms) >= 3:
            meets.append((p, arms))

    found = []

    def offer(p, kind, ar, en, worth, arms=()):
        d = math.hypot(p[0] - mark[0], p[1] - mark[1])
        if d > 190 or abs(across(p) - across(mark)) > REACH or not -0.02 < share(p) < 1.02:
            return
        if any(to_poly(p, h) < CLEAR_OF_WORSHIP for h in holy):
            return
        wall = min([to_poly(p, b["poly"]) for b in near if b["kind"] != "roof"] or [99.0])
        if wall < TIGHT or (stand and not stand(p[0], p[1])):
            return
        found.append({"at": [round(p[0], 2), round(p[1], 2)], "kind": kind, "ar": ar, "en": en, "share": share(p), "across": across(p) - across(mark),
                      "room": wall, "worth": worth + min(wall, 12.0) * 0.5 + (3.0 if kind != "crossing" else 0.0) - d * 0.03, "arms": len(arms)})

    def crossing(p, arms):
        """What a crossing is called: after the gate, market or fort at it, else its streets."""
        for g in data.get("gates", []):
            if math.hypot(g["at"][0] - p[0], g["at"][1] - p[1]) < 28:
                return ("gate",) + names(g)
        best = None
        for b in near:
            ar, en = names(b)
            kind = kind_of(ar)
            if kind and b["kind"] in ("fort", "public", "roof"):
                d = to_poly(p, b["poly"])
                if d < 32 and (best is None or d < best[0]):
                    best = (d, kind, ar, en)
        if best:
            return {"landmark": "crossing"}.get(best[1], best[1]), best[2], best[3]
        roads = []
        for s in sorted({id(a[1]): a[1] for a in arms}.values(), key=lambda s: -s["width"]):
            ar, en = names(s)
            if ar and all(ar != r[0] for r in roads):
                roads.append((ar, en))
        text = " ".join(r[0] + " " + r[1] for r in roads).lower()
        kind = "bridge" if any(w in text for w in BRIDGE) else ("roundabout" if any(w in text for w in ROUND) else ("market" if any(w in text for w in SOUQ) else "crossing"))
        if len(roads) >= 2:
            return kind, "تقاطع %s مع %s" % (roads[0][0], roads[1][0]), "%s at %s" % (roads[0][1], roads[1][1]) if roads[0][1] and roads[1][1] else ""
        if roads:
            return kind, roads[0][0], roads[0][1]
        return kind, "", ""

    for p, arms in meets:
        kind, ar, en = crossing(p, arms)
        wide = sum(a[1]["width"] for a in arms) / len(arms)
        cars = sum(1 for a in arms if a[1]["kind"] in CAR)
        offer(p, kind, ar, en, (6.0 if ar else 0.0) + min(len(arms), 5) * 2.0 + min(wide, 14.0) * 0.5 + cars * 0.7, arms)
    # A gate stands on its own, whether or not streets meet at it.
    for g in data.get("gates", []):
        ar, en = names(g)
        offer(g["at"], "gate", ar, en, 16.0)
    # Too few crossings between the two: the wider streets themselves.
    for s in streets:
        ar, en = names(s)
        pts = s["pts"]
        for a, b in zip(pts, pts[1:]):
            n = max(1, int(math.hypot(b[0] - a[0], b[1] - a[1]) / 12))
            for k in range(n):
                p = [a[0] + (b[0] - a[0]) * k / n, a[1] + (b[1] - a[1]) * k / n]
                offer(p, "street", ar, en, (3.0 if ar else 0.0) + min(s["width"], 14.0) * 0.4 - 4.0)

    found.sort(key=lambda f: -f["worth"])
    chosen = []

    def far(p, least=APART):
        return all(math.hypot(p["at"][0] - c["at"][0], p["at"][1] - c["at"][1]) >= least for c in chosen)

    def take(want, off, what, number, spread, near=None):
        """The best place near `want` of the way and `off` metres across it; one already chosen may serve."""
        def cost(f):
            return f["worth"] - ((f["share"] - want) / 0.1) ** 2 * 7.0 - abs(f["across"] - off) * 0.12 - max(0.0, ROOM - f["room"]) * 3.0
        best = None
        for room, least in ((ROOM, APART), (2.6, APART), (TIGHT, APART), (TIGHT, 22.0)):
            def close(f):
                return not near or math.hypot(f["at"][0] - near[0], f["at"][1] - near[1]) < 92.0
            old = [c for c in chosen if abs(c["share"] - want) < spread and c.get(what, -1) < 0 and close(c)]
            new = [f for f in found if abs(f["share"] - want) < spread and f["room"] >= room and far(f, least) and close(f)]
            best = max(new, key=cost) if new else None
            if old and (best is None or cost(max(old, key=cost)) + 6.0 >= cost(best)):
                best = max(old, key=cost)
            if best is not None:
                break
        if best is None:
            return take(want, off, what, number, spread) if near else None
        if best not in chosen:
            chosen.append(best)
        best[what] = number

    def row(wants, what, lo, hi, spread=0.12):
        """Places in a row across the ground, one near each of `wants` of the way: the best of them all together,
        their own worth against the walk from each to the next (`lo` to `hi` metres is a good one). Taken one by
        one, Al-Dirah's middle flag stood 200 m from the first, and nobody went."""
        stages = []
        for want in wants:
            can = [f for f in found if abs(f["share"] - want) < spread and f["room"] >= TIGHT and (f in chosen or far(f))]
            rated = sorted(((f["worth"] - ((f["share"] - want) / 0.1) ** 2 * 7.0 - abs(f["across"]) * 0.05 - max(0.0, ROOM - f["room"]) * 3.0
                             + (6.0 if f in chosen else 0.0), k, f) for k, f in enumerate(can)), key=lambda r: -r[0])[:60]
            stages.append(rated)
        again = lambda: spread < 0.2 and row(wants, what, lo, hi, 0.2)      # noqa: E731
        if not all(stages):
            return again()
        best = [(r[0], None) for r in stages[0]]
        ways = [best]
        for one, two in zip(stages, stages[1:]):
            now = []
            for worth, _, f in two:
                top = None
                for k, (_, _, g) in enumerate(one):
                    leg = math.hypot(f["at"][0] - g["at"][0], f["at"][1] - g["at"][1])
                    if leg < APART or f["share"] <= g["share"]:
                        continue
                    sum_ = best[k][0] + worth - max(0.0, leg - hi) * 0.25 - max(0.0, lo - leg) * 0.5
                    if top is None or sum_ > top[0]:
                        top = (sum_, k)
                now.append(top or (-1e9, None))
            best = now
            ways.append(now)
        k = max(range(len(best)), key=lambda i: best[i][0])
        if best[k][0] < -1e8:
            return again()
        for i in range(len(wants) - 1, -1, -1):
            f = stages[i][k][2]
            if f not in chosen:
                chosen.append(f)
            f[what] = i
            k = ways[i][k][1]
        return True

    # The front first: five in a row; then the flags and the hardpoint's, on the same places where they do.
    if not row((0.16, 0.33, 0.5, 0.67, 0.84), "front", 42.0, 75.0):
        for i, want in ((2, 0.5), (0, 0.16), (4, 0.84), (1, 0.33), (3, 0.67)):
            take(want, 0.0, "front", i, 0.1)
    if not row((0.2, 0.5, 0.8), "flag", 55.0, 90.0):
        for i, want in ((1, 0.5), (0, 0.2), (2, 0.8)):
            take(want, 0.0, "flag", i, 0.12)
    for i, (want, off) in enumerate(((0.5, 0.0), (0.4, -45.0), (0.6, 45.0), (0.38, 40.0), (0.62, -40.0))):
        # (Each a run of some twenty seconds from the first, no more: it moves on after a minute.)
        first = next((c["at"] for c in chosen if c.get("zone", -1) == 0), None)
        take(want, off, "zone", i, 0.24 if first else 0.18, first)
    # In a row means in a row.
    for what, by in (("front", "share"), ("flag", "share"), ("zone", "zone")):
        for i, c in enumerate(sorted([c for c in chosen if c.get(what, -1) >= 0], key=lambda c: c[by])):
            c[what] = i

    # Their names: a street of its own where a crossing has none, else the district's; two of one name are
    # told apart by which way from the landmark they lie.
    def named(c):
        best = None
        for s in streets:
            ar, en = names(s)
            if ar:
                d = min(to_segment(c["at"], a, b) for a, b in zip(s["pts"], s["pts"][1:]))
                if d < 30 and (best is None or d < best[0]):
                    best = (d, ar, en)
        return best[1:] if best else (clean(city.get("district_ar"), ARABIC), city.get("district", ""))

    chosen.sort(key=lambda c: c["share"])
    for c in chosen:
        if not c["ar"]:
            c["ar"], c["en"] = named(c)
        if not c["en"]:
            c["en"] = city.get("district", "")
    for key, which, join in (("ar", 0, "%s - %s"), ("en", 1, "%s - %s")):
        many = {}
        for c in chosen:
            many.setdefault(c[key], []).append(c)
        for name_, all_ in many.items():
            if len(all_) < 2:
                continue
            said = {}
            for c in all_:
                way = compass(c["at"], mark)[which]
                said[way] = said.get(way, 0) + 1
                c[key] = join % (name_, way) + (" %d" % said[way] if said[way] > 1 else "")
    return chosen


def fair(name, repo=REPO):
    """How far apart the two sides' starts are, straight (metres)."""
    _, city = load(name, repo)
    a, b = [middle(s) if s else city["landmark"]["at"] for s in city["landmark"].get("sides", [[], []])]
    return math.hypot(a[0] - b[0], a[1] - b[1])


def about(name, repo=REPO):
    """What the briefing calls the ground: the district and the city, in both languages."""
    _, city = load(name, repo)
    return {k: city.get(k, "") for k in ("district_ar", "district", "city_ar", "city")}


if __name__ == "__main__":
    cities = sys.argv[1:] or [c for c in sorted(os.listdir(os.path.join(REPO, "unreal", "Import", "Cities"))) if os.path.exists(os.path.join(REPO, "data", "maps", c + ".json"))]
    for c in cities:
        print("== %s  %.0f m between the sides  %s" % (c, fair(c), about(c)))
        for f in find(c):
            print("  %-10s share %.2f across %4.0f room %4.1f  flag %2d zone %2d front %2d  worth %5.1f arms %d  %s | %s  %s" % (
                f["kind"], f["share"], f["across"], f["room"], f.get("flag", -1), f.get("zone", -1), f.get("front", -1), f["worth"], f["arms"], f["ar"], f["en"], f["at"]))
