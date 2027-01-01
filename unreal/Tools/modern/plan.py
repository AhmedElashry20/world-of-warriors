"""A modern district's plan from today's OpenStreetMap: what stands there now, how high, of what stuff and colour, with
its streets as wide as they are. The answer of the map's own server (Overpass, `out geom`) goes in; a small file of
only what the builder needs comes out (Tools/modern/places/<name>.json, Open Database Licence, credited in the game):

    python3 Tools/modern/plan.py dubai_downtown <the server's answer>.json [<its places of worship>.json]

What is asked of it (relations with `out geom`, or a mall made of two outlines comes without them), S,W,N,E a little
wider than the drawn square: way and relation of building, building:part, natural, leisure, landuse; way of highway,
railway, amenity=fountain; node of highway, natural=tree, railway=station. And, for the second file, node, way and relation of
amenity=place_of_worship: many a mosque is only a point or a plot there, and all of them are closed in the game.

The rules' axes: metres, x to the east, z to the south, from the place given in PLACES. No shapely needed here."""

import json
import math
import os
import re
import sys

HERE = os.path.dirname(os.path.abspath(__file__))
OUT = os.path.join(HERE, "places")

# The district's name, where nought is, the middle of the match's ground (metres from there) and its half sides.
PLACES = {
    "dubai_downtown": dict(at=(25.1955, 55.2750), city="Dubai", city_ar="دبي", district="Downtown", district_ar="وسط مدينة دبي", sheltered=True, centre=(-120.0, 40.0), half=(340.0, 340.0),
                           landmark=dict(en="Burj Khalifa", ar="برج خليفة", at=(-84.0, -190.0)),
                           # The lake's fountain: (0 a row, 1 a ring, 2 tall ones), how high at most, how thick, how far apart, and the row's line or the ring's middle and radius.
                           jets=[(0, 26.0, 1.5, 2.4, ((-66.0, 66.0), (52.0, 34.0), (196.0, -58.0))), (0, 18.0, 1.3, 2.4, ((-40.0, 88.0), (40.0, 52.0), (92.0, 6.0))),
                                 (1, 15.0, 1.2, 2.2, (24.0, 8.0, 13.0)), (1, 20.0, 1.3, 2.3, (76.0, -32.0, 19.0)), (1, 26.0, 1.4, 2.4, (134.0, -62.0, 23.0)), (1, 15.0, 1.2, 2.2, (186.0, -14.0, 12.0)), (1, 12.0, 1.1, 2.0, (-52.0, 28.0, 9.0)),
                                 (2, 62.0, 3.0, 24.0, ((-20.0, 40.0), (70.0, 12.0), (170.0, -50.0)))]),
    "doha_westbay": dict(at=(25.31852, 51.52940), city="Doha", city_ar="الدوحة", district="West Bay", district_ar="الخليج الغربي", glassy=0.85, boats=0.25, centre=(0.0, 0.0), half=(340.0, 340.0),
                         landmark=dict(en="Tornado Tower", ar="برج تورنادو", at=(-143.0, -86.0))),
    "dubai_marina": dict(at=(25.0790, 55.1400), city="Dubai", city_ar="دبي", district="Marina", district_ar="دبي مارينا", sheltered=True, boats=0.75, centre=(0.0, 0.0), half=(340.0, 340.0),
                         landmark=dict(en="Dubai Marina Mall", ar="دبي مارينا مول", at=(38.0, 268.0))),
    "riyadh_kafd": dict(at=(24.7640, 46.6405), city="Riyadh", city_ar="الرياض", district="King Abdullah Financial District", district_ar="حي الملك عبدالله المالي", shade=0.55, glassy=0.7,
                        # What the map has wrong or leaves out, by the building's own number there; and how many storeys those of the district have that it gives no height for (a guess).
                        told={"1317517403": dict(faith="muslim", high=17.0, levels=None, form="rose")}, forms={"King Abdullah Financial District": "waves"},
                        guess=dict(kinds=["yes"], area=[550.0, 4300.0], round=[20.0, -30.0, 720.0], levels=[8, 17]),
                        centre=(0.0, 0.0), half=(340.0, 340.0), landmark=dict(en="PIF Tower", ar="برج صندوق الاستثمارات العامة", at=(103.0, 35.0))),
    "capital_cbd": dict(at=(30.0118, 31.6958), city="New Capital", city_ar="العاصمة الإدارية", district="Central Business District", district_ar="حي المال والأعمال", shade=0.6, glassy=0.8, soon=True,
                        centre=(0.0, 0.0), half=(340.0, 340.0), landmark=dict(en="The Iconic Tower", ar="البرج الأيقوني", at=(-188.0, -104.0))),
}

