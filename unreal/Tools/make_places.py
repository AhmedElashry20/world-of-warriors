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

REPO = os.path.dirname(os.path.dirname(os.path.dirname(os.path.abspath(__file__))))
CLEAR_OF_WORSHIP = 26.0   # metres from a mosque's or a church's walls to a place's middle
ROOM = 4.5                # metres from any wall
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


# Kinds of building worth naming a place after, by a word in the name: never a company's.
KNOWN = (
    ("market", ("سوق", "خان ", "وكالة", "قيسارية", "souq", "souk", "khan ", "wekal", "wikala", "market")),
    ("gate", ("باب ", "دروازة", "gate", "bab ")),
    ("square", ("ساحة", "ميدان", "square", "midan")),
    ("landmark", ("قلعة", "حصن", "قصر", "برج الساعة", "حمام ", "سبيل", "fort", "palace", "citadel", "hammam", "sabil", "clock tower")),
)
ROUND = ("دوار", "ميدان", "ساحة", "roundabout", "square", "circle", "midan")
BRIDGE = ("جسر", "كوبري", "قنطرة", "bridge")
SOUQ = ("سوق", "souq", "souk", "market")


def kind_of(ar, en):
    low = (ar + " " + en).lower() + " "
    for kind, words in KNOWN:
        if any(w in low for w in words):
            return kind
    return ""


def load(name, repo=REPO):
    data = json.load(open(os.path.join(repo, "data", "maps", name + ".json"), encoding="utf-8"))
    city = json.load(open(os.path.join(repo, "unreal", "Import", "Cities", name, "city.json"), encoding="utf-8"))
    return data, city


def find(name, repo=REPO, stand=None):
    """The places, each {at, kind, ar, en, share, flag, zone, front}. `stand(x, z)`: whether a man can stand
    there and walk to it (the level's navigation mesh; None: not asked)."""
    data, city = load(name, repo)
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
        if wall < ROOM or (stand and not stand(p[0], p[1])):
            return
        found.append({"at": [round(p[0], 2), round(p[1], 2)], "kind": kind, "ar": ar, "en": en, "share": share(p), "across": across(p) - across(mark),
                      "worth": worth + min(wall, 12.0) * 0.5 + (3.0 if kind != "crossing" else 0.0) - d * 0.03, "arms": len(arms)})

    def crossing(p, arms):
        """What a crossing is called: after the gate, market or fort at it, else its streets."""
        for g in data.get("gates", []):
            if math.hypot(g["at"][0] - p[0], g["at"][1] - p[1]) < 28:
                return ("gate",) + names(g)
        best = None
        for b in near:
            ar, en = names(b)
            kind = kind_of(ar, en)
            if kind and b["kind"] not in ("mosque", "worship") and ar:
                d = to_poly(p, b["poly"])
                if d < 32 and (best is None or d < best[0]):
                    best = (d, kind, ar, en)
        if best:
            kind = {"landmark": "crossing"}.get(best[1], best[1])
            return kind, "عند " + best[2] if best[1] == "landmark" else best[2], ("By " + best[3] if best[1] == "landmark" else best[3]) if best[3] else ""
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

    def take(want, off, what, number, spread=0.13):
        """The best place near `want` of the way and `off` metres across it; one already chosen may serve."""
        def cost(f):
            return f["worth"] - abs(f["share"] - want) * long * 0.35 - abs(f["across"] - off) * 0.12
        old = [c for c in chosen if abs(c["share"] - want) < spread and c.get(what, -1) < 0]
        new = [f for f in found if abs(f["share"] - want) < spread and far(f)]
        best = max(new, key=cost) if new else None
        if old and (best is None or cost(max(old, key=cost)) + 6.0 >= cost(best)):
            best = max(old, key=cost)
        if best is None:
            return
        if best not in chosen:
            chosen.append(best)
        best[what] = number

    # The front first: five in a row; then the flags and the hardpoint's, on the same places where they do.
    for i, want in enumerate((0.16, 0.33, 0.5, 0.67, 0.84)):
        take(want, 0.0, "front", i, 0.12)
    for i, want in enumerate((0.2, 0.5, 0.8)):
        take(want, 0.0, "flag", i, 0.17)
    for i, (want, off) in enumerate(((0.5, 0.0), (0.38, -45.0), (0.62, 45.0), (0.36, 40.0), (0.64, -40.0))):
        take(want, off, "zone", i, 0.2)
    # In a row means in a row.
    row = sorted([c for c in chosen if c.get("front", -1) >= 0], key=lambda c: c["share"])
    for i, c in enumerate(row):
        c["front"] = i
    row = sorted([c for c in chosen if c.get("flag", -1) >= 0], key=lambda c: c["share"])
    for i, c in enumerate(row):
        c["flag"] = i
    for i, c in enumerate(sorted([c for c in chosen if c.get("zone", -1) >= 0], key=lambda c: c["zone"])):
        c["zone"] = i
    # Two may not have one name: the second says where it is.
    mark_ar, mark_en = city.get("district_ar", ""), city.get("district", "")
    said = set()
    for c in sorted(chosen, key=lambda c: c["share"]):
        if not c["ar"]:
            kinds = {"crossing": ("مفرق", "Crossing"), "street": ("طريق", "Street"), "roundabout": ("دوار", "Roundabout"), "bridge": ("جسر", "Bridge"), "gate": ("بوابة", "Gate"), "market": ("سوق", "Market"), "square": ("ساحة", "Square")}[c["kind"]]
            c["ar"], c["en"] = "%s %s" % (kinds[0], mark_ar), "%s %s" % (mark_en, kinds[1].lower())
        if c["ar"] in said:
            east, south = c["at"][0] - mark[0], c["at"][1] - mark[1]
            where = (("شرق", "East"), ("غرب", "West"))[east < 0] if abs(east) > abs(south) else (("جنوب", "South"), ("شمال", "North"))[south < 0]
            c["ar"], c["en"] = "%s %s" % (where[0], c["ar"]), "%s of %s" % (where[1], c["en"]) if c["en"] else ""
        if c["ar"] in said:
            c["ar"], c["en"] = c["ar"] + " - 2", c["en"] and c["en"] + " - 2"
        said.add(c["ar"])
        if not c["en"]:
            c["en"] = "%s %s" % (mark_en, {"street": "street", "crossing": "crossing"}.get(c["kind"], c["kind"]))
    return sorted(chosen, key=lambda c: c["share"])


def about(name, repo=REPO):
    """What the briefing calls the ground: the district and the city, in both languages."""
    _, city = load(name, repo)
    return {k: city.get(k, "") for k in ("district_ar", "district", "city_ar", "city")}


if __name__ == "__main__":
    cities = sys.argv[1:] or [c for c in sorted(os.listdir(os.path.join(REPO, "unreal", "Import", "Cities"))) if os.path.exists(os.path.join(REPO, "data", "maps", c + ".json"))]
    for c in cities:
        print("==", c, about(c))
        for f in find(c):
            print("  %-10s share %.2f across %4.0f  flag %2d zone %2d front %2d  worth %5.1f arms %d  %s | %s  %s" % (
                f["kind"], f["share"], f["across"], f.get("flag", -1), f.get("zone", -1), f.get("front", -1), f["worth"], f["arms"], f["ar"], f["en"], f["at"]))
