#!/usr/bin/env python3
"""Builds a city district map file from open map data:

    python3 -I tools/maps/import_city.py <city> <osm.json> <buildings.csv.gz> <out.json> [relations.json]

<city> is one of CITIES below (its real name, the district and its bounds). The sources are:
  * OpenStreetMap (an Overpass export with `out tags geom`): streets with their names, named
    and tagged buildings, mosques, forts, gates, city walls, water. (c) OpenStreetMap
    contributors, ODbL 1.0.
  * Microsoft Global ML Building Footprints (one quadkey tile, csv.gz of GeoJSON lines):
    the footprints OSM does not have. ODbL 1.0.
A footprint is dropped when its centre lies inside an OSM building (OSM is kept: it has tags).

Output (JSON, metres, X east and Z south of the district centre, as Godot's -Z is north):
  {"city", "city_ar", "district", "district_ar", "style", "size": [w, d],
   "buildings": [{"poly": [[x, z], ...], "levels": n, "height": m, "kind", "name", "name_ar",
                  "src": "osm" | "ms"}],
   "streets": [{"pts": [[x, z], ...], "width": m, "kind", "name", "name_ar"}],
   "walls": [{"pts": ..., "height": m}], "gates": [{"at": [x, z], "name", "name_ar"}],
   "water": [{"poly": ...}],
   "grounds": [{"poly": [[x, z], ...], "kind": "grass" | "gravel" | "rock"}], "credits": [...]}
Building kinds: house, mosque, fort, commercial, tower, public. Heights come from OSM
(height, building:levels), else the footprint's estimate, else the district's style.
"""
import gzip
import hashlib
import json
import math
import re
import sys

CITIES = {
    "riyadh": {"city": "Riyadh", "city_ar": "الرياض", "district": "Al-Dirah", "district_ar": "الديرة",
               "bbox": (24.6270, 46.7080, 24.6345, 46.7170), "style": "najdi", "levels": 2},
    "cairo": {"city": "Cairo", "city_ar": "القاهرة", "district": "Al-Muizz Street", "district_ar": "شارع المعز",
              "bbox": (30.0440, 31.2565, 30.0545, 31.2665), "style": "cairene", "levels": 4},
    "damascus": {"city": "Damascus", "city_ar": "دمشق", "district": "Old City", "district_ar": "دمشق القديمة",
                 # The whole walled Old City (2 km by 1.2 km, Dec 12, was its western third): Bab
                 # al-Jabiya to Bab Sharqi, the Citadel to Bab Tuma; the fighting round the souks.
                 "bbox": (33.5055, 36.2970, 33.5160, 36.3185), "style": "damascene", "levels": 2,
                 "focus": (33.5108, 36.3060)},
    "dubai": {"city": "Dubai", "city_ar": "دبي", "district": "Al Fahidi", "district_ar": "الفهيدي",
              "bbox": (25.2610, 55.2950, 25.2660, 55.3020), "style": "gulf", "levels": 2},
    "abudhabi": {"city": "Abu Dhabi", "city_ar": "أبوظبي", "district": "Qasr Al Hosn", "district_ar": "قصر الحصن",
                 "bbox": (24.4790, 54.3500, 24.4860, 54.3600), "style": "gulf_modern", "levels": 6},
    # Historic Jeddah: from the owner's own Geofabrik extract (tools/maps/pbf_extract.py), its
    # OpenStreetMap buildings only (no footprint tile downloaded); tall coral-stone houses with
    # wooden rawasheen bays ("hijazi").
    "jeddah": {"city": "Jeddah", "city_ar": "جدة", "district": "Al-Balad", "district_ar": "البلد",
               "bbox": (21.4815, 39.1825, 21.4895, 39.1915), "style": "hijazi", "levels": 4},
    # The owner's downloads (openstreetmap.org exports, 2026-10-28), the modern districts beside
    # the old ones: Riyadh's Al-Olaya towers, Jeddah's Al-Hamra, Downtown Cairo (Wust El-Balad's
    # six-to-eight-floor blocks). OpenStreetMap buildings only.
    "riyadh_olaya": {"city": "Riyadh", "city_ar": "الرياض", "district": "Al-Olaya", "district_ar": "العليا",
                     "bbox": (24.7060, 46.6700, 24.7150, 46.6810), "style": "gulf_modern", "levels": 5, "strict_names": True},
    "jeddah_hamra": {"city": "Jeddah", "city_ar": "جدة", "district": "Al-Hamra", "district_ar": "الحمراء",
                     "bbox": (21.5232, 39.1576, 21.5332, 39.1676), "style": "gulf_modern", "levels": 4, "strict_names": True},
    "cairo_downtown": {"city": "Cairo", "city_ar": "القاهرة", "district": "Downtown", "district_ar": "وسط البلد",
                       "bbox": (30.0410, 31.2300, 30.0500, 31.2420), "style": "cairene", "levels": 7, "strict_names": True},
    # Amman's Al-Balad (2026-10-29, chosen by me from the owner's Jordan extract): the old souqs
    # between the Roman theatre and the hills, limestone houses stepping up the slopes (the
    # Levant's stone, as Damascus's).
    "amman": {"city": "Amman", "city_ar": "عمّان", "district": "Al-Balad", "district_ar": "وسط البلد",
              # (2 km by 1.45 km, Dec 12, was 1 km by 0.9: Al-Balad from the Jordan Museum to past
              # the Roman Theater, and up to the Citadel; the fighting stays in the old centre.)
              "bbox": (31.9450, 35.9250, 31.9580, 35.9460), "style": "damascene", "levels": 3, "strict_names": True,
              "focus": (31.9520, 35.9355)},
    # Deira, Dubai (2026-10-29, from the owner's GCC extract): the gold and spice souqs by the
    # creek, close lanes of two- and three-floor Gulf shops and houses. (Kuwait's Al-Mubarakiya was
    # tried first: 164 buildings only, with the seat of government and a court in it; not kept.)
    "deira": {"city": "Dubai", "city_ar": "دبي", "district": "Deira", "district_ar": "ديرة",
              "bbox": (25.2680, 55.2950, 25.2760, 55.3060), "style": "gulf", "levels": 3, "strict_names": True},
    # Old Baghdad (2026-11-06, from the owner's Iraq extract): Al-Rusafa's Al-Mutanabbi and Al-Rasheed
    # streets, Al-Shorja's souq and Al-Qishla by the Tigris, the river and the first of Al-Karkh across
    # it; yellow brick houses with shanasheel, the wooden bays of their upper floors ("baghdadi").
    "baghdad": {"city": "Baghdad", "city_ar": "بغداد", "district": "Al-Mutanabbi", "district_ar": "المتنبي",
                "bbox": (33.3324, 44.3783, 33.3504, 44.3998), "style": "baghdadi", "levels": 2, "strict_names": True,
                # (2 km a side since 2026-12-12, the owner: the cities big; was 33.3370-33.3450, 44.3840-44.3950.)
                # (The fighting round Al-Mutanabbi Street and Al-Qishla, not the densest square, which
                # left both at its edge.)
                "focus": (33.3414, 44.3890),
                # (Its own fighting area, metres each way: the 2 km city plays bigger than 4 v 4's.)
                "play_half": 300,
                # (Its houses' floors and walls varied where the data gives none: vary_levels.)
                "vary": "baghdad"},
    # Tripoli's old city (Libya), from the owner's own extract: the walled medina between the Red
    # Castle (As-Saraya Al-Hamra) and the harbour, the Arch of Marcus Aurelius, the Qaramanli and
    # Gurgi mosques, the clock tower's square, Souq Al-Mushir; whitewashed houses with green and
    # blue doors and shutters ("maghrebi").
    "tripoli": {"city": "Tripoli", "city_ar": "طرابلس", "district": "Old City", "district_ar": "المدينة القديمة",
                "bbox": (32.8840, 13.1650, 32.9020, 13.1870), "style": "maghrebi", "levels": 2, "strict_names": True,
                # (2 km a side since 2026-12-12, the owner: the cities big; was 32.8930-32.9010,
                # 13.1740-13.1840. Now the whole medina, Martyrs' Square, the Italian quarter's
                # arcaded avenues south of it and the harbour.)
                # (The clock tower's square and Souq Al-Mushir, inside the walls by the castle.)
                # (Since 2026-12-12 the middle of the medina, the fighting area all of it with the castle; was
                # 32.8966, 13.1788, its east half. Moved 2026-12-12 to halfway between the Arch of
                # Marcus Aurelius and the Red Castle, both 80 m and more inside the fighting area.)
                "focus": (32.8981, 13.1781), "play_half": 300, "wall_gaps": True,
                # (The medina, as a circle round its middle (lat, lon, metres), and the floors of the
                # Italian quarter's blocks outside it: vary_maghrebi.)
                "vary": "maghrebi", "medina": (32.8981, 13.1781, 430.0), "city_levels": (3, 5),
                # (Its lanes are drawn as lines between houses drawn to their walls: see clear_lanes.)
                "clear_lanes": 1.4},
    # The Casbah of Algiers, from the owner's own extract: the lower Casbah round the Ketchaoua
    # Mosque, Dar Ahmed Pacha and Dar Es-Souff, up to Sidi Ramadan, down to Martyrs' Square and
    # the harbour; white houses on lanes of steps (the ground here is flat), their roof terraces
    # reached from inside (two floors: a taller open house has no flight to its roof yet).
    "algiers": {"city": "Algiers", "city_ar": "الجزائر", "district": "Casbah", "district_ar": "القصبة",
                "bbox": (36.7760, 3.0450, 36.7940, 3.0680), "style": "maghrebi", "levels": 2, "strict_names": True,
                # (2 km a side since 2026-12-12; was 36.7820-36.7900, 3.0560-3.0660. Now the whole
                # Casbah up the hill, Bab El Oued's French blocks to the north-west, the lower town's
                # boulevards and the harbour.)
                # (Since 2026-12-12 the Casbah's middle, upper and lower Casbah both in the fighting area; was
                # 36.7860, 3.0608, by the harbour's ramps; 50 m east since, Martyrs' Square 50 m inside.)
                "focus": (36.7856, 3.0596), "clear_lanes": 1.4, "play_half": 300, "compound_outline": 1500.0, "wall_gaps": True,
                # (Its white houses three floors over the lanes; the French blocks round it five to seven.)
                "vary": "maghrebi", "medina": (36.7853, 3.0592, 380.0), "medina_levels": (2, 4), "city_levels": (5, 7),
                # (The way to Mecca from here; the style's own is Tripoli's.)
                "qibla": 105.0},
    # Beirut's centre, from the owner's own extract: Nejmeh Square and its clock tower, the Grand
    # Serail's hill, Martyrs' Square, the Roman baths, the souks; limestone blocks of four floors
    # on arcaded streets (drawn in Damascus's stone).
    "beirut": {"city": "Beirut", "city_ar": "بيروت", "district": "Downtown", "district_ar": "وسط البلد",
               # (2 km by 1.4 km, Dec 12, was 1 km by 0.9: Zokak el-Blat to Gemmayzeh and Saifi.)
               "bbox": (33.8905, 35.4960, 33.9035, 35.5180), "style": "damascene", "levels": 4, "strict_names": True,
               "focus": (33.8966, 35.5046), "qibla": 164.0},
    # Khartoum's centre, from the owner's own extract: the grid of the Arab Souq south of the
    # Blue Nile, the Great Mosque's square, arcaded blocks of two to four floors (drawn in Cairo's
    # plaster over brick, the Nile valley's).
    "khartoum": {"city": "Khartoum", "city_ar": "الخرطوم", "district": "Arab Souq", "district_ar": "السوق العربي",
                 "bbox": (15.5980, 32.5260, 15.6060, 32.5360), "style": "cairene", "levels": 3, "strict_names": True,
                 "qibla": 49.0},
}

