"""What stands round a district past the map's own four kilometres, to the horizon: the real towers at
their real places (data/maps/<city>_skyline.json), the outer districts, the hills and mountains, the sea and
the river, and the one or two things that city is known by. Plain Python:
    python3 unreal/Tools/make_horizon.py cairo          (or: all)
Writes unreal/Import/Look/<city>_horizon.json and .bin, shaped as city.json and city.bin are;
Tools/import_look.py brings it into the level. Our own work, but for the towers' outlines (OpenStreetMap,
ODbL, credited with the map). Metres from the district's middle: x east, y up, z south."""

import array
import json
import math
import os
import random
import sys

HERE = os.path.dirname(os.path.abspath(__file__))
REPO = os.path.dirname(os.path.dirname(HERE))
OUT = os.path.join(os.path.dirname(HERE), "Import", "Look")
sys.path.insert(0, HERE)
import city_looks  # noqa: E402

BUILT, HILL, SEA, PLUME = range(4)      # the materials, in import_look.py's order
SECTORS = 8
NEAR = 2600.0                           # the map's own export has the towers this far (city_map.gd SKY_TALL_REACH)
FAR = 40000.0

# Lie of the land, from the maps. hills: from and to (degrees from north, clockwise), from and to (km), the
# ridge's height over the city (m), how broken, its colour, how much is built on it. water: outlines, closed
# far out at sea; rivers: a width and the line of the middle. (Inside the district, and wherever it goes on past
# it, the map's own water lies a hand higher and is the one seen: these only carry it on.) A row may be
# another's seen from a place `shift` metres off.
LANDS = {
    "cairo": {
        "hills": [(100, 176, 2.5, 6.5, 165, 0.35, "#b7976a", 0.25), (182, 202, 1.9, 3.1, 78, 0.10, "#b39568", 0.0), (60, 104, 5.0, 11.0, 120, 0.4, "#bb9c70", 0.2)],
        "rivers": [(430, [(-3300, -12000), (-2900, -6000), (-3250, -3000), (-3150, -1200), (-3160, 600), (-3200, 3000), (-3500, 6000), (-3000, 12000)]),
                   (170, [(-3300, -2300), (-4080, -1300), (-4250, 400), (-3950, 1900), (-3350, 2900)])],
        "marks": [("citadel", -160, 2330), ("pyramids", -12200, 7900)],
        "sprawl": (7500.0, 0.80, (12, 34), 0.5), "palms": 0.1,
    },
    "cairo_downtown": {"like": "cairo", "shift": (2457, -415)},
    "damascus": {
        # Qasioun over the city to the north-west, bare and brown, houses climbing its foot.
        "hills": [(276, 352, 2.6, 6.2, 520, 0.30, "#a98d6b", 0.55), (340, 400, 4.5, 10.0, 330, 0.40, "#ad916f", 0.15), (225, 280, 9.0, 22.0, 620, 0.40, "#a58c70", 0.0),
                  (30, 75, 9.0, 17.0, 260, 0.40, "#b0956f", 0.0)],
        "sprawl": (6500.0, 0.72, (10, 26), 0.35), "palms": 0.0,
    },
    "amman": {
        # The jabals, each covered to its top.
        "hills": [(-10, 50, 1.6, 4.6, 110, 0.25, "#c6b391", 1.0), (55, 120, 1.7, 4.8, 95, 0.25, "#c4b18f", 1.0), (118, 190, 1.7, 5.0, 130, 0.25, "#c6b391", 1.0),
                  (195, 262, 1.7, 5.2, 150, 0.25, "#c4b18f", 1.0), (268, 345, 1.6, 5.4, 170, 0.22, "#c6b391", 1.0), (0, 360, 7.0, 15.0, 210, 0.40, "#bda987", 0.25)],
        "sprawl": (7000.0, 0.85, (8, 20), 0.4), "palms": 0.0,
    },
    "beirut": {
        # Mount Lebanon behind the city, from the shore road to the snows.
        "hills": [(38, 172, 4.4, 12.0, 720, 0.30, "#7c7c5c", 0.45), (42, 160, 11.0, 24.0, 1750, 0.30, "#8b8672", 0.06), (55, 120, 21.0, 34.0, 2560, 0.25, "#b8b2a6", 0.0)],
        "water": [[(-6500, 40000), (-2600, 9000), (-2300, 5000), (-2900, 2300), (-3500, 900), (-3350, -650), (-2300, -900), (-1150, -860), (-780, -790), (60, -810),
                   (470, -970), (960, -1010), (1750, -1420), (2300, -1050), (3600, -1000), (5000, -1700), (8500, -5000), (11500, -9500), (15000, -22000), (17000, -40000),
                   (-40000, -40000), (-40000, 40000)]],
        "sprawl": (6500.0, 0.75, (14, 38), 0.5), "palms": 0.0,
    },
    "jeddah": {
        "hills": [(45, 140, 14.0, 27.0, 560, 0.45, "#8d7a66", 0.0)],
        "water": [[(-11000, -40000), (-7300, -14000), (-6900, -9000), (-4900, -6000), (-3500, -4300), (-3100, -2700), (-2450, -1750), (-2300, -500), (-2500, 700),
                   (-2500, 1800), (-2050, 3600), (-1600, 7000), (600, 14000), (4000, 40000), (-40000, 40000), (-40000, -40000)],
                  [(-1690, -1000), (-1290, -1100), (-1270, 300), (-1330, 1050), (-1640, 1050)]],
        "marks": [("jet", -4295, -3310)],
        "sprawl": (7000.0, 0.70, (10, 30), 0.35), "palms": 0.05,
    },
    "jeddah_hamra": {
        "hills": [(50, 145, 16.0, 29.0, 560, 0.45, "#8d7a66", 0.0)],
        "water": [[(-8500, -40000), (-4900, -9000), (-4400, -4500), (-2900, -2700), (-2400, -1000), (-2190, -760), (-2190, 2190), (-150, 2190), (-300, 3500), (100, 7000),
                   (900, 11500), (6500, 40000), (-40000, 40000), (-40000, -40000)]],
        "marks": [("jet", -1980, 1410)],
        "sprawl": (7000.0, 0.70, (12, 34), 0.35), "palms": 0.05,
    },
    "riyadh": {"hills": [(215, 330, 15.0, 27.0, 190, 0.35, "#b28e62", 0.0)], "sprawl": (8000.0, 0.72, (8, 22), 0.25), "palms": 0.12},
    "riyadh_olaya": {"like": "riyadh", "shift": (-3700, -8800), "sprawl": (8000.0, 0.75, (8, 26), 0.3)},
    "dubai": {
        "water": [[(-40000, 40000), (-26000, 26000), (-12000, 15000), (-6800, 8000), (-4200, 3500), (-2600, 600), (-2150, -900), (-1750, -1900), (-900, -2650), (600, -3700),
                   (3500, -5200), (8000, -8500), (16000, -15000), (40000, -34000), (40000, -40000), (-40000, -40000)]],
        "rivers": [(190, [(-830, -850), (-1250, -1300), (-1900, -1750)]), (420, [(1450, 720), (2500, 2300), (1700, 4600), (700, 6300)])],
        "sprawl": (7000.0, 0.62, (8, 26), 0.3), "palms": 0.08,
    },
    "deira": {"like": "dubai", "shift": (201, -939)},
    # (The modern districts' seas are the map's own: Tools/modern/coast.py.)
    "dubai_downtown": {"sprawl": (7000.0, 0.60, (8, 34), 0.8), "palms": 0.05},
    "dubai_marina": {"sprawl": (7000.0, 0.55, (8, 40), 0.8), "palms": 0.08},
    "doha_westbay": {"sprawl": (7000.0, 0.60, (7, 26), 0.6), "palms": 0.06},
    "riyadh_kafd": {"sprawl": (8000.0, 0.70, (8, 24), 0.35), "palms": 0.06},
    "capital_cbd": {"sprawl": (6000.0, 0.22, (12, 30), 0.2), "palms": 0.02},
    "abudhabi": {
        "water": [[(-40000, 40000), (-14000, 17000), (-6000, 6000), (-3900, 2850), (-2190, 1300), (-2190, -2190), (1500, -2190), (2500, -3800), (6000, -6500), (14000, -12000),
                   (40000, -30000), (40000, -40000), (-40000, -40000)]],
        "sprawl": (6000.0, 0.50, (12, 40), 0.5), "palms": 0.10,
    },
    "algiers": {
        "hills": [(196, 300, 1.5, 5.2, 250, 0.30, "#6f7a52", 0.75), (300, 338, 2.6, 7.5, 330, 0.30, "#66734c", 0.35), (170, 225, 5.0, 11.0, 170, 0.3, "#77805a", 0.5),
                  (140, 225, 32.0, 46.0, 1400, 0.4, "#7f8570", 0.0)],
        "water": [[(-40000, -9000), (-12000, -6500), (-6000, -5200), (-2500, -3300), (-800, -2350), (-560, -1500), (-160, -1010), (60, -970), (640, -400), (640, 40), (760, 1000),
                   (1700, 1230), (2250, 2200), (2900, 3600), (5000, 4600), (7300, 4850), (10000, 3200), (12500, -500), (14500, -3500), (24000, -2500), (40000, -3000),
                   (40000, -40000), (-40000, -40000)]],
        "sprawl": (7000.0, 0.72, (10, 30), 0.4), "palms": 0.0,
    },
    "tripoli": {
        "water": [[(-40000, -1500), (-12000, 1600), (-6000, 900), (-1750, -170), (-1040, -540), (-420, -1000), (60, -1000), (110, -640), (600, -420), (1150, -260), (1780, -560),
                   (2500, -700), (5000, -1200), (8500, -1950), (14000, -2500), (40000, -6000), (40000, -40000), (-40000, -40000)]],
        "sprawl": (6500.0, 0.68, (8, 24), 0.3), "palms": 0.12,
    },
    "khartoum": {
        # The Blue Nile past the district's north side, the White Nile coming up to meet it.
        "rivers": [(330, [(-1140, -1080), (-2100, -1000), (-3300, -1350), (-3500, -2300), (-2600, -5000), (-1500, -11000)]), (330, [(-200, -1180), (900, -1450), (2600, -1750), (5200, -1100), (9500, 900)]),
                   (900, [(-3400, -1500), (-3900, 500), (-4600, 4000), (-4300, 12000)])],
        "sprawl": (7500.0, 0.66, (4, 12), 0.15), "palms": 0.15,
    },
    "baghdad": {
        "rivers": [(230, [(-1430, -280), (-1900, -800), (-2500, -1700), (-1700, -2700), (-2500, -3900), (-1900, -6200), (-2900, -11000)]), (230, [(-1080, 5900), (-2100, 6500), (-1500, 8200), (300, 9500)])],
        "sprawl": (8000.0, 0.76, (6, 16), 0.25), "palms": 0.35,
    },
    "town": {"hills": [(200, 330, 5.0, 11.0, 150, 0.4, "#b28e62", 0.0), (20, 95, 9.0, 16.0, 90, 0.4, "#b59468", 0.0)]},
}


