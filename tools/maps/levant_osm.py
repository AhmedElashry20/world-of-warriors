#!/usr/bin/env python3
"""Imports Beirut's or Damascus's district again from a newer OpenStreetMap extract (the BBBike
extracts of 2026-12-06), so its streets carry their real names and its buildings OSM's newer
footprints. The extract covers the whole city, so its ways and relations are first cut to the
district's box (with a margin, so a street running out of it keeps its line), then import_city.py
makes the map as for any district. What the old map had by hand stays: its play_half.

    python3 -I tools/maps/levant_osm.py <city> <osm.json> <relations.json> <tile.csv.gz>

(osm.json and relations.json from osm_xml_to_json.py; the tile is Microsoft's footprints.)

Five passes over import_city's map:
  * the city wall is opened where it runs through a gate, and no Microsoft footprint is left over
    a landmark the game draws as itself;
  * a church that came in as a mosque (its place-of-worship point) is a church, closed too;
  * a villa or mansion OSM marks as a castle is a public building, not a fort;
  * names a business carries (a hotel, a pharmacy, a bakery, a café) are taken off its building,
    as public_name() would in a modern district: no real shop's or brand's name in the game;
  * a building with a shop mapped inside it (shop=*, OSM) is a "commercial" one, so the street's
    real shops get the style's shop fronts and signs (made-up words, no brands).
ODbL 1.0: "© OpenStreetMap contributors", in CREDITS.md and the map's credits.
"""
import json
import math
import subprocess
import sys
import tempfile
from pathlib import Path

sys.path.insert(0, str(Path(__file__).resolve().parent))
from import_city import CITIES, Frame, point_in, public_name  # noqa: E402

ROOT = Path(__file__).resolve().parents[2]
MARGIN = 0.003  # degrees, about 300 m
# The districts' bounds before they grew (Dec 12): their skyline files were made round these.
OLD_BBOX = {"damascus": (33.5080, 36.3010, 33.5140, 36.3100), "beirut": (33.8930, 35.4990, 33.9010, 35.5100),
            "amman": (31.9480, 35.9300, 31.9560, 35.9410)}


def reframe_skyline(city, new, size):
    """The skyline file (the rest of the city round the district, skyline.py) moved to the grown
    district's frame: its squares and tall buildings shifted, and those now inside the district
    (its own buildings stand there now) taken out. Done once: only while the map is the old size."""
    path = ROOT / "data" / "maps" / f"{city}_skyline.json"
    if city not in OLD_BBOX or not path.exists():
        return
    old = Frame(OLD_BBOX[city])
    sky = json.loads(path.read_text(encoding="utf-8"))
    sx = new.kx / old.kx
    dx = (old.lon0 - new.lon0) * new.kx
    dz = -(new.lat0 - old.lat0) * new.kz

    def move(p):
        return [round(p[0] * sx + dx, 1), round(p[1] + dz, 1)]

    hw, hh = size[0] / 2, size[1] / 2
    cell = float(sky["cell"])
    sky["origin"] = move(sky["origin"])
    ox, oz = sky["origin"]
    cleared = 0
    for r in range(int(sky["rows"])):
        for c in range(int(sky["cols"])):
            x0, z0 = ox + c * cell, oz + r * cell
            if x0 < hw and x0 + cell > -hw and z0 < hh and z0 + cell > -hh:
                i = r * int(sky["cols"]) + c
                if sky["built"][i] or sky["height"][i]:
                    cleared += 1
                sky["built"][i] = 0
                sky["height"][i] = 0
    tall = []
    for t in sky.get("tall", []):
        t["poly"] = [move(q) for q in t["poly"]]
        cx = sum(q[0] for q in t["poly"]) / len(t["poly"])
        cz = sum(q[1] for q in t["poly"]) / len(t["poly"])
        if not (abs(cx) < hw and abs(cz) < hh):
            tall.append(t)
    gone = len(sky.get("tall", [])) - len(tall)
    sky["tall"] = tall
    path.write_text(json.dumps(sky, ensure_ascii=False, separators=(",", ":")), encoding="utf-8")
    print(f"{city}_skyline: moved {dx:.1f}, {dz:.1f} m; {cleared} squares and {gone} tall buildings now in the district")