# Mosques the map data names without saying they are mosques (a point tagged only as an
# attraction): Jeddah's Al-Shafi'i Mosque, one of its oldest. Never a place to fight in.
# Mosques whose building OSM gives as something else: the Al-Shafi'i Mosque (Cairo), the Mamluk
# zawiya of Ibn 'Arraq (Beirut, a small mosque: mapped as a house, it was an open house to fight in).
KNOWN_MOSQUES = {"Al-Shafi’i", "Al-Shafi'i", "مسجد الشافعي", "Zawiyat Ibn 'Arraq", "زاوية ابن عراق"}

STREET_WIDTH = {"motorway": 18.0, "trunk": 16.0, "primary": 14.0, "primary_link": 8.0, "secondary": 12.0,
                "secondary_link": 7.0, "tertiary": 10.0, "tertiary_link": 6.0, "residential": 7.0,
                "unclassified": 7.0, "living_street": 5.0, "service": 5.0, "pedestrian": 6.0, "footway": 3.0,
                "path": 2.5, "steps": 3.0, "track": 4.0, "cycleway": 2.5}
LEVEL_H = 3.4
# (m2) A building this big with others inside it is a compound's outline (see main).
COMPOUND_OUTLINE = 20000.0


def ground_kind(tags):
    """What a mapped area of open ground is underfoot (RoadGrid): "grass" (parks, gardens, lawns, scrub),
    "rock" (bare rock, scree, quarries), "gravel" (unpaved parking and yards), or "" (not one)."""
    if tags.get("leisure") in ("park", "garden", "pitch", "playground", "nature_reserve", "golf_course") \
            or tags.get("landuse") in ("grass", "meadow", "village_green", "recreation_ground", "forest", "orchard", "flowerbed") \
            or tags.get("natural") in ("grassland", "scrub", "heath", "wood", "tree_row"):
        return "grass"
    if tags.get("natural") in ("bare_rock", "scree", "rock", "shingle") or tags.get("landuse") == "quarry":
        return "rock"
    if tags.get("surface") in ("gravel", "fine_gravel", "compacted", "dirt", "ground", "unpaved") and tags.get("amenity") == "parking":
        return "gravel"
    return ""


class Frame:
    """Local metres round the bounds' centre."""

    def __init__(self, bbox):
        s, w, n, e = bbox
        self.lat0 = (s + n) / 2
        self.lon0 = (w + e) / 2
        self.kx = 111320.0 * math.cos(math.radians(self.lat0))
        self.kz = 110540.0
        self.bbox = bbox

    def xz(self, lat, lon):
        return [round((lon - self.lon0) * self.kx, 2), round(-(lat - self.lat0) * self.kz, 2)]

    def inside(self, lat, lon):
        s, w, n, e = self.bbox
        return s <= lat <= n and w <= lon <= e

    def size(self):
        s, w, n, e = self.bbox
        return [round((e - w) * self.kx, 1), round((n - s) * self.kz, 1)]


def area(poly):
    a = 0.0
    for i in range(len(poly)):
        x1, z1 = poly[i]
        x2, z2 = poly[(i + 1) % len(poly)]
        a += x1 * z2 - x2 * z1
    return abs(a) / 2


def centre(poly):
    return [sum(p[0] for p in poly) / len(poly), sum(p[1] for p in poly) / len(poly)]


def point_in(pt, poly):
    x, z = pt
    inside = False
    j = len(poly) - 1
    for i in range(len(poly)):
        xi, zi = poly[i]
        xj, zj = poly[j]
        if (zi > z) != (zj > z) and x < (xj - xi) * (z - zi) / (zj - zi + 1e-12) + xi:
            inside = not inside
        j = i
    return inside


def join_rings(ways):
    """Joins way pieces (lists of [x, z]) end to end into closed rings."""
    pieces = [list(w) for w in ways if len(w) >= 2]
    rings = []
    while pieces:
        ring = pieces.pop(0)
        grown = True
        while ring[0] != ring[-1] and grown:
            grown = False
            for i, w in enumerate(pieces):
                if w[0] == ring[-1]:
                    ring += w[1:]
                elif w[-1] == ring[-1]:
                    ring += w[::-1][1:]
                elif w[-1] == ring[0]:
                    ring = w[:-1] + ring
                elif w[0] == ring[0]:
                    ring = w[::-1][:-1] + ring
                else:
                    continue
                pieces.pop(i)
                grown = True
                break
        if ring[0] == ring[-1] and len(ring) >= 4:
            rings.append(ring)
    return rings