def land_of(name):
    row = dict(LANDS.get(name, {}))
    # A district made from today's map (Tools/modern): the sea round it, and the square it draws itself (`bounds`).
    places = os.path.join(HERE, "modern", "places", name)
    if os.path.exists(places + ".json"):
        with open(places + ".json", encoding="utf-8") as f:
            plan = json.load(f)
        (cx, cz), half = plan["centre"], plan.get("drawn", 1080.0)
        row["bounds"] = (cx - half, cz - half, cx + half, cz + half)
        if os.path.exists(places + "_far.json"):
            with open(places + "_far.json", encoding="utf-8") as f:
                far = json.load(f)
            row["water"], row["tall"] = [[tuple(p) for p in w] for w in far["water"]], far["tall"]
    if "like" in row:
        base = {**LANDS[row["like"]], **{k: v for k, v in row.items() if k not in ("like", "shift")}}
        dx, dz = row["shift"]
        base["water"] = [[(x + dx if abs(x) < FAR else x, z + dz if abs(z) < FAR else z) for x, z in w] for w in base.get("water", [])]
        base["rivers"] = [(w, [(x + dx, z + dz) for x, z in line]) for w, line in base.get("rivers", [])]
        base["marks"] = [(k, x + dx, z + dz) for k, x, z in base.get("marks", [])]
        # (Its hills' middle moves too: near enough by the bearing and distance of each one's own middle.)
        hills = []
        for a0, a1, d0, d1, *rest in base.get("hills", []):
            a, d = math.radians((a0 + a1) / 2.0), (d0 + d1) * 500.0
            x, z = math.sin(a) * d + dx, -math.cos(a) * d + dz
            now, k = math.hypot(x, z), math.degrees(math.atan2(x, -z))
            wide, deep = (a1 - a0) / 2.0 * min(1.6, d / max(now, 1.0)), (d1 - d0) / 2.0
            hills.append((k - wide, k + wide, max(1.9, now / 1000.0 - deep), now / 1000.0 + deep, *rest))
        base["hills"] = hills
        row = base
    return row


