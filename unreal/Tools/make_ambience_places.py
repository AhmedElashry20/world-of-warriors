"""Where each city's sounds come from: reads what was exported of every city (Import/Cities, by export_city.sh)
and its map (data/maps), and writes Content/Data/Ambience/<Level>.json: cafes, smiths, bakeries, coolers,
palms, quays, boats, radios, lanes ... each as [x, y, z] in the map's metres (a lane with the way it runs,
a market with how many shops it has). Text, small, and kept in the repository: the levels hold nothing of it.

    python3 Tools/make_ambience_places.py            every city there is an export of
    python3 Tools/make_ambience_places.py cairo      one

Needs numpy; the editor is not needed. Nothing is put in or against a mosque or a church: what lies within
CLEAR metres of one is left out, and music within CLEAR_MUSIC."""

import json
import math
import os
import re
import sys

sys.path.insert(0, os.path.dirname(os.path.abspath(__file__)))
import city_map  # noqa: E402

import numpy as np

HERE = os.path.dirname(os.path.abspath(__file__))
REPO = os.path.dirname(os.path.dirname(HERE))
CITIES = os.path.join(HERE, "..", "Import", "Cities")
OUT = os.path.join(HERE, "..", "Content", "Data", "Ambience")
MARGIN = 70.0        # metres past the playable ground that are still heard from inside it
CLEAR, CLEAR_MUSIC = 12.0, 45.0

# A shop's trade as its front is numbered (scenes/maps/own_wares.gd) and as its sign is drawn (shop_signs).
TRADES = "GROCER SPICES CLOTH GREENS BAKERY PHONES PHARMACY SWEETS BRASS HOUSEHOLD BOOKS PERFUMES CLOTHES BARBER ELECTRICS CAFE".split()
SIGNS = {16: "GROCER", 17: "SPICES", 18: "CLOTH", 19: "GREENS", 20: "BAKERY", 21: "BRASS", 22: "CLOTHES", 23: "CAFE"}
# Which trade is heard as what.
HEARD = {"BRASS": "smith", "CAFE": "cafe", "BAKERY": "bakery", "CLOTH": "tailor", "CLOTHES": "tailor", "BARBER": "barber", "BOOKS": "books",
         "GREENS": "juice", "SWEETS": "juice", "SPICES": "spices"}
# Where copper is beaten, whatever the signs there say: Khan al-Khalili's lanes; the khans south of the
# Umayyad mosque (place in the map's metres, how far round).
SMITHS = {"cairo": ((58.0, 200.0), 60.0), "damascus": ((-74.0, 135.0), 70.0)}
WATER = {"beirut": "sea", "tripoli": "sea", "algiers": "sea", "abudhabi": "sea", "dubai": "creek", "deira": "creek", "khartoum": "river", "baghdad": "river",
         "damascus": "stream", "jeddah": "", "dubai_downtown": "lake", "dubai_marina": "creek", "doha_westbay": "sea", "riyadh_kafd": "", "capital_cbd": "", "jeddah_hamra": "sea"}
# Where most of what one walks on is earth.
UNPAVED = {"town", "khartoum"}
REGION = {"riyadh": "najd", "riyadh_olaya": "najd", "riyadh_kafd": "najd", "capital_cbd": "egypt", "town": "najd", "dubai": "gulf", "dubai_downtown": "gulf", "dubai_marina": "gulf", "doha_westbay": "gulf", "deira": "gulf", "abudhabi": "gulf", "jeddah": "hijaz", "jeddah_hamra": "hijaz",
          "cairo": "egypt", "cairo_downtown": "egypt", "khartoum": "sudan", "damascus": "levant", "beirut": "levant", "amman": "levant", "baghdad": "iraq",
          "tripoli": "maghreb", "algiers": "maghreb"}

# A street named a market is one from end to end.
SOUQ = re.compile(r"\bsou[qk]\b|market|bazaar|khan al khalili|سوق|خان الخليلي|بازار", re.I)