def move_on_world_map(city, bbox):
    """districts.json's middle of the district (districts_index.py's), for this district only."""
    path = ROOT / "data" / "world" / "districts.json"
    if not path.exists():
        return
    data = json.loads(path.read_text(encoding="utf-8"))
    s, w, n, e = bbox
    for row in data["districts"]:
        if row.get("key") == city:
            row["at"] = [round((s + n) / 2, 5), round((w + e) / 2, 5)]
    path.write_text(json.dumps(data, ensure_ascii=False, indent=1) + "\n", encoding="utf-8")


def clip(src, dst, bbox):
    """A building with a corner in the box (as Overpass gives a box's), anything else with a
    point within the margin of it."""
    data = json.load(open(src, encoding="utf-8"))

    def near(geom, m):
        s, w, n, e = bbox
        return any(s - m <= p["lat"] <= n + m and w - m <= p["lon"] <= e + m for p in geom)

    def margin(tags):
        return 0.0 if "building" in tags or tags.get("historic") in ("fort", "castle") else MARGIN

    kept = []
    for el in data.get("elements", []):
        tags = el.get("tags", {})
        if el["type"] == "node":
            if near([el], MARGIN):
                kept.append(el)
        elif el["type"] == "way":
            if el.get("geometry") and near(el["geometry"], margin(tags)):
                kept.append(el)
        elif any(m.get("geometry") and near(m["geometry"], margin(tags)) for m in el.get("members", [])):
            kept.append(el)
    data["elements"] = kept
    json.dump(data, open(dst, "w", encoding="utf-8"))
    return kept


# The landmarks damascene.gd draws as themselves (its LANDMARKS), in these two cities.
LANDMARKS = ("The Egg", "Bab ash-Sharqi", "Bab Touma", "Jupiter Temple", "Eastern Temple Gate", "Roman Arch",
             "Roman Arch pier", "Marjeh Column", "Martyrs' Monument")
GATE_GAP = 5.0  # metres of wall taken out either side of a gate's point


def edge_distance(p, poly):
    best = float("inf")
    for i in range(len(poly)):
        ax, az = poly[i]
        bx, bz = poly[(i + 1) % len(poly)]
        dx, dz = bx - ax, bz - az
        t = 0.0 if dx == dz == 0 else max(0.0, min(1.0, ((p[0] - ax) * dx + (p[1] - az) * dz) / (dx * dx + dz * dz)))
        best = min(best, ((p[0] - ax - dx * t) ** 2 + (p[1] - az - dz * t) ** 2) ** 0.5)
    return best


def open_at_gates(walls, gates, blocks=()):
    """The walls without the stretches within GATE_GAP of a gate's point or inside a gate's own
    building (`blocks`, drawn as itself in the game: Bab Sharqi)."""
    def cut(p):
        return any((p[0] - g[0]) ** 2 + (p[1] - g[1]) ** 2 < GATE_GAP ** 2 for g in gates) or any(
            point_in(p, b) or edge_distance(p, b) < 2.0 for b in blocks)

    out = []
    for w in walls:
        pts = w["pts"]
        piece = []
        for i in range(len(pts) - 1):
            ax, az = pts[i]
            bx, bz = pts[i + 1]
            n = max(1, int(((bx - ax) ** 2 + (bz - az) ** 2) ** 0.5 / 0.5))
            for k in range(n + (1 if i == len(pts) - 2 else 0)):
                p = [round(ax + (bx - ax) * k / n, 2), round(az + (bz - az) * k / n, 2)]
                if cut(p):
                    if len(piece) >= 2:
                        out.append(dict(w, pts=piece))
                    piece = []
                elif k == 0 or not piece:
                    piece.append(p)
                elif k == n:
                    piece.append(p)
                else:
                    # (Points along a straight run kept only at its ends and where it is cut.)
                    nxt = [ax + (bx - ax) * (k + 1) / n, az + (bz - az) * (k + 1) / n]
                    if cut(nxt):
                        piece.append(p)
        if len(piece) >= 2:
            out.append(dict(w, pts=piece))
    return out