def banks(width, line):
    """A river's outline from the line of its middle."""
    left, right = [], []
    for i, (x, z) in enumerate(line):
        (ax, az), (bx, bz) = line[max(i - 1, 0)], line[min(i + 1, len(line) - 1)]
        long = math.hypot(bx - ax, bz - az)
        nx, nz = -(bz - az) / long * width / 2.0, (bx - ax) / long * width / 2.0
        left.append((x + nx, z + nz))
        right.append((x - nx, z - nz))
    return left + right[::-1]


def bend(line, times=3):
    """A drawn line made to wind as water does: its corners cut, and cut again."""
    for _ in range(times):
        out = [line[0]]
        for (ax, az), (bx, bz) in zip(line, line[1:]):
            out += [(ax * 0.75 + bx * 0.25, az * 0.75 + bz * 0.25), (ax * 0.25 + bx * 0.75, az * 0.25 + bz * 0.75)]
        line = out + [line[-1]]
    return line


WET = 25.0


def known_water(name):
    """The squares under the map's own water, and half the district's size."""
    export = os.path.join(os.path.dirname(HERE), "Import", "Cities", name)
    wet = set()
    with open(os.path.join(export, "city.json"), encoding="utf-8") as f:
        city = json.load(f)
    kinds = {i for i, m in enumerate(city["materials"]) if m["kind"] == "city_water"}
    with open(os.path.join(export, "city.bin"), "rb") as f:
        for m in city["meshes"]:
            for s in m["sections"]:
                if s["material"] not in kinds:
                    continue
                f.seek(s["at"])
                v, i = array.array("f"), array.array("i")
                v.frombytes(f.read(12 * s["vertices"]))
                f.seek(s["at"] + 44 * s["vertices"])
                i.frombytes(f.read(4 * s["indices"]))
                ox, _, oz = m["origin"]
                for t in range(0, len(i), 3):
                    p = [(v[3 * k] + ox, v[3 * k + 2] + oz) for k in i[t:t + 3]]
                    for row in range(int(min(q[1] for q in p) // WET), int(max(q[1] for q in p) // WET) + 1):
                        z = (row + 0.5) * WET
                        cut = [a[0] + (z - a[1]) * (b[0] - a[0]) / (b[1] - a[1]) for a, b in ((p[0], p[1]), (p[1], p[2]), (p[2], p[0])) if (a[1] > z) != (b[1] > z)]
                        if len(cut) == 2:
                            wet.update((col, row) for col in range(int(min(cut) // WET), int(max(cut) // WET) + 1))
    return wet, (city["size"][0] / 2.0, city["size"][1] / 2.0)


def smooth(x):
    x = min(max(x, 0.0), 1.0)
    return x * x * (3.0 - 2.0 * x)


class Noise:
    def __init__(self, seed):
        r = random.Random(seed)
        self.t = [r.random() for _ in range(4096)]

    def at(self, x, z):
        i, j = math.floor(x), math.floor(z)
        u, v = smooth(x - i), smooth(z - j)
        h = lambda a, b: self.t[(a * 1619 + b * 31337) & 4095]   # noqa: E731
        return (h(i, j) * (1 - u) + h(i + 1, j) * u) * (1 - v) + (h(i, j + 1) * (1 - u) + h(i + 1, j + 1) * u) * v

    def ridges(self, x, z, octaves=5):
        out, high, of = 0.0, 1.0, 0.0
        for k in range(octaves):
            out += high * (1.0 - abs(2.0 * self.at(x + 17.3 * k, z - 9.1 * k) - 1.0))
            of += high
            x, z, high = x * 2.03, z * 2.03, high * 0.5
        return out / of


def inside(poly, x, z):
    hit, j = False, len(poly) - 1
    for i in range(len(poly)):
        (ax, az), (bx, bz) = poly[i], poly[j]
        if (az > z) != (bz > z) and x < (bx - ax) * (z - az) / (bz - az) + ax:
            hit = not hit
        j = i
    return hit


def within(sides, x, z):
    """`inside`, by the outline's sides."""
    hit = False
    for (bx, bz), (ax, az) in sides:
        if (az > z) != (bz > z) and x < (bx - ax) * (z - az) / (bz - az) + ax:
            hit = not hit
    return hit


class Shape:
    """One surface being made: its corners, and each triangle wound the way the map's own are."""

    def __init__(self):
        self.v, self.n, self.uv, self.c, self.i = array.array("f"), array.array("f"), array.array("f"), array.array("B"), array.array("i")

    def add(self, points, normal, uvs, colour, alpha=255):
        first = len(self.v) // 3
        for k, p in enumerate(points):
            self.v.extend(p)
            self.n.extend(normal[k] if isinstance(normal, list) else normal)
            self.uv.extend(uvs[k])
            self.c.extend(colour)
            self.c.append(alpha[k] if isinstance(alpha, list) else alpha)
        a, b, c = points[0], points[1], points[2]
        e, f = [b[k] - a[k] for k in range(3)], [c[k] - a[k] for k in range(3)]
        cross = (e[1] * f[2] - e[2] * f[1], e[2] * f[0] - e[0] * f[2], e[0] * f[1] - e[1] * f[0])
        n = normal[0] if isinstance(normal, list) else normal
        turned = sum(cross[k] * n[k] for k in range(3)) > 0.0
        for k in range(1, len(points) - 1):
            self.i.extend((first, first + k + 1, first + k) if turned else (first, first + k, first + k + 1))


def paint(hex_colour, k=0.85):
    """The skyline's colours are plain light in the vertices, not sRGB (WowFar.ush, WowFarHouse)."""
    return [min(255, int(255 * k * v + 0.5)) for v in city_looks.linear(hex_colour)[:3]]


BAY, STOREY = 4.0, 3.4


def prism(shape, poly, y0, y1, colour, windows=True):
    """A building: walls with their windows' places, a flat roof."""
    area = sum(poly[i][0] * poly[(i + 1) % len(poly)][1] - poly[(i + 1) % len(poly)][0] * poly[i][1] for i in range(len(poly)))
    if abs(area) < 8.0:
        return
    way = 1.0 if area > 0 else -1.0
    for i in range(len(poly)):
        (ax, az), (bx, bz) = poly[i], poly[(i + 1) % len(poly)]
        long = math.hypot(bx - ax, bz - az)
        if long < 0.5:
            continue
        n = ((bz - az) / long * way, 0.0, -(bx - ax) / long * way)
        u = max(1.0, round(long / BAY)) if windows else 0.0
        top, low = ((y1 - y0) / STOREY, 0.0) if windows else (0.0, 0.0)
        shape.add([(ax, y0, az), (bx, y0, bz), (bx, y1, bz), (ax, y1, az)], n, [(0, low), (u, low), (u, top), (0, top)], colour)
    if len(poly) <= 4 or all((poly[(i + 1) % len(poly)][0] - poly[i][0]) * (poly[(i + 2) % len(poly)][1] - poly[(i + 1) % len(poly)][1])
                             - (poly[(i + 1) % len(poly)][1] - poly[i][1]) * (poly[(i + 2) % len(poly)][0] - poly[(i + 1) % len(poly)][0]) >= -1e-3 for i in range(len(poly))) or way < 0:
        shape.add([(x, y1, z) for x, z in poly], (0.0, 1.0, 0.0), [(0.0, 0.0)] * len(poly), colour)
    else:
        cx, cz = sum(p[0] for p in poly) / len(poly), sum(p[1] for p in poly) / len(poly)
        for i in range(len(poly)):
            a, b = poly[i], poly[(i + 1) % len(poly)]
            shape.add([(cx, y1, cz), (a[0], y1, a[1]), (b[0], y1, b[1])], (0.0, 1.0, 0.0), [(0.0, 0.0)] * 3, colour)


def ring(x, z, r, sides, turn=0.0):
    return [(x + r * math.cos(turn + 2 * math.pi * k / sides), z + r * math.sin(turn + 2 * math.pi * k / sides)) for k in range(sides)]


def lathe(shape, x, z, profile, sides, colour):
    """A round thing from [(radius, height)], foot to top."""
    for (r0, y0), (r1, y1) in zip(profile, profile[1:]):
        slope = math.atan2(r0 - r1, max(y1 - y0, 0.01))
        for k in range(sides):
            a, b = 2 * math.pi * k / sides, 2 * math.pi * (k + 1) / sides
            n = [(math.cos(t) * math.cos(slope), math.sin(slope), math.sin(t) * math.cos(slope)) for t in (a, b, b, a)]
            p = [(x + r0 * math.cos(a), y0, z + r0 * math.sin(a)), (x + r0 * math.cos(b), y0, z + r0 * math.sin(b)),
                 (x + r1 * math.cos(b), y1, z + r1 * math.sin(b)), (x + r1 * math.cos(a), y1, z + r1 * math.sin(a))]
            if r1 < 0.05:
                p, n = p[:3], n[:3]
            elif r0 < 0.05:
                p, n = [p[0], p[2], p[3]], [n[0], n[2], n[3]]
            shape.add(p, n, [(0.0, 0.0)] * len(p), colour)


def citadel(shape, x, z, y):
    """Cairo's, on its spur: the long walls with their round towers, and the great mosque's dome, half
    domes and two thin minarets against the sky."""
    stone, pale = paint("#b89a6c"), paint("#c9b48c")
    outline = [(-260, -90), (-150, -210), (40, -230), (190, -150), (300, -40), (260, 120), (90, 190), (-120, 160), (-280, 60)]
    prism(shape, [(x + a, z + b) for a, b in outline], y - 45, y + 16, stone, False)
    for a, b in outline:
        lathe(shape, x + a, z + b, [(12, y - 45), (11.5, y + 21), (0, y + 21.2)], 12, stone)
    y += 16
    for a, b, w, d, h in ((60, 90, 70, 34, 9), (-120, 40, 60, 40, 8), (130, -60, 80, 36, 10), (20, -150, 90, 24, 8)):
        prism(shape, [(x + a - w / 2, z + b - d / 2), (x + a + w / 2, z + b - d / 2), (x + a + w / 2, z + b + d / 2), (x + a - w / 2, z + b + d / 2)], y, y + h, pale)
    mx, mz = x - 40, z - 20
    prism(shape, [(mx - 27, mz - 27), (mx + 27, mz - 27), (mx + 27, mz + 27), (mx - 27, mz + 27)], y, y + 23, pale, False)
    prism(shape, [(mx - 27, mz + 27), (mx + 27, mz + 27), (mx + 27, mz + 80), (mx - 27, mz + 80)], y, y + 11, pale, False)
    lead = paint("#8d9490")
    dome = lambda r, foot: [(r * math.cos(t), foot + r * 0.98 * math.sin(t)) for t in [k * math.pi / 14 for k in range(7)]] + [(0, foot + r * 1.0)]   # noqa: E731
    lathe(shape, mx, mz, [(11.5, y + 23), (11.5, y + 36)], 20, pale)
    lathe(shape, mx, mz, dome(11.5, y + 36), 20, lead)
    for a, b in ((-15, 0), (15, 0), (0, -15), (0, 15)):
        lathe(shape, mx + a, mz + b, dome(9.5, y + 23), 14, lead)
    for a, b in ((-20, -20), (20, -20), (-20, 20), (20, 20)):
        lathe(shape, mx + a, mz + b, dome(4.5, y + 25), 10, lead)
    for a in (-24, 24):
        lathe(shape, mx + a, mz + 25, [(2.6, y), (2.3, y + 42), (3.4, y + 43), (3.4, y + 44.5), (1.9, y + 45), (1.7, y + 62), (2.6, y + 63), (2.6, y + 64), (1.4, y + 64.5), (1.3, y + 70), (0, y + 84)], 10, pale)


def pyramids(shape, x, z, y):
    sand = paint("#c0a273")
    for a, b, half, tall in ((0, 0, 115, 139), (-330, 420, 107, 136), (-640, 830, 52, 62)):
        px, pz, foot = x + a, z + b, y - 4
        c = [(px - half, foot, pz - half), (px + half, foot, pz - half), (px + half, foot, pz + half), (px - half, foot, pz + half)]
        for k in range(4):
            p, q = c[k], c[(k + 1) % 4]
            mx, mz = (p[0] + q[0]) / 2 - px, (p[2] + q[2]) / 2 - pz
            m = math.hypot(math.hypot(mx, mz) * 1.0, half * half / tall)
            shape.add([p, q, (px, foot + tall, pz)], (mx / m, (half * half / tall) / m, mz / m), [(0.0, 0.0)] * 3, sand)


def jet(shape, x, z):
    """Jeddah's fountain: water thrown 260 m up out of the sea, blown out and falling at its top."""
    for turn in (0.0, math.pi / 3, 2 * math.pi / 3):
        c, s, w = math.cos(turn), math.sin(turn), 36.0
        shape.add([(x - c * w, 0, z - s * w), (x + c * w, 0, z + s * w), (x + c * w, 268, z + s * w), (x - c * w, 268, z - s * w)], (-s, 0.0, c), [(0, 1), (1, 1), (1, 0), (0, 0)], [255, 255, 255])


def make(name):
    land, looks = land_of(name), city_looks.row(name)["horizon"]
    rng, noise = random.Random("horizon " + name), Noise("land " + name)
    shapes = {}                      # [material, sector]

    def of(material, x, z):
        return shapes.setdefault((material, int((math.atan2(z, x) / (2 * math.pi) % 1.0) * SECTORS) % SECTORS), Shape())

    water = land.get("water", []) + [banks(w, bend(line)) for w, line in land.get("rivers", [])]
    lies, (sx, sz) = known_water(name)
    wet = lambda x, z: (math.floor(x / WET), math.floor(z / WET)) in lies or any(inside(w, x, z) for w in water)       # noqa: E731
    hills = land.get("hills", [])

    def height(h, x, z):
        a0, a1, d0, d1, top, rough = h[:6]
        d = (math.hypot(x, z) / 1000.0 - d0) / (d1 - d0)
        if d <= 0.0 or d >= 1.25:
            return 0.0
        whole = a1 - a0 >= 360
        a = ((math.degrees(math.atan2(x, -z)) - a0) % 360.0) / (a1 - a0)
        if a >= 1.0 and not whole:
            return 0.0
        side = 1.0 if whole else smooth(a / 0.22) * smooth((1.0 - a) / 0.22)
        size = (d1 - d0) * 420.0
        broken = noise.ridges(x / size + a0, z / size + top)
        long = noise.at(x / (size * 3.1) + 3.0, z / (size * 3.1) + 7.0)
        return top * side * smooth(d / 0.62) * (1.0 - 0.35 * smooth((d - 0.70) / 0.5)) * (1.0 - rough + rough * 2.0 * (0.65 * broken + 0.35 * long))

    ground = lambda x, z: max([height(h, x, z) for h in hills] or [0.0])       # noqa: E731

    # ---- Hills: each a fan of facets, their corners' normals from the slope.
    for h in hills:
        a0, a1, d0, d1, top, rough, colour, built = h
        steps, rows = max(24, int((a1 - a0) / (0.55 if d0 < 9 else 0.4))), 26
        c = [min(255, int(255 * v + 0.5)) for v in city_looks.linear(colour)[:3]]
        grid = []
        for i in range(steps + 1):
            line, a = [], math.radians(a0 + (a1 - a0) * i / steps)
            for j in range(rows + 1):
                d = (d0 + (d1 - d0) * 1.2 * (j / rows) ** 1.15) * 1000.0
                x, z = math.sin(a) * d, -math.cos(a) * d
                y = height(h, x, z) - 6.0
                e = d * 0.004
                dx, dz = (height(h, x + e, z) - y - 6.0) / e, (height(h, x, z + e) - y - 6.0) / e
                m = math.sqrt(dx * dx + dz * dz + 1.0)
                # (How much stands on it here: its lower part most, where it is not too steep.)
                town = built * (1.0 - smooth((y / top - 0.35) / 0.4) if built < 0.99 else 1.0) * (1.0 - smooth((math.hypot(dx, dz) - 0.45) / 0.35))
                line.append(((x, y, z), (-dx / m, 1.0 / m, -dz / m), (x / 1000.0, z / 1000.0), int(255 * min(max(town, 0.0), 1.0))))
            grid.append(line)
        for i in range(steps):
            for j in range(rows):
                q = [grid[i][j], grid[i + 1][j], grid[i + 1][j + 1], grid[i][j + 1]]
                if max(k[0][1] for k in q) < -5.0:
                    continue
                of(HILL, q[0][0][0], q[0][0][2]).add([k[0] for k in q], [k[1] for k in q], [k[2] for k in q], c, [k[3] for k in q])

    # ---- Water: its outline cut into squares, small ones near.
    own = land.get("bounds", (-sx, -sz, sx, sz))
    for w in water:
        x0, x1, z0, z1 = min(p[0] for p in w), max(p[0] for p in w), min(p[1] for p in w), max(p[1] for p in w)
        # (Each square is handed only the sides that pass its rows: no other can change what lies in it.)
        stack = [(x0, z0, max(x1 - x0, z1 - z0), list(zip(w, w[1:] + w[:1])))]
        while stack:
            x, z, size, sides = stack.pop()
            sides = [q for q in sides if min(q[0][1], q[1][1]) <= z + size + 1 and max(q[0][1], q[1][1]) >= z - 1]
            if lies and x >= own[0] and x + size <= own[2] and z >= own[1] and z + size <= own[3]:
                continue                    # (the district's own ground and water)
            if "bounds" in land and size > 28.0 and x < own[2] - 1 and x + size > own[0] + 1 and z < own[3] - 1 and z + size > own[1] + 1:
                # (Partly in it: a district of today has its water lower than this one, which would hide it.)
                for i in range(2):
                    for j in range(2):
                        stack.append((x + size / 2 * i, z + size / 2 * j, size / 2, sides))
                continue
            if "bounds" in land and own[0] < x + size / 2 < own[2] and own[1] < z + size / 2 < own[3]:
                continue
            near = max(0.0, math.hypot(max(abs(x + size / 2) - size / 2, 0), max(abs(z + size / 2) - size / 2, 0)))
            probe = [within(sides, x + size * i / 6.0, z + size * j / 6.0) for i in range(7) for j in range(7)]
            crossed = any(x - 1 < p[0] < x + size + 1 and z - 1 < p[1] < z + size + 1 for q in sides for p in q)
            fine = 28.0 if near < 6000 else 90.0
            if all(probe) and not crossed:
                n = max(1, int(size / 2500.0))
                for i in range(n):
                    for j in range(n):
                        a, b, s = x + size * i / n, z + size * j / n, size / n
                        of(SEA, a + s / 2, b + s / 2).add([(a, 0.22, b), (a + s, 0.22, b), (a + s, 0.22, b + s), (a, 0.22, b + s)], (0.0, 1.0, 0.0), [(0.0, 0.0)] * 4, [255, 255, 255])
            elif size > fine and (any(probe) or crossed or size > 700.0):
                for i in range(2):
                    for j in range(2):
                        stack.append((x + size / 2 * i, z + size / 2 * j, size / 2, sides))
            elif within(sides, x + size / 2, z + size / 2):
                of(SEA, x + size / 2, z + size / 2).add([(x, 0.22, z), (x + size, 0.22, z), (x + size, 0.22, z + size), (x, 0.22, z + size)], (0.0, 1.0, 0.0), [(0.0, 0.0)] * 4, [255, 255, 255])

    # ---- The towers, where they stand.
    path = os.path.join(REPO, "data", "maps", name + "_skyline.json")
    known = json.load(open(path, encoding="utf-8")) if os.path.exists(path) else None
    colours = [paint(c) for c in looks.get("colours", ["#c9b99c", "#b9a98c", "#d6cbb2"])]
    towers = 0
    for t in known["tall"] if known else land.get("tall", []):
        poly = t["poly"]
        x, z = sum(p[0] for p in poly) / len(poly), sum(p[1] for p in poly) / len(poly)
        d = math.hypot(x, z)
        if known and d < NEAR or t["height"] < 0.006 * d:
            continue
        if len(poly) > 10:
            poly = poly[::max(1, len(poly) // 10)]
        glass = t["height"] > 90 and rng.random() < 0.6
        c = paint(rng.choice(["#8fa0a8", "#7f929c", "#9aa6a8", "#a3a49c"])) if glass else rng.choice(colours)
        y = ground(x, z)
        prism(of(BUILT, x, z), poly, y + t["min"], y + t["height"], [min(255, int(v * (0.9 + 0.2 * rng.random()))) for v in c])
        towers += 1

    # ---- The outer districts: blocks along streets that turn from quarter to quarter.
    blocks = 0
    if "sprawl" in land:
        reach, built, (low, high), odd = land["sprawl"]
        bounds = (known["origin"][0], known["origin"][1], known["origin"][0] + known["cols"] * known["cell"], known["origin"][1] + known["rows"] * known["cell"]) if known else land.get("bounds", (-2000, -2000, 2000, 2000))
        pitch = 78.0
        n = int(reach / pitch)
        for i in range(-n, n + 1):
            for j in range(-n, n + 1):
                x, z = i * pitch, j * pitch
                d = math.hypot(x, z)
                if d > reach or (bounds[0] - 30 < x < bounds[2] + 30 and bounds[1] - 30 < z < bounds[3] + 30):
                    continue
                share = built * (1.0 - 0.75 * smooth((d - reach * 0.55) / (reach * 0.45))) * (0.45 + 1.1 * smooth((noise.at(x / 900.0, z / 900.0) - 0.22) / 0.4))
                # (A wide road between quarters.)
                if abs((x / 1300.0 + 0.2 * noise.at(z / 2000.0, 3.0)) % 1.0 - 0.5) < 0.022 or abs((z / 1100.0 + 0.2 * noise.at(x / 2000.0, 9.0)) % 1.0 - 0.5) < 0.026:
                    continue
                if rng.random() > share or wet(x, z) or wet(x + 40, z + 40) or wet(x - 40, z - 40):
                    continue
                turn = math.pi * 0.5 * noise.at(x / 1500.0 + 40.0, z / 1500.0 + 40.0)
                y = ground(x, z)
                if y > 0 and max(abs(ground(x + 30, z) - y), abs(ground(x, z + 30) - y)) > 14.0:
                    continue
                for _ in range(2 if rng.random() < 0.55 else 1):
                    w, l = rng.uniform(15, 34), rng.uniform(18, 58)
                    hx, hz = x + rng.uniform(-20, 20), z + rng.uniform(-20, 20)
                    k = rng.random()
                    tall = low + (high - low) * k * k + (rng.uniform(8, 26) * odd if rng.random() < 0.08 else 0.0)
                    co, si = math.cos(turn), math.sin(turn)
                    poly = [(hx + a * co - b * si, hz + a * si + b * co) for a, b in ((-w / 2, -l / 2), (w / 2, -l / 2), (w / 2, l / 2), (-w / 2, l / 2))]
                    c = rng.choice(colours)
                    tone = 0.80 + 0.32 * rng.random()
                    prism(of(BUILT, x, z), poly, y - 6.0, y + tall, [min(255, int(v * tone)) for v in c])
                    blocks += 1

    for kind, x, z in land.get("marks", []):
        y = ground(x, z)
        if kind == "citadel":
            citadel(of(BUILT, x, z), x, z, max(y - 8.0, 40.0))
        elif kind == "pyramids":
            pyramids(of(BUILT, x, z), x, z, y)
        else:
            jet(of(PLUME, x, z), x, z)

    os.makedirs(OUT, exist_ok=True)
    meshes, at = [], 0
    with open(os.path.join(OUT, name + "_horizon.bin"), "wb") as f:
        for (material, sector), s in sorted(shapes.items()):
            count = len(s.v) // 3
            if not count:
                continue
            blank = array.array("f", bytes(8 * count))
            for part in (s.v, s.n, s.uv, blank, s.c, s.i):
                part.tofile(f)
            meshes.append({"name": "SM_Far_%s_%d_%d" % (name, material, sector), "sections": [{"material": material, "at": at, "vertices": count, "indices": len(s.i)}]})
            at += count * (12 + 12 + 8 + 8 + 4) + 4 * len(s.i)
    with open(os.path.join(OUT, name + "_horizon.json"), "w", encoding="utf-8") as f:
        json.dump({"meshes": meshes}, f)
    print("%s: %d meshes, %d towers, %d blocks, %.1f MB" % (name, len(meshes), towers, blocks, at / 1e6))


if __name__ == "__main__":
    for one in sys.argv[1:] or ["riyadh"]:
        for each in sorted(LANDS) if one == "all" else [one]:
            make(each)