# How far apart two of a kind are at least, and how many a city has at most.
KEEP = {"market": (30, 70), "cafe": (20, 60), "smith": (14, 40), "bakery": (30, 30), "tailor": (30, 30), "barber": (30, 30), "books": (22, 30), "juice": (36, 30),
        "spices": (30, 30), "cooler": (13, 260), "plant": (34, 70), "box": (36, 50), "shutter": (32, 70), "awning": (24, 90), "palm": (17, 150), "tree": (20, 80),
        "roof": (40, 120), "wall": (26, 150), "yard": (55, 30), "fountain": (10, 20), "quay": (28, 70), "boat": (12, 60), "radio": (20, 20), "generator": (75, 24),
        "lane": (34, 150), "street": (40, 130), "road": (60, 80), "tin": (22, 40), "well": (20, 6), "square": (60, 10)}


def level_of(name):
    return "".join(w.capitalize() for w in name.split("_"))


class City:
    def __init__(self, name):
        self.name = name
        folder = os.path.join(CITIES, name)
        with open(os.path.join(folder, "city.json"), encoding="utf-8") as f:
            self.d = json.load(f)
        self.bin = np.memmap(os.path.join(folder, "city.bin"), dtype="u1", mode="r")
        p = city_map.path_of(REPO, name)
        self.map = {}
        if os.path.exists(p):
            with open(p, encoding="utf-8") as f:
                self.map = json.load(f)
        c, h = self.d["play"]["centre"], self.d["play"]["half"]
        self.box = (c[0] - h[0] - MARGIN, c[0] + h[0] + MARGIN, c[1] - h[1] - MARGIN, c[1] + h[1] + MARGIN)
        self.centre = c
        self.found = {}
        self.holy = [np.array(b["poly"], float) for b in self.map.get("buildings", []) if b.get("kind") in ("mosque", "worship")]

    def near(self, x, z, more=0.0):
        a, b, c, d = self.box
        return a - more <= x <= b + more and c - more <= z <= d + more

    def add(self, kind, x, y, z, *more):
        if self.near(x, z):
            self.found.setdefault(kind, []).append((float(x), float(y), float(z)) + tuple(float(m) for m in more))

    def read(self, at, count, wide, kind):
        size = count * wide * np.dtype(kind).itemsize
        return np.frombuffer(self.bin[at:at + size].tobytes(), kind).reshape(count, wide)

    def section(self, m, s):
        n, a = s["vertices"], s["at"]
        return dict(v=self.read(a, n, 3, "<f4") + np.array(m["origin"], "f4"), uv=self.read(a + 24 * n, n, 2, "<f4"), uv2=self.read(a + 32 * n, n, 2, "<f4"),
                    rgba=self.read(a + 40 * n, n, 4, "u1"))

    def look(self, s):
        m = self.d["materials"][s["material"]]
        pictures = list((m.get("textures") or {}).values())
        return m["kind"], pictures[0].split("/")[-1] if pictures else "", (m.get("params") or {}).get("albedo") or [1, 1, 1, 1]


def distance_to(poly, x, z):
    """0 inside, else the metres to its nearest wall."""
    inside, best = False, 1e9
    n = len(poly)
    for i in range(n):
        (ax, az), (bx, bz) = poly[i - 1], poly[i]
        if (az > z) != (bz > z) and x < (bx - ax) * (z - az) / (bz - az) + ax:
            inside = not inside
        dx, dz = bx - ax, bz - az
        t = min(max(((x - ax) * dx + (z - az) * dz) / (dx * dx + dz * dz + 1e-9), 0), 1)
        best = min(best, math.hypot(x - ax - t * dx, z - az - t * dz))
    return 0.0 if inside else best


def props(c):
    """What stands in the streets as one thing repeated, told apart by its size and its picture."""
    by = {m["name"]: m for m in c.d["meshes"]}
    for i in c.d["instances"]:
        m = by[i["mesh"]]
        looks, v = set(), []
        for s in m["sections"]:
            looks.add(c.look(s)[:2])
            v.append(c.read(s["at"], s["vertices"], 3, "<f4"))
        v = np.concatenate(v)
        low, size = v.min(0), v.max(0) - v.min(0)
        at = c.read(i["at"], i["count"], 20, "<f4")[:, 9:12]
        pictures = " ".join(p for _, p in looks)
        kinds = set(k for k, _ in looks)
        what, up = None, size[1] * 0.5 + low[1]

        def like(x, y, z):
            return abs(size[0] - x) < 0.12 and abs(size[1] - y) < 0.12 and abs(size[2] - z) < 0.12
        if "date_palm_fronds" in pictures:
            what, up = "palm", size[1] * 0.8
        elif "own_tree" in kinds and size[1] > 4:
            what, up = "tree", size[1] * 0.7
        elif "own_wares" in kinds and (like(0.72, 0.61, 0.49) or like(0.94, 0.81, 0.42)):
            what = "cooler"
        elif "own_wares" in kinds and (like(1.5, 2.1, 1.3) or like(1.9, 1.7, 1.7)):
            what = "plant"
        elif "utility_box" in pictures:
            what = "box"
        elif "rollershutter_door" in pictures:
            what = "shutter"
        elif "corrugated_iron" in pictures:
            what = "tin"
        elif "old_planks_02" in pictures and size[0] > 8:
            what, up = "boat", 0.8
        elif "coffee_bits" in pictures or "monobloc_chair" in pictures:
            what, up = "seat", 0.8
        if what:
            for x, y, z in at:
                c.add(what, x, y + up, z)