def chain_pieces(ways):
    """Pieces of one ring cut open at the box's margin (a river's two banks, Baghdad's Tigris): each
    joined at the end of the last to whichever end of the rest is nearest, and the last back to the
    first, which crosses the water at the cut."""
    pieces = [list(w) for w in ways if len(w) >= 2]
    if not pieces:
        return []
    ring = pieces.pop(0)
    while pieces:
        best = min(range(len(pieces)), key=lambda i: min(math.dist(ring[-1], pieces[i][0]), math.dist(ring[-1], pieces[i][-1])))
        w = pieces.pop(best)
        if math.dist(ring[-1], w[-1]) < math.dist(ring[-1], w[0]):
            w = w[::-1]
        ring += w
    return ring + [ring[0]]


def box_edge_rings(pts, hx, hz):
    """The two ways of closing an open run `pts` of a box's inside (its first and last points on the
    box's edge, the box centred on the origin with half-sizes hx, hz): the corners passed going round
    the edge from the last point to the first, one way and the other. Two rings, one for each side of
    the run."""
    def along(q):
        """Where a point on the box's edge is, going round it: 0 at the north-west corner, east
        along the north edge, then south, west and north again (0 to 4)."""
        x, z = q
        d = [abs(z + hz), abs(x - hx), abs(z - hz), abs(x + hx)]
        e = d.index(min(d))
        if e == 0:
            return (x + hx) / (2 * hx)
        if e == 1:
            return 1 + (z + hz) / (2 * hz)
        if e == 2:
            return 2 + (hx - x) / (2 * hx)
        return 3 + (hz - z) / (2 * hz)

    corners = [[-hx, -hz], [hx, -hz], [hx, hz], [-hx, hz]]
    t_end, t_start = along(pts[-1]), along(pts[0])
    ways_round = []
    for step in (1, -1):
        ring, t = list(pts), t_end
        # From the run's end round the edge to its start, by the corners passed on the way.
        span = (t_start - t_end) % 4 if step == 1 else (t_end - t_start) % 4
        k = math.floor(t) + 1 if step == 1 else math.ceil(t) - 1
        gone = (k - t) if step == 1 else (t - k)
        while gone < span:
            ring.append(corners[k % 4])
            k += step
            gone += 1
        ways_round.append(ring)
    return ways_round


def clip_segment(a, b, hx, hz):
    """The part of the segment a-b inside the box (|x| <= hx, |z| <= hz), as (t0, t1) along it, or None."""
    t0, t1 = 0.0, 1.0
    dx, dz = b[0] - a[0], b[1] - a[1]
    for p, q in ((-dx, a[0] + hx), (dx, hx - a[0]), (-dz, a[1] + hz), (dz, hz - a[1])):
        if abs(p) < 1e-12:
            if q < 0:
                return None
            continue
        r = q / p
        if p < 0:
            t0 = max(t0, r)
        else:
            t1 = min(t1, r)
        if t0 > t1:
            return None
    return t0, t1


def runs_in_box(chain, hx, hz):
    """The stretches of an open chain (a list of [x, z]) that lie inside the box, each cut exactly at
    the box's edge where the chain crosses it."""
    runs, cur = [], []
    for a, b in zip(chain, chain[1:]):
        c = clip_segment(a, b, hx, hz)
        if c is None:
            if len(cur) >= 2:
                runs.append(cur)
            cur = []
            continue
        p0 = [a[0] + (b[0] - a[0]) * c[0], a[1] + (b[1] - a[1]) * c[0]]
        p1 = [a[0] + (b[0] - a[0]) * c[1], a[1] + (b[1] - a[1]) * c[1]]
        if cur and math.dist(cur[-1], p0) < 1e-6:
            cur.append(p1)
        else:
            if len(cur) >= 2:
                runs.append(cur)
            cur = [p0, p1]
        if c[1] < 1.0:
            if len(cur) >= 2:
                runs.append(cur)
            cur = []
    if len(cur) >= 2:
        runs.append(cur)
    return runs


def run_length(run):
    return sum(math.dist(p, q) for p, q in zip(run, run[1:]))


def bad_closing(ring, half, near_edge=0.5):
    """Why a water outline (an open list of [x, z], closed from its last point to its first) is not
    to be trusted, or "": the closing line is long (over 100 m and 0.6 of the outline's extent: the
    cut of a river's two banks at the box's margin is shorter) and the two ends are not both on the
    box's edge (a sea's outline), or it runs through the box over 50 m; an outline whose ends are both
    inside the box is a pond, not a cut bank. (The game's
    `CityMap._water_ring` applies the first test too, as a safety net.)"""
    hx, hz = half
    a, b = ring[-1], ring[0]
    xs, zs = [q[0] for q in ring], [q[1] for q in ring]
    extent = math.hypot(max(xs) - min(xs), max(zs) - min(zs))
    close = math.dist(a, b)

    def on_edge(q):
        return abs(abs(q[0]) - hx) <= near_edge or abs(abs(q[1]) - hz) <= near_edge

    if on_edge(a) and on_edge(b):
        return ""
    inside = lambda q: abs(q[0]) <= hx and abs(q[1]) <= hz
    if inside(a) and inside(b):
        return ""            # a pond or lake wholly inside the box: its closing edge is a real edge
    if close > 100.0 and close > 0.6 * extent:
        return "closing line %.0f m across an outline %.0f m wide" % (close, extent)
    c = clip_segment(a, b, hx, hz)
    if c is not None and (c[1] - c[0]) * close > 50.0:
        return "closing line runs %.0f m through the box" % ((c[1] - c[0]) * close)
    return ""


def built_up(ring, buildings, streets):
    """How much of the town lies inside a ring: building centres and street points."""
    n = 0
    for bd in buildings:
        if point_in(centre(bd["poly"]), ring):
            n += 1
    for st in streets:
        for q in st["pts"]:
            if point_in(q, ring):
                n += 1
    return n


def repair_bank(chain, half, buildings, streets):
    """A bank cut open by the box (an outer ring of a creek whose other members lie outside the data):
    (ring, "") with the bank's part inside the box closed round the box's edge on the water side, or
    (None, reason). The water side is the one with less town on it: nothing is built on a creek."""
    hx, hz = half
    runs = [r for r in runs_in_box(chain, hx, hz) if run_length(r) > 20.0]
    if not runs:
        return None, "the bank does not enter the box"
    run = max(runs, key=run_length)
    cands = box_edge_rings(run, hx, hz)
    scores = [built_up(c, buildings, streets) for c in cands]
    lo, hi = min(scores), max(scores)
    if lo > 0 and lo * 10 > hi:
        return None, "the water side is unclear (%d and %d buildings and street points on the two sides)" % (lo, hi)
    ring = cands[scores.index(lo)]
    return [[round(q[0], 2), round(q[1], 2)] for q in ring], ""


def finish_water(ring, half, buildings, streets, name="water"):
    """A water outline as the game may draw it: kept when its closing is sound, else its bank closed
    round the box's edge (`repair_bank`), else None with the reason printed."""
    why = bad_closing(ring, half)
    if not why:
        return ring
    fixed, reason = repair_bank(ring, half, buildings, streets)
    if fixed is None:
        print(f"  {name}: outline dropped: {why}; {reason}")
        return None
    print(f"  {name}: outline repaired: {why}; bank closed round the box's edge ({len(fixed)} points)")
    return fixed