# How wide a carriageway is when the map does not say: lanes of 3.4 m, by the kind of street.
LANES = dict(motorway=5, trunk=4, primary=3, secondary=3, tertiary=2, residential=2, unclassified=2, living_street=2, service=1.6, motorway_link=2, trunk_link=2, primary_link=2,
             secondary_link=1.5, tertiary_link=1.5, busway=1.2)
FOOT = dict(footway=2.6, pedestrian=6.0, path=2.2, cycleway=3.0, steps=3.0)
LANE = 3.4
COLOURS = dict(white="#eeeeea", black="#22252a", gray="#8b9096", grey="#8b9096", lightgray="#c9cdd1", lightgrey="#c9cdd1", darkgray="#5a5f66", darkgrey="#5a5f66", silver="#c0c4c8", skyblue="#86aec6",
               lightblue="#a5c3d4", steelblue="#4d7693", blue="#33587a", navy="#1c2d44", beige="#ddd2bb", brown="#7b5a43", tan="#cbb390", red="#8e3a30", green="#4d6d58", yellow="#d8c179", gold="#b99a58",
               cream="#e9e1cd", teal="#3c7479")


def number(text):
    """12, 12.5 m, 40' ...: metres, or None."""
    m = re.match(r"\s*([\d.]+)\s*(m|ft|')?", str(text or ""))
    if not m or m.group(1) in ("", "."):
        return None
    return float(m.group(1)) * (0.3048 if m.group(2) in ("ft", "'") else 1.0)


def colour(text):
    text = str(text or "").strip().lower()
    if re.fullmatch(r"#[0-9a-f]{6}", text):
        return text
    if re.fullmatch(r"#[0-9a-f]{3}", text):
        return "#" + "".join(c * 2 for c in text[1:])
    return COLOURS.get(text)


def names(tags):
    """Its name in Arabic letters and in Latin ones, when the map has them."""
    arabic = lambda s: bool(re.search("[\u0600-\u06ff]", s or ""))    # noqa: E731
    first = tags.get("name", "")
    ar = tags.get("name:ar") or (first if arabic(first) else "")
    en = tags.get("name:en") or (first if first and not arabic(first) else "")
    return {k: v.strip() for k, v in (("ar", ar), ("en", en)) if v and v.strip()}


def rings_of(e, at):
    """Its outer rings and its holes."""
    if e["type"] == "way":
        g = [at(p) for p in e.get("geometry", []) if p]
        return ([g], []) if len(g) > 3 and g[0] == g[-1] else ([], [])
    out, holes = [], []
    for role, into in (("outer", out), ("inner", holes)):
        lines = [[at(p) for p in m["geometry"] if p] for m in e.get("members", []) if m.get("role") == role and m.get("geometry")]
        while lines:
            ring = lines.pop()
            while ring[0] != ring[-1]:
                for i, other in enumerate(lines):
                    if other[0] == ring[-1]:
                        ring += lines.pop(i)[1:]
                        break
                    if other[-1] == ring[-1]:
                        ring += lines.pop(i)[::-1][1:]
                        break
                else:
                    break
            if ring[0] == ring[-1] and len(ring) > 3:
                into.append(ring)
    return out, holes