# A modern district's things (Tools/modern/things.py) by their names: what each is heard as, and how high.
MODERN = {"cafe_set": ("cafe", 0.8), "chiller": ("plant", 1.0), "vent": ("cooler", 0.6), "fridge": ("cooler", 1.0), "charger": ("box", 1.0), "doorway": ("shutter", 1.3), "parasol": ("awning", 2.4),
          "palm0": ("palm", 7.0), "palm1": ("palm", 7.0), "jet": ("fountain", 0.4)}


def modern(c):
    for i in c.d["instances"]:
        heard = MODERN.get(i["mesh"][5:])
        if heard:
            for x, y, z in c.read(i["at"], i["count"], 20, "<f4")[:, 9:12]:
                if y < 30:
                    c.add(heard[0], x, y + heard[1], z)


def fronts(c):
    """Every shop's front and what it sells; the radios on their shelves; water, by its shape."""
    shops, written = [], 0
    for m in c.d["meshes"]:
        if m["name"].startswith("Prop"):
            continue
        for s in m["sections"]:
            kind, picture, colour = c.look(s)
            if kind == "own_wares":
                g = c.section(m, s)
                quad = np.nonzero((g["rgba"][:, 3] == 0) & (np.abs(g["uv2"][:, 0]) > 0.8) & (g["uv"][:, 0] >= 0) & (g["uv"][:, 0] < 16))[0]
                shops += [(g["v"][k], TRADES[int(g["uv"][k, 0])]) for k in quad[::4]]
                written = len(shops)
            elif kind == "shop_signs":
                g = c.section(m, s)
                for k in range(0, s["vertices"] - 3, 4):
                    u, w = g["uv"][k:k + 4, 0].min() * 2048 / 682, g["uv"][k:k + 4, 1].min() * 2048 / 248
                    pick = int(round(u)) + 3 * int(round(w))
                    shops.append((g["v"][k:k + 4].mean(0) - np.array([0, 1.2, 0], "f4"), SIGNS.get(pick, TRADES[pick % 16])))
            elif kind == "standard" and not picture and abs(colour[0] - 1.0) < 0.01 and abs(colour[1] - 0.56) < 0.01 and abs(colour[2] - 0.2) < 0.02:
                v = c.section(m, s)["v"]
                for k in range(0, len(v), 36):
                    c.add("radio", *v[k:k + 36].mean(0))
            elif kind == "city_water":
                v = c.section(m, s)["v"]
                low, high = v.min(0), v.max(0)
                if max(high[0] - low[0], high[2] - low[2]) < 14:
                    c.add("fountain", *((low + high) / 2 + np.array([0, 0.3, 0])))
    if written < 40:
        # (These fronts do not say what they sell: a cooler hangs over each shop's door; who is under it, the
        # place itself decides, the same every time.)
        shops += [(np.array([x, 1.4, z]), TRADES[int(abs(x * 7.3 + z * 13.7)) % 16]) for x, y, z in c.found.get("cooler", []) if y < 3.2]
    return shops