def sea_polygons(coasts, half):
    """The sea as water polygons, from coastline ways (`coasts`, each a list of [x, z], in the
    order OpenStreetMap gives them: land on the left hand, sea on the right) inside a box of
    half-size `half` round the origin. Ways are joined end to start; each run is cut to the box
    and closed round the box's edge on the sea's side."""
    hx, hz = half
    runs = [list(c) for c in coasts if len(c) >= 2]
    joined = True
    while joined:
        joined = False
        for i, a in enumerate(runs):
            for j, b in enumerate(runs):
                if i != j and math.dist(a[-1], b[0]) < 0.5:
                    runs[i] = a + b[1:]
                    del runs[j]
                    joined = True
                    break
            if joined:
                break

    def inside(q):
        return abs(q[0]) <= hx and abs(q[1]) <= hz

    out = []
    # (Each stretch of a run inside the box, since 2026-12-12: Tripoli's coast leaves the 2 km box
    # by the medina and comes back in along the harbour; the longest stretch alone left the harbour
    # dry land. Each stretch's sea side is a ring; where there are several, the sea is where they
    # all agree, their intersection (shapely).)
    stretches = []
    for run in runs:
        cur = []
        for q in run + [None]:
            if q is not None and inside(q):
                cur.append(q)
            else:
                if len(cur) >= 2:
                    stretches.append(cur)
                cur = []
    if len(stretches) > 1:
        try:
            import shapely.geometry as sg  # noqa: F401
        except ImportError:
            stretches = [max(stretches, key=len)]
    rings = []
    for best in stretches:
        pts = [[min(max(q[0], -hx), hx), min(max(q[1], -hz), hz)] for q in best]
        # Its two ends carried straight to the nearest edge (the coast leaves the box between two
        # of its points: closed from the last point inside, the sea stopped short of the edge, and
        # nothing of it lay along the edge to be carried on to the horizon).
        def to_edge(q):
            d = [abs(q[1] + hz), abs(q[0] - hx), abs(q[1] - hz), abs(q[0] + hx)]
            e = d.index(min(d))
            return [[q[0], -hz], [hx, q[1]], [q[0], hz], [-hx, q[1]]][e]
        if min(abs(abs(pts[0][0]) - hx), abs(abs(pts[0][1]) - hz)) > 0.01:
            pts.insert(0, to_edge(pts[0]))
        if min(abs(abs(pts[-1][0]) - hx), abs(abs(pts[-1][1]) - hz)) > 0.01:
            pts.append(to_edge(pts[-1]))
        ways_round = box_edge_rings(pts, hx, hz)
        # The sea is on the right hand of the way: in [x east, z south], right of (dx, dz) is (-dz, dx).
        m = len(pts) // 2
        dx, dz = pts[m][0] - pts[m - 1][0], pts[m][1] - pts[m - 1][1]
        n = math.hypot(dx, dz) or 1.0
        probe = [(pts[m][0] + pts[m - 1][0]) / 2 - dz / n * 4.0, (pts[m][1] + pts[m - 1][1]) / 2 + dx / n * 4.0]
        for ring in ways_round:
            if len(ring) >= 3 and point_in(probe, ring):
                rings.append(ring)
                break
    if len(stretches) > 1:
        # The box cut along every stretch into faces; a face is sea when it lies on the right hand
        # of the stretch nearest it.
        import shapely.geometry as sg
        import shapely.ops as so
        box = sg.box(-hx, -hz, hx, hz)
        # (The whole runs cut by the box: each piece then ends on its edge.)
        lines = []
        for run in runs:
            cut = sg.LineString(run).intersection(box)
            lines += [g for g in getattr(cut, "geoms", [cut]) if g.geom_type == "LineString"]
        segs = [(ln.coords[i], ln.coords[i + 1]) for ln in lines for i in range(len(ln.coords) - 1)]
        rings = []
        for face in so.polygonize(so.unary_union(lines + [box.exterior])):
            if face.area < 50.0:
                continue
            c = face.representative_point()
            best = min(segs, key=lambda ab: sg.LineString(ab).distance(c))
            (ax, az), (bx, bz) = best
            # Right of (dx, dz) in [x east, z south] is (-dz, dx): the cross product's sign.
            if (bx - ax) * (c.y - az) - (bz - az) * (c.x - ax) > 0:
                rings.append(list(face.exterior.coords)[:-1])
    for ring in rings:
        out.append([[round(q[0], 2), round(q[1], 2)] for q in ring])
    return out


def clear_lanes(buildings, streets, clear):
    """Keeps the lanes walkable in an old city mapped tightly (Tripoli's medina: lanes two or three
    metres wide, drawn as lines; a house's corner drawn a metre across one stops everyone there).
    Each building corner nearer than `clear` metres to a lane's line, or across it from the
    building's own middle, is moved back to `clear` from the line on the building's side. A
    building whose middle is itself that near the line is left alone (the lane does run through
    it). Returns how many corners were moved."""
    moved = 0
    for b in buildings:
        poly = b["poly"]
        before = [list(q) for q in poly]
        moved_here = 0
        mid = centre(poly)
        xs = [q[0] for q in poly]
        zs = [q[1] for q in poly]
        x0, x1, z0, z1 = min(xs) - clear, max(xs) + clear, min(zs) - clear, max(zs) + clear
        for st in streets:
            if st["kind"] == "steps":
                continue
            pts = st["pts"]
            for i in range(len(pts) - 1):
                a, c = pts[i], pts[i + 1]
                if max(a[0], c[0]) < x0 or min(a[0], c[0]) > x1 or max(a[1], c[1]) < z0 or min(a[1], c[1]) > z1:
                    continue
                dx, dz = c[0] - a[0], c[1] - a[1]
                length = math.hypot(dx, dz)
                if length < 0.5:
                    continue
                ux, uz = dx / length, dz / length
                # Which side of the line the building's middle is on, and how far.
                side = (mid[0] - a[0]) * -uz + (mid[1] - a[1]) * ux
                if abs(side) <= clear:
                    continue
                sign = 1.0 if side > 0 else -1.0
                for k, q in enumerate(poly):
                    t = (q[0] - a[0]) * ux + (q[1] - a[1]) * uz
                    if t < -clear or t > length + clear:
                        continue
                    off = ((q[0] - a[0]) * -uz + (q[1] - a[1]) * ux) * sign
                    if off < clear:
                        push = clear - off
                        poly[k] = [round(q[0] + -uz * sign * push, 2), round(q[1] + ux * sign * push, 2)]
                        moved_here += 1
        # A shape the moves spoilt (its sides crossing, or most of it gone: a house between
        # several lanes) is left as it was drawn.
        if moved_here and (not simple(poly) or area(poly) < 0.6 * area(before)):
            b["poly"] = before
            moved_here = 0
        moved += moved_here
    return moved


def simple(poly):
    """True when no two sides of `poly` cross (and none is a point)."""
    n = len(poly)
    if n < 3:
        return False

    def turn(p, q, r):
        return (q[0] - p[0]) * (r[1] - p[1]) - (q[1] - p[1]) * (r[0] - p[0])

    for i in range(n):
        a, b = poly[i], poly[(i + 1) % n]
        if math.dist(a, b) < 0.05:
            return False
        for j in range(i + 1, n):
            if j == i or (j + 1) % n == i or (i + 1) % n == j:
                continue
            c, d = poly[j], poly[(j + 1) % n]
            if turn(a, b, c) * turn(a, b, d) < 0 and turn(c, d, a) * turn(c, d, b) < 0:
                return False
    return True


def open_ring(pts):
    return pts[:-1] if len(pts) > 3 and pts[0] == pts[-1] else pts


def underground(tags):
    """Streets that run under buildings (tunnels, covered passages, below ground)."""
    return tags.get("tunnel", "no") != "no" or tags.get("covered", "no") != "no" or \
        (number(tags.get("layer", "0")) or 0) < 0 or tags.get("indoor", "no") != "no"


def edge_distance(q, poly):
    best = float("inf")
    for i in range(len(poly)):
        a, b = poly[i], poly[(i + 1) % len(poly)]
        ab = (b[0] - a[0], b[1] - a[1])
        L = ab[0] ** 2 + ab[1] ** 2
        t = 0.0 if L == 0 else max(0.0, min(1.0, ((q[0] - a[0]) * ab[0] + (q[1] - a[1]) * ab[1]) / L))
        best = min(best, math.dist(q, (a[0] + ab[0] * t, a[1] + ab[1] * t)))
    return best