HOLY = re.compile(r"\b(mosque|masjid|musalla|church|cathedral|chapel|temple|synagogue)\b|مسجد|جامع |مصلى|كنيسة|كاتدرائية", re.I)


def inside(p, ring):
    """Whether a point lies in a ring."""
    hit = False
    for (x0, z0), (x1, z1) in zip(ring, ring[1:] + ring[:1]):
        if (z0 > p[1]) != (z1 > p[1]) and p[0] < (x1 - x0) * (p[1] - z0) / (z1 - z0) + x0:
            hit = not hit
    return hit


def area(ring):
    return abs(sum(a[0] * b[1] - a[1] * b[0] for a, b in zip(ring, ring[1:] + ring[:1]))) / 2


def middle(ring):
    return sum(q[0] for q in ring) / len(ring), sum(q[1] for q in ring) / len(ring)


def hallow(plan, given, at):
    """Marks every house of prayer the map knows, however it is drawn there (its building, its ground, or only a point in it),
    so that none is opened as a hall of shops. What has a ground and no building on it gets one. Of several houses on such a
    ground the largest is the house of prayer; the others, and a block that only has a prayer room in it, are `shut`: they look
    as they would, and nobody goes in."""
    marked = 0
    for b in plan["buildings"]:
        if not b.get("faith") and (HOLY.search(b.get("en", "") + " " + b.get("ar", "")) or b["kind"] in ("mosque", "church", "cathedral", "chapel", "temple", "synagogue", "shrine", "religious") or b.get("use") == "place_of_worship"):
            b["faith"] = "told"
            marked += 1
    for e in given:
        t = e.get("tags", {})
        if t.get("amenity") != "place_of_worship" and t.get("landuse") != "religious" and not HOLY.search(" ".join((t.get("name", ""), t.get("name:en", ""), t.get("name:ar", ""), t.get("building", "")))):
            continue
        faith, ring = t.get("religion", "told"), rings_of(e, at)[0] if e["type"] != "node" else []
        low = [b for b in plan["buildings"] if (b.get("high") or (b.get("levels") or 3) * 3.6) < 36.0]
        if e["type"] == "node":
            q = at(e)
            found = [b for b in low if inside(q, b["ring"])] or sorted((b for b in low if math.dist(q, middle(b["ring"])) < 22.0), key=lambda b: math.dist(q, middle(b["ring"])))[:1]
        elif ring:
            found = [b for b in low if any(inside(middle(b["ring"]), r) or inside(middle(r), b["ring"]) for r in ring)]
        else:
            continue
        found.sort(key=lambda b: (not b.get("faith"), -area(b["ring"])))
        for k, b in enumerate(found):
            if b.get("faith"):
                continue
            if k == 0 and not (e["type"] == "node" and area(b["ring"]) > 1500.0):
                b["faith"] = faith
                marked += 1
            else:
                b["shut"] = True
        if not found and ring and t.get("landuse") != "religious":
            plan["buildings"].append(dict(kind="mosque", low=0.0, high=8.0, faith=faith, id=e["id"], ring=ring[0][:-1], holes=[], **names(t)))
            marked += 1
    return marked