# Monuments OSM has only as a point (a statue, a column, an arch over a street), put in as a small
# footprint of their own that the game draws as itself (scenes/maps/styles/damascene.gd): their OSM
# name, the landmark's name and the footprint's half size (metres). The Roman arch over Straight
# Street is put in as its two piers, either side of the street (the street left open between them).
POINT_MONUMENTS = {
    "Roman Gate": ("Roman Arch", 0.0),
    "نصب ساحة المرجة": ("Marjeh Column", 1.9),
    "Martyr's Monument": ("Martyrs' Monument", 3.2),
}
ARCH_PIER = (0.9, 1.3)


def monuments(elements, data, fr):
    """The POINT_MONUMENTS of `elements` as buildings of `data` (local frame `fr`), where no building
    stands already."""
    added = []
    for el in elements:
        tags = el.get("tags", {})
        name = tags.get("name:en") or tags.get("name", "")
        if el["type"] != "node" or name not in POINT_MONUMENTS or not fr.inside(el["lat"], el["lon"]):
            continue
        label, half = POINT_MONUMENTS[name]
        p = fr.xz(el["lat"], el["lon"])
        if half > 0.0:
            feet = [[(p, label, [[p[0] - half, p[1] - half], [p[0] + half, p[1] - half],
                                 [p[0] + half, p[1] + half], [p[0] - half, p[1] + half]])]]
        else:
            # Across the nearest street: a pier either side, beyond its edge.
            best = None
            for st in data["streets"]:
                for a, b in zip(st["pts"], st["pts"][1:]):
                    dx, dz = b[0] - a[0], b[1] - a[1]
                    ln = math.hypot(dx, dz)
                    if ln < 0.05:
                        continue
                    t = max(0.0, min(1.0, ((p[0] - a[0]) * dx + (p[1] - a[1]) * dz) / ln / ln))
                    q = [a[0] + dx * t, a[1] + dz * t]
                    d = math.hypot(p[0] - q[0], p[1] - q[1])
                    if best is None or d < best[0]:
                        best = (d, q, (dx / ln, dz / ln), float(st["width"]))
            _, q, (ux, uz), w = best
            nx, nz = -uz, ux
            gap = max(2.2, min(3.2, w / 2)) + ARCH_PIER[0]
            feet = [[]]
            for sgn, pier in ((1, label), (-1, label + " pier")):
                c = (q[0] + nx * gap * sgn, q[1] + nz * gap * sgn)
                hx, hz = ARCH_PIER
                feet[0].append((c, pier, [[round(c[0] + nx * i * hx + ux * j * hz, 2), round(c[1] + nz * i * hx + uz * j * hz, 2)]
                                          for i, j in ((-1, -1), (1, -1), (1, 1), (-1, 1))]))
        for c, lab, poly in feet[0]:
            if any(point_in(q, b["poly"]) for b in data["buildings"] if b.get("src") != "ms" for q in poly + [list(c)]):
                print(f"  {lab}: a building stands there, left out")
                break
        else:
            for c, lab, poly in feet[0]:
                data["buildings"].append({"poly": poly, "levels": 1, "height": 6.0, "kind": "public", "name": lab,
                                          "src": "osm"})
                added.append(lab)
    return added


CHURCH_WORDS = ("church", "cathedral", "chapel", "monastery", "syriac", "orthodox", "catholic", "maronite",
                "armenian", "كنيسة", "كاتدرائية", "كنيس", "دير", "يوحنا")