def crossed_by_street(poly, streets, depth=1.5):
    """True when a street or lane runs more than 2 m through `poly`'s inside, deeper than `depth`:
    a footprint drawn over a road, or two houses merged across a lane by the machine-learned
    outlines; either would block a street the map says is open."""
    xs = [p[0] for p in poly]
    zs = [p[1] for p in poly]
    x0, x1, z0, z1 = min(xs), max(xs), min(zs), max(zs)
    for s in streets:
        # Lanes in the old cities are often footways: they count too (not steps).
        if s["kind"] == "steps":
            continue
        pts = s["pts"]
        inside = 0.0
        for i in range(len(pts) - 1):
            a, b = pts[i], pts[i + 1]
            if max(a[0], b[0]) < x0 or min(a[0], b[0]) > x1 or max(a[1], b[1]) < z0 or min(a[1], b[1]) > z1:
                continue
            d = math.dist(a, b)
            n = max(1, int(d))
            for k in range(n):
                t = (k + 0.5) / n
                q = [a[0] + (b[0] - a[0]) * t, a[1] + (b[1] - a[1]) * t]
                # Deep inside only: a street line a metre or two over a footprint's edge is the
                # two sources not lining up exactly, not a building on the road.
                if point_in(q, poly) and edge_distance(q, poly) > depth:
                    inside += d / n
        if inside > 2.0:
            return True
    return False


def number(v):
    try:
        return float(str(v).split(";")[0].replace("m", "").strip())
    except ValueError:
        return None


# Houses of worship known by their names only (Baghdad maps churches, synagogues and shrines as plain
# buildings, or a church's point as a place of worship without its religion): never houses to fight in.
CHURCH_WORDS = ("church", "cathedral", "chapel", "synagogue", "monastery", "convent", "كنيسة", "كاتدرائية", "كنيس",
                "معبد", "دير ", "التوراة")
MOSQUE_WORDS = ("mosque", "جامع", "مسجد", "مرقد", "حضرة", "تكية")
SHRINE_WORDS = ("shrine", "ضريح", "مقام ")


def worship_by_name(tags):
    """"mosque", "worship" or "" from a building's names alone (a church named as one, its religion
    unmapped or mapped wrong)."""
    names = " ".join(tags.get(k, "") for k in ("name", "name:en", "name:ar")).lower() + " "
    worship_place = tags.get("amenity") == "place_of_worship"
    # ("دير" a word of its own: Algiers' Ali Ait Idir hospital, آيت أيدير, came in as a church.)
    if (worship_place and tags.get("religion") in ("christian", "jewish")) or any(w in names for w in CHURCH_WORDS if w != "دير ") \
            or re.search(r"(^|\s)دير\s", names):
        return "worship"
    if any(w in names for w in SHRINE_WORDS):
        return "worship"
    if (worship_place and tags.get("religion") == "muslim") or any(w in names for w in MOSQUE_WORDS):
        return "mosque"
    return ""


def kind_of(tags):
    b = tags.get("building", "")
    if b in ("roof", "canopy"):
        return "roof"
    if b in ("synagogue",) or (tags.get("amenity") == "place_of_worship" and tags.get("religion") in ("christian", "jewish")):
        return "worship"
    if tags.get("amenity") == "place_of_worship" or b in ("mosque", "church", "cathedral", "chapel", "temple"):
        return "mosque" if tags.get("religion", "muslim") == "muslim" or b == "mosque" else "worship"
    if tags.get("name", "") in KNOWN_MOSQUES or tags.get("name:en", "") in KNOWN_MOSQUES or tags.get("name:ar", "") in KNOWN_MOSQUES:
        return "mosque"
    # A tomb or a mausoleum is never a place to fight in, as a place of worship (Beirut's centre
    # has one mapped as a plain building).
    grave = (tags.get("name:en", "") + " " + tags.get("name", "")).lower()
    if tags.get("historic") in ("tomb", "mausoleum") or b in ("mausoleum", "tomb", "shrine") \
            or any(w in grave for w in ("mausoleum", "ضريح", "مقام ")):
        return "worship"
    if tags.get("historic") in ("castle", "fort", "fortress") or b in ("fort", "castle"):
        return "fort"
    # Named forts and fortified palaces (Qasr Al Hosn is mapped with another English name).
    # The English name decides when there is one (the Cultural Foundation beside Qasr Al Hosn
    # carries the fort's name in Arabic).
    names = (tags.get("name:en") or (tags.get("name", "") + " " + tags.get("name:ar", ""))).lower()
    if any(w in names for w in ("qasr al hosn", "قصر الحصن", " fort", "حصن")):
        return "fort"
    # A monument or a ruin mapped as a building (Tripoli's Arch of Marcus Aurelius): stone, and not
    # a house to walk into.
    if tags.get("historic") in ("monument", "archaeological_site", "ruins", "city_gate", "memorial"):
        return "public"
    if b in ("commercial", "retail", "office", "hotel", "parking", "train_station", "supermarket"):
        return "commercial"
    if b in ("public", "government", "school", "university", "hospital", "civic", "museum"):
        return "public"
    return "house"


# "strict_names" districts (modern ones, full of businesses): a name is kept only for a public,
# historic, religious or government place, a museum, a theatre or a market, never a business's
# (no real brand in the game: banks, hotels, companies, shops, cafés, bars).
PUBLIC_AMENITY = {"place_of_worship", "townhall", "courthouse", "police", "library", "theatre", "marketplace",
                  "school", "university", "college", "hospital", "fire_station", "post_office", "embassy", "arts_centre"}
PUBLIC_BUILDING = {"public", "government", "civic", "museum", "mosque", "church", "cathedral", "palace", "school",
                   "university", "hospital", "train_station", "fort", "castle"}
BUSINESS_WORDS = ("bank", "بنك", "مصرف", "hotel", "فندق", "hostel", "mall", " مول", "company", "شركة", "مؤسسة",
                  "holding", "القابضة", " bar", "cafe", "café", "restaurant", "مطعم", "tower", "برج", "تاورز")


def public_name(tags):
    if any(k in tags for k in ("brand", "brand:wikidata", "shop")):
        return False
    if tags.get("tourism") in ("hotel", "hostel", "guest_house", "motel", "apartment"):
        return False
    if "office" in tags and tags["office"] != "government":
        return False
    names = " ".join(tags.get(k, "") for k in ("name", "name:en", "name:ar")).lower()
    if any(w in names for w in BUSINESS_WORDS):
        return False
    # A shop's advert in the name (Deira: "a mobile charger shop, 30 dirhams"): no prices, no shops.
    if any(ch.isdigit() for ch in names) or any(w in names for w in ("محل", "درهم", "ريال", "جنيه", "دينار")):
        return False
    return ("historic" in tags or tags.get("tourism") in ("museum", "attraction") or tags.get("amenity") in PUBLIC_AMENITY
            or tags.get("building") in PUBLIC_BUILDING or tags.get("office") == "government" or "government" in tags)


def tagged_height(tags):
    return bool(number(tags.get("height", "")) or number(tags.get("building:levels", "")))


def _seg_dist(p, a, b):
    ax, az, bx, bz = a[0], a[1], b[0], b[1]
    dx, dz = bx - ax, bz - az
    t = max(0.0, min(1.0, ((p[0] - ax) * dx + (p[1] - az) * dz) / (dx * dx + dz * dz or 1.0)))
    return math.hypot(p[0] - ax - t * dx, p[1] - az - t * dz)