def trades(c, shops):
    cells = {}
    middle, round_ = SMITHS.get(c.name, ((0, 0), 0.0))
    for at, trade in shops:
        x, y, z = (float(q) for q in at)
        if not c.near(x, z):
            continue
        cells.setdefault((int(x // 40), int(z // 40)), []).append((x, y, z))
        if round_ and math.hypot(x - middle[0], z - middle[1]) < round_ and trade in ("HOUSEHOLD", "PERFUMES", "PHONES", "ELECTRICS", "PHARMACY", "BRASS"):
            trade = "BRASS"
        if trade in HEARD:
            c.add(HEARD[trade], x, 1.4, z)
        c.add("awning", x, 2.7, z)
        if not c.found.get("shutter") or c.d["style"] not in ("gulf", "gulf_modern", "najdi", "baghdadi"):
            c.found.setdefault("front", []).append((x, 1.3, z))
    for group in cells.values():
        if len(group) >= 5:
            g = np.array(group)
            c.add("market", g[:, 0].mean(), 1.7, g[:, 2].mean(), min(len(group), 60))
    if not c.found.get("shutter"):
        c.found["shutter"] = c.found.get("front", [])
    c.found.pop("front", None)
    # Chairs put out together are a cafe, whatever the sign says.
    seats = c.found.pop("seat", [])
    for i, s in enumerate(seats):
        if sum(1 for t in seats if abs(t[0] - s[0]) < 3.5 and abs(t[2] - s[2]) < 3.5) >= 3:
            c.add("cafe", *s)


def streets(c):
    for s in c.map.get("streets", []):
        pts = np.array(s["pts"], float)
        kind = {"primary": "road", "secondary": "road", "tertiary": "road", "trunk": "road", "footway": "lane", "pedestrian": "lane", "path": "lane", "steps": "lane",
                "living_street": "lane"}.get(s["kind"].replace("_link", ""), "street")
        if kind == "street" and s.get("width", 6) < 4.5:
            kind = "lane"
        souq = SOUQ.search((s.get("name") or "") + " " + (s.get("name_ar") or ""))
        for a, b in zip(pts[:-1], pts[1:]):
            long = float(np.hypot(*(b - a)))
            for k in range(max(int(long // 25), 1)):
                if long < 8:
                    continue
                p = a + (b - a) * (k + 0.5) / max(int(long // 25), 1)
                c.add(kind, p[0], 0.8, p[1], (b - a)[0] / long, (b - a)[1] / long)
                if souq:
                    c.add("market", p[0], 1.7, p[1], 45)
    if not c.map:
        pts = [p for p in c.d["streets"]]
        for x, y, z in pts:
            c.add("lane", x, 0.8, z, *((1, 0) if abs(x) > abs(z) else (0, 1)))


def houses(c):
    """Roofs for birds, walls with their windows and washing over the lanes, and in Damascus the courtyards."""
    ways = [np.array(p) for k in ("lane", "street") for p in c.found.get(k, [])]
    ways = np.array([[w[0], w[2]] for w in ways]) if ways else np.zeros((0, 2))
    for b in c.map.get("buildings", []):
        if b.get("kind") in ("mosque", "worship", "fort"):
            continue
        poly = np.array(b["poly"], float)
        mid = poly.mean(0)
        if not c.near(*mid):
            continue
        high = float(b.get("height") or 3.2 * float(b.get("levels") or 2))
        c.add("roof", mid[0], high + 0.6, mid[1])
        x, z = poly[:, 0], poly[:, 1]
        area = abs(float((x * np.roll(z, 1) - z * np.roll(x, 1)).sum())) / 2
        if c.d["style"] == "damascene" and c.name == "damascus" and area > 320:
            c.add("yard", mid[0], 0.6, mid[1])
        if high > 5 and len(ways):
            for i in range(len(poly)):
                m = (poly[i - 1] + poly[i]) / 2
                if np.hypot(*(poly[i] - poly[i - 1])) > 5 and np.hypot(*(ways - m).T).min() < 7:
                    c.add("wall", m[0], min(high - 1.2, 4.6), m[1])
                    break


def shore(c):
    """Points along the water's edge, where a man can stand and hear it."""
    if not WATER.get(c.name):
        return
    for w in c.map.get("water", []):
        poly = np.array(w["poly"], float)
        if max(np.ptp(poly[:, 0]), np.ptp(poly[:, 1])) < 14:
            continue
        for a, b in zip(poly, np.roll(poly, -1, axis=0)):
            long = float(np.hypot(*(b - a)))
            for k in range(int(long // 14) + 1):
                p = a + (b - a) * min(k * 14 / max(long, 1e-6), 1)
                c.add("quay", p[0], 0.3, p[1])


def generators(c):
    """By a wall behind the shops, one for every few of them."""
    r = np.random.default_rng(len(c.found.get("wall", [])))
    walls = c.found.get("wall", []) or c.found.get("lane", [])
    for i in r.permutation(len(walls)):
        x, _, z = walls[i][:3]
        c.add("generator", x, 0.8, z)


def thin(c):
    """The places kept: apart from their like, not by a house of prayer, the nearest to the middle first."""
    out = {}
    for kind, found in sorted(c.found.items()):
        apart, most = KEEP[kind]
        clear = CLEAR_MUSIC if kind in ("radio", "cafe") else (0.0 if kind in ("palm", "tree", "quay", "lane", "street", "road", "roof") else CLEAR)
        r = np.random.default_rng(7)
        order = r.permutation(len(found)) if kind not in ("market",) else np.argsort([-f[3] for f in found])
        kept = []
        cells = {}
        for i in order:
            p = found[i]
            key = (int(p[0] // apart), int(p[2] // apart))
            if any(math.hypot(p[0] - q[0], p[2] - q[2]) < apart for dx in (-1, 0, 1) for dz in (-1, 0, 1) for q in cells.get((key[0] + dx, key[1] + dz), [])):
                continue
            if clear and any(distance_to(h, p[0], p[2]) < clear for h in c.holy if abs(h[:, 0].mean() - p[0]) < 160 and abs(h[:, 1].mean() - p[2]) < 160):
                continue
            cells.setdefault(key, []).append(p)
            kept.append(p)
        if len(kept) > most:
            # Spread over the whole ground, not all in one corner: every so-manieth by distance from the middle.
            kept.sort(key=lambda p: math.hypot(p[0] - c.centre[0], p[2] - c.centre[1]))
            inside = [p for p in kept if math.hypot(p[0] - c.centre[0], p[2] - c.centre[1]) < 240]
            rest = [p for p in kept if p not in inside]
            kept = (inside[::max(len(inside) // most, 1)] + rest)[:most]
        if kept:
            out[kind] = [[round(q, 1 if j < 3 else 2) for j, q in enumerate(p)] for p in kept]
    return out


def town(c):
    """The walled town has no map of streets: its square, its two wells and its stalls as they were built."""
    c.add("square", 0, 1.0, 0)
    c.add("market", 0, 1.7, 0, 20)
    for x, z in ((-12.0, 14.0), (26.0, -30.0)):
        c.add("well", x, 0.8, z)
    r = np.random.default_rng(3)
    for k in range(40):
        a, d = r.uniform(0, 2 * math.pi), r.uniform(22, 105)
        c.add("roof", d * math.cos(a), 5.5, d * math.sin(a))
        c.add("wall", d * math.sin(a), 3.2, d * math.cos(a))
    for x, z in ((8, 10), (-20, 6), (14, -18)):
        c.add("cafe", x, 0.8, z)
    for x, z in ((18, 22), (-26, -16)):
        c.add("smith", x, 1.0, z)
        c.add("bakery", -x, 1.0, z)


def make(name):
    c = City(name)
    if c.d.get("modern"):
        modern(c)
    else:
        props(c)
        trades(c, fronts(c))
    streets(c)
    houses(c)
    shore(c)
    if name == "town":
        town(c)
    else:
        at = c.d["landmark"]["at"]
        c.add("square", at[0], 1.0, at[1])
    generators(c)
    places = thin(c)
    data = {"city": name, "region": REGION.get(name, "levant"), "style": "gulf_modern" if c.d.get("modern") else c.d["style"], "water": WATER.get(name, ""),
            "centre": [round(q, 1) for q in c.centre], "half": c.d["play"]["half"], "paved": name not in UNPAVED, "places": places}
    os.makedirs(OUT, exist_ok=True)
    path = os.path.join(OUT, level_of(name) + ".json")
    lines = ['\t\t"%s": %s' % (k, json.dumps(v, separators=(",", ":"))) for k, v in places.items()]
    head = ['\t"%s": %s' % (k, json.dumps(v)) for k, v in data.items() if k != "places"]
    with open(path, "w", encoding="utf-8") as f:
        f.write("{\n" + ",\n".join(head) + ',\n\t"places": {\n' + ",\n".join(lines) + "\n\t}\n}\n")
    print("%-15s %5d bytes  %s" % (level_of(name), os.path.getsize(path), " ".join("%s %d" % (k, len(v)) for k, v in places.items())))


if __name__ == "__main__":
    for n in sys.argv[1:] or sorted(os.listdir(CITIES)):
        make(n)