def main():
    city, osm_path, rel_path, tile = sys.argv[1:5]
    meta = CITIES[city]
    path = ROOT / "data" / "maps" / f"{city}.json"
    old = json.loads(path.read_text(encoding="utf-8"))
    if city in OLD_BBOX and [round(v) for v in old["size"]] == [round(v) for v in Frame(OLD_BBOX[city]).size()] \
            and tuple(meta["bbox"]) != OLD_BBOX[city]:
        reframe_skyline(city, Frame(meta["bbox"]), Frame(meta["bbox"]).size())
        move_on_world_map(city, meta["bbox"])
    with tempfile.TemporaryDirectory() as tmp:
        osm, rel, out = Path(tmp, "osm.json"), Path(tmp, "rel.json"), Path(tmp, "out.json")
        elements = clip(osm_path, osm, meta["bbox"])
        clip(rel_path, rel, meta["bbox"])
        subprocess.run([sys.executable, "-I", str(ROOT / "tools/maps/import_city.py"), city, str(osm), tile, str(out), str(rel)],
                       check=True)
        data = json.loads(out.read_text(encoding="utf-8"))
    if "play_half" in old:
        data = {"play_half": old["play_half"], **data}
    if "focus" in old and "focus" not in data:
        data["focus"] = old["focus"]
    # A business's name off its building (no real shop names), unless a public place has it too.
    business, public = set(), set()
    for el in elements:
        tags = el.get("tags", {})
        names = {tags.get(k, "") for k in ("name", "name:en", "name:ar")} - {""}
        if not names:
            continue
        (public if public_name(tags) else business).update(names)
    business -= public
    scrubbed = 0
    for b in data["buildings"]:
        if b.get("name") in business or b.get("name_ar") in business:
            b["name"], b["name_ar"] = "", ""
            scrubbed += 1
    # A mansion OSM marks as a castle (Beirut's Sursock palaces, historic=castle): a fine house,
    # not a fort with a courtyard to fight in.
    for b in data["buildings"]:
        label = (b.get("name", "") + " " + b.get("name_ar", "")).lower()
        if b["kind"] == "fort" and any(w in label for w in ("villa", "house", "فيلا", "منزل")):
            b["kind"] = "public"
    # A church OSM gives as a place of worship's point (import_city makes those mosques): a church
    # (Damascus's Mariamite Cathedral had a minaret; so had Saint John of Damascus, the Syriac
    # church's hall and the Lazarist Fathers' monastery), closed as the mosques are.
    for b in data["buildings"]:
        label = (b.get("name", "") + " " + b.get("name_ar", "")).lower()
        if b["kind"] == "mosque" and (any(w in label for w in CHURCH_WORDS) or label.startswith(("saint ", "st. ", "st "))):
            b["kind"] = "worship"
    marks = monuments(elements, data, Frame(meta["bbox"]))
    # The city wall open at its gates (OSM draws it through them: Damascus's eastern wall ran on
    # into Bab Sharqi's passage, across the end of Straight Street).
    landmarks = [b["poly"] for b in data["buildings"] if b.get("name") in LANDMARKS]
    data["walls"] = open_at_gates(data.get("walls", []), [g["at"] for g in data.get("gates", [])], landmarks)
    # Microsoft's footprints over a landmark (its outline traced from above as a house: one stood
    # in Bab Sharqi's arches) go: the landmark is drawn as itself there.
    data["buildings"] = [b for b in data["buildings"] if not (b.get("src") == "ms" and any(
        any(point_in(q, lp) for q in b["poly"]) or any(point_in(q, b["poly"]) for q in lp) for lp in landmarks))]
    # A shop mapped inside a house: the house is a shop's.
    fr = Frame(meta["bbox"])
    shops = [fr.xz(el["lat"], el["lon"]) for el in elements
             if el["type"] == "node" and "shop" in el.get("tags", {}) and fr.inside(el["lat"], el["lon"])]
    made = 0
    for b in data["buildings"]:
        if b["kind"] != "house":
            continue
        xs = [q[0] for q in b["poly"]]
        zs = [q[1] for q in b["poly"]]
        for p in shops:
            if min(xs) <= p[0] <= max(xs) and min(zs) <= p[1] <= max(zs) and point_in(p, b["poly"]):
                b["kind"] = "commercial"
                made += 1
                break
    path.write_text(json.dumps(data, ensure_ascii=False, separators=(",", ":")), encoding="utf-8")
    print(f"{city}: {len(data['buildings'])} buildings ({made} with shops), {len(data['streets'])} streets, "
          f"{scrubbed} business names taken off, {len(shops)} shops mapped, monuments {marks}")


if __name__ == "__main__":
    main()