## Baghdad's floors and walls where the data gives none (2026-12-12): the import gave nine in ten
## of its 10,890 houses the same two floors, a flat city from the plane. Old Rusafa round Al-Mutanabbi
## and Al-Shorja is one to three floors of bare yellow brick (some plastered over since); past it the
## blocks of the 1950s-80s, three to six floors of buff brick or cream plaster, the tallest on the
## wide streets (Al-Rasheed, Al-Khulafa, King Ghazi, Haifa Street's towers are tagged already).
## Each house its own from a hash of where it stands, so the same every import. "look" is the wall:
## "old" (old yellow brick), "brick" (newer buff brick), "plaster" (cream plaster); CityMap reads it
## through BaghdadiStyle.look. Returns counts for the log.
def vary_baghdad(buildings, streets, focus):
    wide = [s for s in streets if s["width"] >= 10.0 and s["kind"] not in ("footway", "pedestrian", "path", "steps")]
    segs = [(s["pts"][i], s["pts"][i + 1]) for s in wide for i in range(len(s["pts"]) - 1)]
    counts = {}
    for bd in buildings:
        if bd["kind"] not in ("house", "commercial"):
            continue
        c = centre(bd["poly"])
        r = int(hashlib.md5(f"{c[0]:.1f},{c[1]:.1f}".encode()).hexdigest()[:8], 16) / 0xFFFFFFFF
        r2 = (r * 7919.0) % 1.0
        a = area(bd["poly"])
        core = math.hypot(c[0] - focus[0], c[1] - focus[1]) < 450.0
        on_wide = a > 60.0 and any(_seg_dist(c, p, q) < 28.0 for p, q in segs
                                   if min(p[0], q[0]) - 30 < c[0] < max(p[0], q[0]) + 30 and min(p[1], q[1]) - 30 < c[1] < max(p[1], q[1]) + 30)
        if bd.get("_auto"):
            if a < 35.0:
                lv = 1 if r < 0.45 else 2
            elif a < 120.0:
                lv = 1 if r < 0.1 else (2 if r < 0.65 else 3)
            elif a < 400.0:
                lv = 2 if r < 0.4 else (3 if r < 0.8 else 4)
            else:
                lv = 3 + int(r * 3.0)
            if on_wide:
                lv += 1 if core else 1 + int(r2 * 3.0)
            if core:
                lv = min(lv, 3 if not on_wide else 4)
            bd["levels"] = lv
            bd["height"] = round(lv * LEVEL_H + 0.8, 1)
        lv = bd["levels"]
        if lv >= 5 or (a > 600.0 and not core):
            look = "plaster" if r2 < 0.65 else "brick"
        elif core:
            look = "old" if r2 < 0.72 else ("plaster" if r2 < 0.9 else "brick")
        else:
            look = "old" if r2 < 0.35 else ("brick" if r2 < 0.7 else "plaster")
        bd["look"] = look
        counts[look] = counts.get(look, 0) + 1
        counts[f"{lv}f"] = counts.get(f"{lv}f", 0) + 1
    return counts