def main(name, source, holy=None):
    place = PLACES[name]
    lat, lon = place["at"]
    # (Metres in a degree on the ellipsoid, at this latitude.)
    f = math.radians(lat)
    east, south = 111412.84 * math.cos(f) - 93.5 * math.cos(3 * f), 111132.92 - 559.82 * math.cos(2 * f) + 1.175 * math.cos(4 * f)
    at = lambda p: (round((p["lon"] - lon) * east, 2), round((lat - p["lat"]) * south, 2))    # noqa: E731
    with open(source, encoding="utf-8") as file:
        given = json.load(file)
    plan = dict({k: v for k, v in place.items() if k != "at"}, at=list(place["at"]), name=name, of=given.get("osm3s", {}).get("timestamp_osm_base", ""),
                credits=["Map data (c) OpenStreetMap contributors, ODbL 1.0 - openstreetmap.org/copyright"],
                buildings=[], parts=[], roads=[], foot=[], water=[], green=[], trees=[], signals=[], stops=[], rails=[], stations=[], coast=[])
    for e in given["elements"]:
        t = e.get("tags", {})
        if e["type"] == "node":
            p = at(e)
            if t.get("natural") == "tree":
                plan["trees"].append(list(p) + [1 if "palm" in json.dumps(t).lower() or t.get("genus") == "Phoenix" else 0])
            elif t.get("highway") == "traffic_signals":
                plan["signals"].append(list(p))
            elif t.get("highway") == "bus_stop":
                plan["stops"].append(list(p))
            elif t.get("railway") == "station":
                plan["stations"].append(dict(at=list(p), **names(t)))
            continue
        if t.get("natural") == "coastline" and e["type"] == "way":
            # (Land is on the line's left hand, the sea on its right: the map's own rule.)
            plan["coast"].append([at(p) for p in e.get("geometry", []) if p])
            continue
        if t.get("natural") in ("bay", "peninsula", "coastline"):
            continue
        is_part, is_house = "building:part" in t and t["building:part"] != "no", "building" in t and t["building"] != "no"
        if is_part or is_house:
            out, holes = rings_of(e, at)
            low, levels = number(t.get("min_height") or t.get("min:height")), number(t.get("building:levels"))
            first = number(t.get("building:min_level"))
            one = dict(kind=(t.get("building:part") if is_part else t.get("building")) or "yes", high=number(t.get("height")), levels=levels, low=low if low is not None else (first * 3.5 if first else 0.0),
                       colour=colour(t.get("building:colour") or t.get("building:color")), roof=colour(t.get("roof:colour")), of=t.get("building:material") or t.get("building:facade:material"),
                       top=t.get("roof:shape"), top_high=number(t.get("roof:height")), use=t.get("tourism") or t.get("amenity") or t.get("shop") or t.get("office") or t.get("leisure"), id=e["id"],
                       works=True if t.get("building") == "construction" or "construction" in t else None, faith=t.get("religion"), **names(t))
            told = place.get("told", {}).get(str(e["id"]), {})
            one.update(told)
            if t.get("building") == "train_station" and one.get("en") in place.get("forms", {}):
                one["form"], one["high"] = place["forms"][one["en"]], one["high"] or 22.0
            for ring in out:
                plan["parts" if is_part else "buildings"].append(dict({k: v for k, v in one.items() if v is not None}, ring=ring[:-1], holes=[h[:-1] for h in holes]))
            continue
        way = t.get("highway")
        if way == "construction" and place.get("soon"):
            # (A district that is being finished: its streets are drawn as they will be.)
            way = t.get("construction")
        line = [at(p) for p in e.get("geometry", []) if p] if e["type"] == "way" else []
        if way in LANES and len(line) > 1:
            lanes = number(t.get("lanes"))
            one = dict(kind=way, line=line, lanes=lanes, wide=round(number(t.get("width")) or LANE * (lanes or LANES[way]), 1), layer=int(number(t.get("layer")) or 0) * (-1 if str(t.get("layer", "")).startswith("-") else 1),
                       bridge=True if t.get("bridge") else None, tunnel=True if t.get("tunnel") or t.get("covered") == "yes" else None, one_way=True if t.get("oneway") == "yes" or t.get("junction") == "roundabout" else None, **names(t))
            plan["roads"].append({k: v for k, v in one.items() if v is not None})
        elif way in FOOT and len(line) > 1:
            closed = line[0] == line[-1] and (t.get("area") == "yes" or way == "pedestrian")
            one = dict(kind=way, line=line, wide=number(t.get("width")) or FOOT[way], area=True if closed else None, cross=True if t.get("footway") == "crossing" else None, bridge=True if t.get("bridge") else None,
                       inside=True if t.get("indoor") in ("yes", "room") or t.get("tunnel") or t.get("covered") == "yes" or str(t.get("level", "0")) not in ("0", "") else None, layer=int(number(t.get("layer")) or 0))
            plan["foot"].append({k: v for k, v in one.items() if v is not None})
        elif t.get("railway") in ("subway", "light_rail", "monorail", "tram") and len(line) > 1:
            plan["rails"].append(dict(kind=t["railway"], line=line, bridge=bool(t.get("bridge")), tunnel=bool(t.get("tunnel"))))
        elif t.get("natural") == "water" or t.get("waterway") == "riverbank" or t.get("leisure") == "swimming_pool" or t.get("amenity") == "fountain":
            out, holes = rings_of(e, at)
            for ring in out:
                plan["water"].append(dict(ring=ring[:-1], holes=[h[:-1] for h in holes], kind="pool" if t.get("leisure") else "fountain" if t.get("amenity") else "lake", **names(t)))
        elif t.get("leisure") in ("park", "garden") or t.get("landuse") in ("grass", "flowerbed") or t.get("natural") in ("grassland", "scrub", "wood"):
            out, holes = rings_of(e, at)
            for ring in out:
                plan["green"].append(dict(ring=ring[:-1], holes=[h[:-1] for h in holes], kind=t.get("leisure") or t.get("landuse") or t.get("natural")))
        elif t.get("natural") == "tree_row" and len(line) > 1:
            for a, b in zip(line, line[1:]):
                run = math.hypot(b[0] - a[0], b[1] - a[1])
                n = max(1, int(run / 8.0))
                plan["trees"] += [[round(a[0] + (b[0] - a[0]) * k / n, 2), round(a[1] + (b[1] - a[1]) * k / n, 2), 1 if "palm" in json.dumps(t).lower() else 0] for k in range(n)]
    given = []
    if holy:
        with open(holy, encoding="utf-8") as file:
            given = json.load(file)["elements"]
    print("%s: %d more houses of prayer marked, %d in all" % (name, hallow(plan, given, at), sum(1 for b in plan["buildings"] if b.get("faith"))), "and %d shut" % sum(1 for b in plan["buildings"] if b.get("shut")))
    # What lies wholly past the drawn ground (Tools/modern/build.py: 1080 m each way) is not kept.
    (cx, cz), reach = place["centre"], place.get("drawn", 1080.0) + 120.0
    def near(q):
        xs, zs = [v[0] for v in q], [v[1] for v in q]
        return max(xs) > cx - reach and min(xs) < cx + reach and max(zs) > cz - reach and min(zs) < cz + reach
    for k, key in dict(buildings="ring", parts="ring", roads="line", foot="line", water="ring", green="ring", rails="line").items():
        plan[k] = [v for v in plan[k] if near(v[key])]
    for k in ("trees", "signals", "stops"):
        plan[k] = [v for v in plan[k] if near([v])]
    os.makedirs(OUT, exist_ok=True)
    path = os.path.join(OUT, name + ".json")
    with open(path, "w", encoding="utf-8") as file:
        # (One thing a line, so that a later map's changes can be read.)
        file.write("{\n" + ",\n".join("%s: %s" % (json.dumps(k), "[\n" + ",\n".join(json.dumps(x, ensure_ascii=False, separators=(",", ":")) for x in v) + "\n]" if isinstance(v, list) and v and isinstance(v[0], (dict, list))
                                                  else json.dumps(v, ensure_ascii=False)) for k, v in plan.items()) + "\n}\n")
    print("%s: %s; %d KB" % (name, ", ".join("%d %s" % (len(v), k) for k, v in plan.items() if isinstance(v, list)), os.path.getsize(path) // 1024))


if __name__ == "__main__":
    main(*sys.argv[1:4])