## The Maghreb's floors and walls where the data gives none (2026-12-12), as vary_baghdad: inside the
## medina (Tripoli's old city, the Casbah of Algiers) close-packed whitewashed houses round their
## courtyards, `medina_levels` floors; outside it the colonial city, Tripoli's Italian quarter and
## Algiers' French blocks, `city_levels` floors on their streets, more on the wide avenues, and since
## the 1970s concrete flats among them. "look": "white" (the medina's lime-wash), "colonial" (the
## blocks' smooth cream-white render), "ochre" (the same render washed ochre or sand, one in five),
## "concrete" (bare grey-beige concrete flats); CityMap reads it through MaghrebiStyle.look.
def vary_maghrebi(buildings, streets, centre_xz, radius, medina_levels, city_levels):
    wide = [s for s in streets if s["width"] >= 10.0 and s["kind"] not in ("footway", "pedestrian", "path", "steps")]
    segs = [(s["pts"][i], s["pts"][i + 1]) for s in wide for i in range(len(s["pts"]) - 1)]
    counts = {}
    m_lo, m_hi = medina_levels
    c_lo, c_hi = city_levels
    for bd in buildings:
        if bd["kind"] not in ("house", "commercial"):
            continue
        c = centre(bd["poly"])
        r = int(hashlib.md5(f"{c[0]:.1f},{c[1]:.1f}".encode()).hexdigest()[:8], 16) / 0xFFFFFFFF
        r2 = (r * 7919.0) % 1.0
        a = area(bd["poly"])
        medina = math.hypot(c[0] - centre_xz[0], c[1] - centre_xz[1]) < radius
        on_wide = a > 80.0 and any(_seg_dist(c, p, q) < 26.0 for p, q in segs
                                   if min(p[0], q[0]) - 30 < c[0] < max(p[0], q[0]) + 30 and min(p[1], q[1]) - 30 < c[1] < max(p[1], q[1]) + 30)
        if bd.get("_auto"):
            if medina:
                lv = m_lo if (a < 45.0 or r < 0.3) else (m_hi if (a > 220.0 and r > 0.55) else (m_lo + m_hi) // 2 + (1 if r > 0.8 else 0))
                lv = max(m_lo, min(m_hi, lv))
            elif a < 50.0:
                lv = 1 if r < 0.5 else 2
            elif a < 150.0:
                lv = 2 + int(r * 2.0)
            else:
                lv = c_lo + int(r * (c_hi - c_lo + 1))
                if on_wide:
                    lv += 1
            bd["levels"] = lv
            bd["height"] = round(lv * LEVEL_H + 0.8, 1)
        lv = bd["levels"]
        if medina:
            look = "white" if r2 < 0.88 else "ochre"
        elif lv >= c_hi + 1 or (a > 900.0 and r2 > 0.5):
            look = "concrete" if r2 < 0.6 else "colonial"
        elif lv >= 3:
            look = "colonial" if r2 < 0.72 else ("ochre" if r2 < 0.9 else "concrete")
        else:
            look = "white" if r2 < 0.6 else ("ochre" if r2 < 0.85 else "colonial")
        bd["look"] = look
        counts[look] = counts.get(look, 0) + 1
        counts[f"{lv}f"] = counts.get(f"{lv}f", 0) + 1
    return counts


def _cross_t(a, b, c, d):
    """Where segment c-d crosses segment a-b, as the fraction along a-b, or None."""
    r = (b[0] - a[0], b[1] - a[1])
    q = (d[0] - c[0], d[1] - c[1])
    den = r[0] * q[1] - r[1] * q[0]
    if abs(den) < 1e-9:
        return None
    t = ((c[0] - a[0]) * q[1] - (c[1] - a[1]) * q[0]) / den
    u = ((c[0] - a[0]) * r[1] - (c[1] - a[1]) * r[0]) / den
    return t if 0.0 <= t <= 1.0 and 0.0 <= u <= 1.0 else None


## A city wall opened where a street goes through it or along it (2026-12-12, Tripoli's medina:
## its wall is breached by a dozen streets and gates, the map names two, and Sidi Omran Street runs
## on the wall's own line; drawn whole it shut the lanes and stood across that street's carriageway,
## and a player walking them stopped at a blank wall). The wall is walked a metre at a time; where it
## stands on a street (within its half-width and a metre), it is open. The pieces between stay.
def wall_gaps(walls, streets):
    segs = []
    for st in streets:
        sp = st["pts"]
        for k in range(len(sp) - 1):
            a, b = sp[k], sp[k + 1]
            r = st["width"] / 2.0 + 1.0
            segs.append((a, b, r, min(a[0], b[0]) - r, max(a[0], b[0]) + r, min(a[1], b[1]) - r, max(a[1], b[1]) + r))

    def on_street(q):
        return any(x0 <= q[0] <= x1 and z0 <= q[1] <= z1 and _seg_dist(q, a, b) < r for a, b, r, x0, x1, z0, z1 in segs)
    out = []
    for w in walls:
        pts = w["pts"]
        piece = []
        for i in range(len(pts) - 1):
            a, b = pts[i], pts[i + 1]
            n = max(1, int(math.dist(a, b)))
            for j in range(n + (1 if i == len(pts) - 2 else 0)):
                f = j / n
                q = [round(a[0] + f * (b[0] - a[0]), 2), round(a[1] + f * (b[1] - a[1]), 2)]
                if on_street(q):
                    if len(piece) >= 2 and math.dist(piece[0], piece[-1]) >= 2.0:
                        out.append(dict(w, pts=piece))
                    piece = []
                else:
                    # (Corners kept, the straight runs between them two points.)
                    if len(piece) >= 2 and j > 0:
                        piece[-1] = q
                    else:
                        piece.append(q)
            if piece and i < len(pts) - 2:
                piece.append(list(b)) if not on_street(b) else None
        if len(piece) >= 2 and math.dist(piece[0], piece[-1]) >= 2.0:
            out.append(dict(w, pts=piece))
    return out


def levels_for(tags, kind, style_levels, foot_area):
    h = number(tags.get("height", ""))
    lv = number(tags.get("building:levels", ""))
    # (A height under a floor's is a mistake in the data or a slab: one floor's then.)
    if h and h < LEVEL_H:
        h = LEVEL_H
    if h:
        return max(1, round(h / LEVEL_H)), h
    if lv:
        return int(lv), lv * LEVEL_H + 0.8
    if kind == "mosque":
        return 1, 9.0
    if kind == "roof":
        return 1, 6.0
    if kind == "fort":
        return 2, 10.0
    # (A metro station's building with no height is its entrance pavilion, the platforms below
    # ground: Place des Martyrs' in Algiers stood a 14 m block in the middle of the square.)
    if tags.get("building") == "train_station" and tags.get("station") != "train" and foot_area < 2000:
        return 1, 4.0
    # Bigger footprints in a district stand taller (shops and blocks round the old core).
    lv = style_levels + (1 if foot_area > 600 else 0) + (1 if foot_area > 1500 else 0)
    return lv, lv * LEVEL_H + 0.8


def main():
    city, osm_path, ms_path, out_path = sys.argv[1:5]
    meta = CITIES[city]
    fr = Frame(meta["bbox"])
    osm = json.load(open(osm_path, encoding="utf-8"))
    buildings, streets, walls, gates, water = [], [], [], [], []
    grounds = []
    coasts = []
    for el in osm.get("elements", []):
        tags = el.get("tags", {})
        geom = el.get("geometry")
        name, name_ar = tags.get("name:en", ""), tags.get("name:ar", tags.get("name", ""))
        if el["type"] == "node" and tags.get("historic") == "city_gate" and fr.inside(el["lat"], el["lon"]):
            gates.append({"at": fr.xz(el["lat"], el["lon"]), "name": name, "name_ar": name_ar})
            continue
        if el["type"] != "way" or not geom:
            continue
        pts = [fr.xz(g["lat"], g["lon"]) for g in geom]
        # Forts and castles mapped as historic areas without a building tag (Al Fahidi Fort).
        is_fort_area = tags.get("historic") in ("fort", "castle") and pts[0] == pts[-1] and len(pts) >= 4
        if ("building" in tags or is_fort_area) and len(pts) >= 4:
            if is_fort_area and "building" not in tags:
                tags = dict(tags, building="fort")
            poly = open_ring(pts)
            kind = kind_of(tags)
            if kind in ("house", "public", "commercial") and worship_by_name(tags):
                kind = worship_by_name(tags)
            if meta.get("strict_names") and not public_name(tags):
                name, name_ar = "", ""
            lv, h = levels_for(tags, kind, meta["levels"], area(poly))
            buildings.append({"poly": poly, "levels": lv, "height": round(h, 1), "kind": kind,
                              "name": name, "name_ar": name_ar, "src": "osm", "_auto": not tagged_height(tags)})
        elif "highway" in tags and tags["highway"] in STREET_WIDTH and not underground(tags):
            w = number(tags.get("width", "")) or STREET_WIDTH[tags["highway"]]
            streets.append({"pts": pts, "width": w, "kind": tags["highway"], "name": name, "name_ar": name_ar})
        elif ground_kind(tags) and pts[0] == pts[-1] and len(pts) >= 4 and "building" not in tags:
            grounds.append({"poly": open_ring(pts), "kind": ground_kind(tags)})
        elif tags.get("historic") == "citywalls" or tags.get("barrier") == "city_wall":
            walls.append({"pts": pts, "height": number(tags.get("height", "")) or 8.0, "name": name, "name_ar": name_ar})
        elif tags.get("historic") == "city_gate":
            gates.append({"at": centre(open_ring(pts)), "name": name, "name_ar": name_ar})
        elif tags.get("natural") == "water" or tags.get("waterway") in ("riverbank", "canal"):
            water.append({"poly": open_ring(pts)})
        elif tags.get("natural") == "coastline":
            coasts.append(pts)
    # Named places mapped as a point on an unnamed building (Historic Jeddah's houses: Naseef
    # House, the Matbouli and Salloum houses, as museums and attractions): the building takes the
    # name, so the minimap's place names and the landmark have them.
    for el in osm.get("elements", []):
        tags = el.get("tags", {})
        if el["type"] != "node" or not (tags.get("name") or tags.get("name:en")):
            continue
        if not (tags.get("tourism") in ("museum", "attraction") or "historic" in tags or tags.get("amenity") == "place_of_worship"):
            continue
        if meta.get("strict_names") and not public_name(tags):
            continue
        pt = fr.xz(el["lat"], el["lon"])
        for bd in buildings:
            if not bd["name"] and not bd["name_ar"] and point_in(pt, bd["poly"]):
                nm = tags.get("name", "")
                arabic = any("\u0600" <= ch <= "\u06ff" for ch in nm)
                bd["name"] = tags.get("name:en", "") or ("" if arabic else nm)
                bd["name_ar"] = tags.get("name:ar", "") or (nm if arabic else "")
                # A place of worship's point makes its building a mosque (the Al-Shafi'i Mosque came
                # in as a house: never a place to fight in); a church's or a synagogue's, closed
                # worship (Baghdad's Meskenta Church came in as a mosque, with a minaret).
                if tags.get("amenity") == "place_of_worship" or nm in KNOWN_MOSQUES:
                    bd["kind"] = worship_by_name(tags) or "mosque"
                elif worship_by_name(tags) and bd["kind"] not in ("mosque", "worship"):
                    bd["kind"] = worship_by_name(tags)
                break
    # Buildings mapped as multipolygon relations (big monuments: the Qalawun Complex, Al Fahidi
    # Fort, Qasr Al Hosn): the largest outer ring is the footprint.
    if len(sys.argv) > 5:
        for el in json.load(open(sys.argv[5], encoding="utf-8")).get("elements", []):
            tags = el.get("tags", {})
            if el["type"] != "relation":
                continue
            # Water mapped as a multipolygon (a river's banks): its outer rings, or its pieces cut
            # at the box's margin joined into one.
            if tags.get("natural") == "water" or tags.get("waterway") == "riverbank":
                outers = [[fr.xz(g["lat"], g["lon"]) for g in m["geometry"]]
                          for m in el.get("members", []) if m.get("role") in ("outer", "") and m.get("geometry")]
                rings = join_rings(outers) or [chain_pieces(outers)]
                for ring in rings:
                    if len(ring) >= 4 and area(open_ring(ring)) > 100.0:
                        ring = finish_water(open_ring(ring), [fr.size()[0] / 2, fr.size()[1] / 2], buildings, streets,
                                            tags.get("name:en") or tags.get("name") or "water")
                        if ring:
                            water.append({"poly": ring})
                continue
            if "building" not in tags and tags.get("historic") in ("fort", "castle"):
                tags = dict(tags, building="fort")
            if "building" not in tags:
                continue
            outers = [[fr.xz(g["lat"], g["lon"]) for g in m["geometry"]]
                      for m in el.get("members", []) if m.get("role") == "outer" and m.get("geometry")]
            rings = join_rings(outers)
            if not rings:
                continue
            poly = open_ring(max(rings, key=lambda r: area(open_ring(r))))
            c = centre(poly)
            if not (abs(c[0]) < fr.size()[0] / 2 and abs(c[1]) < fr.size()[1] / 2):
                continue
            kind = kind_of(tags)
            lv, h = levels_for(tags, kind, meta["levels"], area(poly))
            # An OSM way drawn for the same building (inside the monument) gives way to it.
            buildings = [b for b in buildings if not (b["src"] == "osm" and point_in(centre(b["poly"]), poly) and area(b["poly"]) < area(poly))]
            keep_name = not meta.get("strict_names") or public_name(tags)
            buildings.append({"poly": poly, "levels": lv, "height": round(h, 1), "kind": kind,
                              "name": tags.get("name:en", "") if keep_name else "",
                              "name_ar": tags.get("name:ar", tags.get("name", "")) if keep_name else "", "src": "osm"})
    # A building drawn round a whole compound (Baghdad's old Ministry of Defence: 127,000 m2 drawn
    # as one house round 61 others, a 14 m block over them all): its own buildings stand, it goes.
    # (Algiers' Palace of the Rais, Bastion 23: a 3,400 m2 "fort" drawn round its nine houses, the way
    # along its terrace inside it; a city's own "compound_outline" for such smaller ones.)
    outline_min = meta.get("compound_outline", COMPOUND_OUTLINE)
    outlines = [b for b in buildings if b["kind"] in ("house", "public", "commercial", "fort") and area(b["poly"]) > outline_min
                and sum(1 for o in buildings if o is not b and point_in(centre(o["poly"]), b["poly"])) >= 5]
    buildings = [b for b in buildings if not any(b is o for o in outlines)]
    osm_polys = [b["poly"] for b in buildings]
    # Footpaths, service ways and walks mostly inside a building (a mall's passages, a covered
    # way): not streets one can walk along here.
    before = len(streets)
    streets = [st for st in streets if not (st["kind"] in ("footway", "service", "pedestrian", "path", "steps", "corridor")
               and sum(1 for q in st["pts"] if any(point_in(q, op) for op in osm_polys)) * 2 > len(st["pts"]))]
    indoor = before - len(streets)
    # Modern districts: a minor way still running deep through a building (a service lane under
    # a block, a walk across a plaza drawn as a building) goes; a road through one, the building
    # goes (it would block the road). The routes ran 100 m through Al-Olaya's blocks otherwise.
    if meta.get("strict_names"):
        minor = ("service", "footway", "pedestrian", "path", "track", "living_street", "cycleway")
        streets = [st for st in streets if not (st["kind"] in minor and any(crossed_by_street(op, [st]) for op in osm_polys))]
        roads = [st for st in streets if st["kind"] not in minor]
        buildings = [b for b in buildings if b["kind"] in ("mosque", "worship") or not crossed_by_street(b["poly"], roads)]
        osm_polys = [b["poly"] for b in buildings]
    kept = dropped = on_road = 0
    osm_centres = [centre(op) for op in osm_polys]
    named_shapes = []
    try:
        import shapely.geometry as sg
        for b in buildings:
            if b.get("name") or b.get("name_ar"):
                shp = sg.Polygon(b["poly"]).buffer(0)
                named_shapes.append((shp.bounds, shp))
    except ImportError:
        pass

    def over_half(poly, shp):
        p = sg.Polygon(poly).buffer(0)
        cut = p.intersection(shp).area
        return cut > 0.25 * min(p.area, shp.area)
    with gzip.open(ms_path, "rt", encoding="utf-8") as f:
        for line in f:
            feat = json.loads(line)
            ring = feat["geometry"]["coordinates"][0]
            lon, lat = ring[0]
            if not fr.inside(lat, lon):
                continue
            poly = open_ring([fr.xz(p[1], p[0]) for p in ring])
            if len(poly) < 3 or area(poly) < 12.0:
                continue
            c = centre(poly)
            if any(point_in(c, op) for op in osm_polys):
                dropped += 1
                continue
            # Nor one drawn over a mapped building, round it (Baghdad's Al-Jibah Ji Mosque, 82 m2,
            # stood inside a 715 m2 footprint of its block: no street beside the mosque to be put
            # down in).
            xs, zs = [q[0] for q in poly], [q[1] for q in poly]
            if any(min(xs) <= oc[0] <= max(xs) and min(zs) <= oc[1] <= max(zs) and point_in(oc, poly) for oc in osm_centres):
                dropped += 1
                continue
            # Nor one half over a named landmark (Tripoli's Arch of Marcus Aurelius had a 122 m2
            # outline over half of it, a house standing in its arches).
            if named_shapes and any(min(xs) < nb[2] and max(xs) > nb[0] and min(zs) < nb[3] and max(zs) > nb[1] and over_half(poly, ns) for nb, ns in named_shapes):
                dropped += 1
                continue
            # (Deeper than 0.8 m for these: a 3.5 m wide outline lying along a Tripoli street, its
            # line down the middle, was never 1.5 m inside and stood on the carriageway.)
            if crossed_by_street(poly, streets, 0.8):
                on_road += 1
                continue
            est = feat.get("properties", {}).get("height", -1)
            tags = {"height": est} if isinstance(est, (int, float)) and est > 0 else {}
            lv, h = levels_for(tags, "house", meta["levels"], area(poly))
            buildings.append({"poly": poly, "levels": lv, "height": round(h, 1), "kind": "house",
                              "name": "", "name_ar": "", "src": "ms", "_auto": not tags})
            kept += 1
    if "clear_lanes" in meta:
        n_moved = clear_lanes(buildings, streets, meta["clear_lanes"])
        buildings = [bd for bd in buildings if area(bd["poly"]) > 6.0]
        print(f"{city}: {n_moved} building corners moved back from the lanes' lines")
    # The sea, from the coastline (Tripoli's harbour): OpenStreetMap maps it as a line, not a shape.
    for ring in sea_polygons(coasts, [fr.size()[0] / 2, fr.size()[1] / 2]):
        water.append({"poly": ring, "sea": True})
    # Only buildings standing in the box (a way with one corner in it comes whole: Tripoli's first
    # building stood 50 m past the map's edge, off its ground and out of its collision).
    hx, hz = fr.size()[0] / 2, fr.size()[1] / 2
    buildings = [b for b in buildings if abs(centre(b["poly"])[0]) <= hx and abs(centre(b["poly"])[1]) <= hz]
    if meta.get("wall_gaps"):
        n0 = len(walls)
        walls = wall_gaps(walls, [st for st in streets if st["kind"] not in ("footway", "path", "steps", "cycleway")])
        print(f"{city}: walls opened where streets cross them, {n0} -> {len(walls)} pieces")
    if meta.get("vary") == "baghdad":
        print(f"{city}: {vary_baghdad(buildings, streets, fr.xz(*meta['focus']))}")
    elif meta.get("vary") == "maghrebi":
        lat, lon, r = meta["medina"]
        print(f"{city}: {vary_maghrebi(buildings, streets, fr.xz(lat, lon), r, meta.get('medina_levels', (1, 3)), meta['city_levels'])}")
    for bd in buildings:
        bd.pop("_auto", None)
    out = {"play_half": meta["play_half"]} if "play_half" in meta else {}
    out.update({k: meta[k] for k in ("city", "city_ar", "district", "district_ar", "style")})
    # Where the fighting area is centred, when not on the densest square (CityMap._densest_square).
    if "focus" in meta:
        out["focus"] = fr.xz(*meta["focus"])
    if "qibla" in meta:
        out["qibla"] = meta["qibla"]
    out.update({"size": fr.size(), "buildings": buildings, "streets": streets, "walls": walls,
                "gates": gates, "water": water, "grounds": grounds,
                "credits": ["Map data (c) OpenStreetMap contributors, ODbL 1.0 - openstreetmap.org/copyright",
                            "Building footprints: Microsoft Global ML Building Footprints, ODbL 1.0"]})
    json.dump(out, open(out_path, "w", encoding="utf-8"), ensure_ascii=False, separators=(",", ":"))
    n_osm = sum(1 for b in buildings if b["src"] == "osm")
    print(f"{city}: {len(buildings)} buildings ({n_osm} OSM, {kept} footprints, {dropped} duplicates and {on_road} over a street dropped), "
          f"{len(streets)} streets, {len(walls)} walls, {len(gates)} gates, {len(water)} water, size {out['size']} m")


if __name__ == "__main__":
    main()
