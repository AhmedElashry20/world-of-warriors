#!/usr/bin/env python3
"""Grows the Cairene districts (data/maps/cairo.json = Al-Muizz, cairo_downtown.json = Wust El-Balad,
khartoum.json = the Arab Souq) into big cities from the real buildings round them (the owner, Dec 12:
"the cities big, not small"):

    python3 -I tools/maps/cairene_grow.py cairo|cairo_downtown|khartoum <work dir> [--plan out.png]

writes data/maps_grow/<city>.json, which scenes/maps/styles/cairene.gd adds to the district when it
is loaded. With OpenStreetMap's server refusing (Dec 12), the land round each district comes from
the Microsoft Global ML Building Footprints alone (the tile fetch_city.py takes, downloaded into the
work dir once; ODbL 1.0, credited in CREDITS.md):
  - the footprints in the band between the real district's box and the grown box (GROW_HALF each
    way from its middle), each a building of the district's usual floors (bigger ones taller, as
    import_city.py's levels_for has it); none over a building or a street the real map has;
  - the streets between them, found from the footprints: the open ground between the buildings
    rasterised (RASTER m squares), thinned to its middle lines, and each line kept as a street as
    wide as the gap it runs in (a narrow lane under MIN_GAP m is left out, as is an open square's
    or a park's middle more than OPEN m across); joined to the real streets where
    one ends within JOIN m of them (the real street gets a corner there, so the routes link);
  - a mosque in each MOSQUE_EVERY m square of the band that has none: the footprint of the right
    size nearest its middle by a street.
The district's own fighting area stays where it was ("focus", measured from the game before the
growth). Chosen by a fixed rule: the same file every run.

Needs numpy and Pillow.
"""
import csv
import gzip
import io
import json
import math
import sys
from pathlib import Path

import numpy as np
from PIL import Image, ImageDraw

HERE = Path(__file__).resolve().parent
ROOT = HERE.parents[1]
sys.path.insert(0, str(HERE))
import fetch_city  # noqa: E402
from import_city import CITIES, LEVEL_H, Frame, area, centre, crossed_by_street, levels_for, open_ring, point_in  # noqa: E402

GROW_HALF = 950.0
# The fighting area's middle as the game put it before the growth (CityMap._densest_square on the
# real map), kept: the grown streets would pull the densest square away from the old quarter.
FOCUS = {"cairo": [158.2, 19.65], "cairo_downtown": [-38.15, -197.45], "khartoum": [183.9, -122.15]}
REGION = {"cairo": "Egypt", "cairo_downtown": "Egypt", "khartoum": "Sudan"}
RASTER = 1.0
# The narrowest gap kept as a street (m between the buildings): narrower, the space between two
# houses of one block.
MIN_GAP = 4.0
# The widest: wider, the middle of an open square, a park or a field, no street.
OPEN = 44.0
JOIN = 24.0
SPUR = 25.0
MOSQUE_EVERY = 300.0


def footprint_tile(city, work):
    """The footprints tile holding the district (downloaded into `work` once)."""
    s, w, n, e = CITIES[city]["bbox"]
    q = fetch_city.quadkey((s + n) / 2, (w + e) / 2)
    path = Path(work) / f"{q}.csv.gz"
    if not path.exists():
        rows = list(csv.DictReader(io.StringIO(fetch_city.get(fetch_city.LINKS).decode())))
        hit = [r for r in rows if r["QuadKey"] == q and r["Location"] == REGION[city]]
        if not hit:
            raise SystemExit(f"no footprint tile for quadkey {q} in {REGION[city]}")
        print(f"footprints: {hit[0]['Size']} from {hit[0]['Url']}")
        Path(work).mkdir(parents=True, exist_ok=True)
        fetch_city.download_resumed(hit[0]["Url"], path)
    return path


class Buckets:
    """Polygons or polylines by the 50 m squares their bounds touch."""

    def __init__(self, cell=50.0):
        self.cell = cell
        self.items = {}

    def add(self, i, pts):
        xs = [p[0] for p in pts]
        zs = [p[1] for p in pts]
        for cx in range(math.floor(min(xs) / self.cell), math.floor(max(xs) / self.cell) + 1):
            for cz in range(math.floor(min(zs) / self.cell), math.floor(max(zs) / self.cell) + 1):
                self.items.setdefault((cx, cz), set()).add(i)

    def near(self, pts, pad=0.0):
        xs = [p[0] for p in pts]
        zs = [p[1] for p in pts]
        out = set()
        for cx in range(math.floor((min(xs) - pad) / self.cell), math.floor((max(xs) + pad) / self.cell) + 1):
            for cz in range(math.floor((min(zs) - pad) / self.cell), math.floor((max(zs) + pad) / self.cell) + 1):
                out |= self.items.get((cx, cz), set())
        return out


def distance(built):
    """Each square's distance (m) to the nearest building, up to OPEN / 2 + 2 (further: inf)."""
    n = built.shape[0]
    dist = np.full(built.shape, np.inf, np.float32)
    dist[built] = 0.0
    k = int((OPEN / 2 + 2) / RASTER)
    offs = sorted({(a, b) for a in range(-k, k + 1) for b in range(-k, k + 1) if 0 < math.hypot(a, b) <= k},
                  key=lambda o: math.hypot(*o))
    pad = np.pad(built, k)
    todo = np.isinf(dist)
    for a, b in offs:
        hit = pad[k + a:k + a + n, k + b:k + b + n] & todo
        dist[hit] = math.hypot(a, b) * RASTER
        todo &= ~hit
    return dist


def thin(mask):
    """Zhang-Suen thinning: the middle lines of `mask`, one square wide."""
    img = mask.astype(np.uint8)
    while True:
        changed = False
        for step in (0, 1):
            p = np.pad(img, 1)
            p2, p3, p4, p5 = p[:-2, 1:-1], p[:-2, 2:], p[1:-1, 2:], p[2:, 2:]
            p6, p7, p8, p9 = p[2:, 1:-1], p[2:, :-2], p[1:-1, :-2], p[:-2, :-2]
            b = p2 + p3 + p4 + p5 + p6 + p7 + p8 + p9
            seq = [p2, p3, p4, p5, p6, p7, p8, p9, p2]
            a = sum(((seq[i] == 0) & (seq[i + 1] == 1)).astype(np.uint8) for i in range(8))
            c1, c2 = (p2 * p4 * p6, p4 * p6 * p8) if step == 0 else (p2 * p4 * p8, p2 * p6 * p8)
            kill = (img == 1) & (b >= 2) & (b <= 6) & (a == 1) & (c1 == 0) & (c2 == 0)
            if kill.any():
                img[kill] = 0
                changed = True
        if not changed:
            return img.astype(bool)


def rdp(pts, tol):
    if len(pts) < 3:
        return pts
    a, b = np.array(pts[0]), np.array(pts[-1])
    ab = b - a
    n = np.hypot(*ab)
    best, idx = -1.0, 0
    for i in range(1, len(pts) - 1):
        p = np.array(pts[i])
        d = abs(ab[0] * (a[1] - p[1]) - ab[1] * (a[0] - p[0])) / n if n > 1e-9 else np.hypot(*(p - a))
        if d > best:
            best, idx = d, i
    if best <= tol:
        return [pts[0], pts[-1]]
    return rdp(pts[:idx + 1], tol)[:-1] + rdp(pts[idx:], tol)


def project(p, a, b):
    ax, az = a
    dx, dz = b[0] - ax, b[1] - az
    l2 = dx * dx + dz * dz
    t = 0.0 if l2 < 1e-9 else max(0.0, min(1.0, ((p[0] - ax) * dx + (p[1] - az) * dz) / l2))
    q = (ax + dx * t, az + dz * t)
    return q, math.hypot(p[0] - q[0], p[1] - q[1]), t


def main():
    city, work = sys.argv[1], sys.argv[2]
    plan = sys.argv[sys.argv.index("--plan") + 1] if "--plan" in sys.argv else None
    meta = CITIES[city]
    fr = Frame(meta["bbox"])
    src = json.load(open(ROOT / f"data/maps/{city}.json", encoding="utf-8"))
    hw, hh = src["size"][0] / 2, src["size"][1] / 2
    G = GROW_HALF
    own = src["buildings"]
    streets = src["streets"]
    own_b = Buckets()
    for i, b in enumerate(own):
        own_b.add(i, b["poly"])
    st_b = Buckets()
    for i, st in enumerate(streets):
        st_b.add(i, st["pts"])

    # The footprints in the band round the real district.
    new = []
    skipped = 0
    with gzip.open(footprint_tile(city, work), "rt", encoding="utf-8") as f:
        for line in f:
            feat = json.loads(line)
            ring = feat["geometry"]["coordinates"][0]
            x0, z0 = fr.xz(ring[0][1], ring[0][0])
            if abs(x0) > G + 200 or abs(z0) > G + 200:
                continue
            poly = open_ring([fr.xz(p[1], p[0]) for p in ring])
            if len(poly) < 3 or area(poly) < 12.0:
                continue
            if any(abs(p[0]) > G - 2.0 or abs(p[1]) > G - 2.0 for p in poly):
                continue
            c = centre(poly)
            if abs(c[0]) < hw and abs(c[1]) < hh:
                continue
            near = own_b.near(poly, 2.0)
            if any(point_in(c, own[i]["poly"]) or any(point_in(p, own[i]["poly"]) for p in poly)
                   or any(point_in(q, poly) for q in own[i]["poly"]) for i in near):
                skipped += 1
                continue
            if crossed_by_street(poly, [streets[i] for i in st_b.near(poly, 20.0)]):
                skipped += 1
                continue
            lv, h = levels_for({}, "house", meta["levels"], area(poly))
            new.append({"poly": poly, "levels": lv, "height": round(h, 1), "kind": "house", "name": "", "name_ar": "", "src": "ms"})

    # The open ground between all the buildings, in RASTER m squares (rows: z, columns: x).
    n = int(round(2 * G / RASTER))
    to_px = lambda p: ((p[0] + G) / RASTER, (p[1] + G) / RASTER)
    im = Image.new("L", (n, n), 0)
    d = ImageDraw.Draw(im)
    for b in own + new:
        d.polygon([to_px(p) for p in b["poly"]], fill=255)
    built = np.array(im) > 0
    # The real streets' own ground (and a little round it): no second street along them.
    im2 = Image.new("L", (n, n), 0)
    d2 = ImageDraw.Draw(im2)
    for st in streets:
        w = max(float(st.get("width", 6.0)), 4.0) + 4.0
        d2.line([to_px(p) for p in st["pts"]], fill=255, width=max(1, int(round(w / RASTER))))
    on_real = np.array(im2) > 0
    xs = -G + (np.arange(n) + 0.5) * RASTER
    inside = (np.abs(xs)[None, :] < hw - 1.0) & (np.abs(xs)[:, None] < hh - 1.0)
    dist = distance(built)
    free = ~built
    edge = (np.abs(xs)[None, :] > G - 10.0) | (np.abs(xs)[:, None] > G - 10.0)
    skel = thin(free) & ~inside & ~on_real & ~edge & (dist >= MIN_GAP / 2) & (dist <= OPEN / 2)

    # The middle lines as a graph: nodes where they end or meet (touching ones as one), edges
    # along them.
    pts = set(zip(*np.nonzero(skel)))
    nb = lambda q: [(q[0] + a, q[1] + b) for a in (-1, 0, 1) for b in (-1, 0, 1) if (a or b) and (q[0] + a, q[1] + b) in pts]
    deg = {q: len(nb(q)) for q in pts}
    nodes = {q for q in pts if deg[q] != 2}
    label = {}
    for q in nodes:
        if q in label:
            continue
        stack = [q]
        label[q] = q
        while stack:
            r = stack.pop()
            for s in nb(r):
                if s in nodes and s not in label:
                    label[s] = q
                    stack.append(s)
    seen = set()
    edges = []
    for q in nodes:
        for s in nb(q):
            if s in nodes or (q, s) in seen:
                continue
            path = [q, s]
            seen.add((q, s))
            prev, cur = q, s
            while cur not in nodes:
                nxt = [t for t in nb(cur) if t != prev and t not in path[-3:]]
                if not nxt:
                    break
                prev, cur = cur, nxt[0]
                seen.add((prev, cur))
                path.append(cur)
            seen.add((path[-1], path[-2]))
            if path[-1] in nodes and label[path[-1]] == label[q] and len(path) < 4:
                continue
            edges.append(path)
    # Loops with no node (a ring round a block): start anywhere.
    on_edge = {q for e in edges for q in e}
    for q in pts:
        if q in on_edge or q in nodes:
            continue
        path = [q]
        on_edge.add(q)
        prev, cur = None, q
        while True:
            nxt = [t for t in nb(cur) if t != prev and t not in on_edge]
            if not nxt:
                break
            prev, cur = cur, nxt[0]
            on_edge.add(cur)
            path.append(cur)
        if len(path) > 3:
            path.append(q)
            edges.append(path)

    world = lambda q: (round(-G + (q[1] + 0.5) * RASTER, 2), round(-G + (q[0] + 0.5) * RASTER, 2))
    key = lambda q: label.get(q, q)

    # Each node (squares touching as one) at its middle, so the streets meeting there share a point.
    groups = {}
    for q in nodes:
        groups.setdefault(label[q], []).append(q)
    node_at = {k: world((sum(q[0] for q in m) / len(m), sum(q[1] for q in m) / len(m))) for k, m in groups.items()}

    # The edges in metres, with the gap they run in.
    lines = []
    for e in edges:
        w = float(np.median([dist[q] for q in e])) * 2.0
        p = [world(q) for q in e]
        if key(e[0]) in node_at:
            p[0] = node_at[key(e[0])]
        if key(e[-1]) in node_at:
            p[-1] = node_at[key(e[-1])]
        length = sum(math.hypot(p[i + 1][0] - p[i][0], p[i + 1][1] - p[i][1]) for i in range(len(p) - 1))
        lines.append({"a": key(e[0]), "b": key(e[-1]), "pts": p, "gap": w, "len": length})

    def border(pt):
        return abs(pt[0]) > G - 14.0 or abs(pt[1]) > G - 14.0

    def nearest_street(pt):
        best = None
        for i in st_b.near([pt], JOIN):
            sp = streets[i]["pts"]
            for j in range(len(sp) - 1):
                q, dd, _ = project(pt, sp[j], sp[j + 1])
                if dd < JOIN and (best is None or dd < best[1]):
                    best = (q, dd, i)
        return best

    def clear_line(a, b):
        steps_ = max(2, int(math.hypot(b[0] - a[0], b[1] - a[1]) / RASTER) + 1)
        for k in range(steps_ + 1):
            x = a[0] + (b[0] - a[0]) * k / steps_
            z = a[1] + (b[1] - a[1]) * k / steps_
            i, j = int((x + G) / RASTER), int((z + G) / RASTER)
            if 0 <= i < n and 0 <= j < n and built[j, i]:
                return False
        return True

    # Spurs (a short dead end into a yard or a gap between two houses) off, three times over; an end
    # near a real street or the grown box's edge is no spur.
    for _ in range(3):
        count = {}
        for ln in lines:
            count[ln["a"]] = count.get(ln["a"], 0) + 1
            count[ln["b"]] = count.get(ln["b"], 0) + 1
        keep = []
        for ln in lines:
            ends = [(ln["a"], ln["pts"][0]), (ln["b"], ln["pts"][-1])]
            dead = [p for k, p in ends if count.get(k, 0) == 1 and not border(p) and nearest_street(p) is None]
            if dead and ln["len"] < SPUR:
                continue
            keep.append(ln)
        lines = keep

    # Chains through two-way nodes joined into one street each.
    by_node = {}
    for i, ln in enumerate(lines):
        by_node.setdefault(ln["a"], []).append(i)
        by_node.setdefault(ln["b"], []).append(i)
    used = set()
    chains = []
    for i, ln in enumerate(lines):
        if i in used:
            continue
        used.add(i)
        pts_ = list(ln["pts"])
        gaps = [ln["gap"]] * len(ln["pts"])
        for end in ("b", "a"):
            k = ln[end]
            while len(by_node.get(k, [])) == 2:
                j = [t for t in by_node[k] if t not in used]
                if not j:
                    break
                j = j[0]
                used.add(j)
                o = lines[j]
                seg = o["pts"] if o["a"] == k else list(reversed(o["pts"]))
                k = o["b"] if o["a"] == k else o["a"]
                if end == "b":
                    pts_ += seg[1:]
                    gaps += [o["gap"]] * (len(seg) - 1)
                else:
                    pts_ = list(reversed(seg))[:-1] + pts_
                    gaps = [o["gap"]] * (len(seg) - 1) + gaps
        chains.append((pts_, float(np.median(gaps))))

    # As streets: simplified, as wide as their gap (a margin off each side), joined to the real ones.
    corners = {}
    new_streets = []
    for p, gap in chains:
        p = rdp(p, 3.0)
        length = sum(math.hypot(p[i + 1][0] - p[i][0], p[i + 1][1] - p[i][1]) for i in range(len(p) - 1))
        if length < 8.0:
            continue
        for end in (0, -1):
            hit = nearest_street(p[end])
            if hit and hit[1] > 0.5 and clear_line(p[end], hit[0]):
                q, _, i = hit
                cur = corners.get(i, [list(v) for v in streets[i]["pts"]])
                best = None
                for j in range(len(cur) - 1):
                    qq, dd, t = project(q, cur[j], cur[j + 1])
                    if best is None or dd < best[1]:
                        best = (qq, dd, j, t)
                qq, _, j, t = best
                if math.hypot(qq[0] - cur[j][0], qq[1] - cur[j][1]) < 1.0:
                    qq = tuple(cur[j])
                elif math.hypot(qq[0] - cur[j + 1][0], qq[1] - cur[j + 1][1]) < 1.0:
                    qq = tuple(cur[j + 1])
                else:
                    cur.insert(j + 1, [round(qq[0], 2), round(qq[1], 2)])
                corners[i] = cur
                qq = (round(qq[0], 2), round(qq[1], 2))
                p = [qq] + p if end == 0 else p + [qq]
        width = round(max(3.0, min(10.0, gap - 1.5)), 1)
        kind = "tertiary" if width >= 10.0 else ("residential" if width >= 6.0 else "living_street")
        new_streets.append({"pts": [list(v) for v in p], "width": width, "kind": kind, "name": "", "name_ar": ""})

    # Only the streets that reach the real ones, or a network of their own of some length: a lane
    # cut off in a yard goes.
    parent = {}

    def find(a):
        while parent.setdefault(a, a) != a:
            parent[a] = parent[parent[a]]
            a = parent[a]
        return a

    snap = lambda v: (round(v[0]), round(v[1]))
    for i, st in enumerate(new_streets):
        for v in st["pts"]:
            parent[find(("s", i))] = find(snap(v))
    reach = {}
    for i, st in enumerate(new_streets):
        r = find(("s", i))
        length = sum(math.hypot(st["pts"][k + 1][0] - st["pts"][k][0], st["pts"][k + 1][1] - st["pts"][k][1]) for k in range(len(st["pts"]) - 1))
        reach.setdefault(r, [0.0, False])
        reach[r][0] += length
    real_pts = {snap(v) for c in corners.values() for v in c}
    for i, st in enumerate(new_streets):
        if any(snap(v) in real_pts for v in st["pts"]):
            reach[find(("s", i))][1] = True
    new_streets = [st for i, st in enumerate(new_streets)
                   if reach[find(("s", i))][1] or reach[find(("s", i))][0] > 250.0]

    # The new buildings a new street runs through go (a footprint over a lane).
    nst_b = Buckets()
    for i, st in enumerate(new_streets):
        nst_b.add(i, st["pts"])
    before = len(new)
    new = [b for b in new if not crossed_by_street(b["poly"], [new_streets[i] for i in nst_b.near(b["poly"], 10.0)])]
    crossed = before - len(new)

    # A mosque in each MOSQUE_EVERY m square of the band that has none.
    have = set()
    for b in own:
        if b["kind"] in ("mosque", "worship"):
            c = centre(b["poly"])
            have.add((math.floor(c[0] / MOSQUE_EVERY), math.floor(c[1] / MOSQUE_EVERY)))
    best = {}
    for i, b in enumerate(new):
        a = area(b["poly"])
        if not 180.0 <= a <= 900.0:
            continue
        c = centre(b["poly"])
        cell = (math.floor(c[0] / MOSQUE_EVERY), math.floor(c[1] / MOSQUE_EVERY))
        if cell in have:
            continue
        if not nst_b.near(b["poly"], 12.0) and not st_b.near(b["poly"], 12.0):
            continue
        mid = ((cell[0] + 0.5) * MOSQUE_EVERY, (cell[1] + 0.5) * MOSQUE_EVERY)
        dd = math.hypot(c[0] - mid[0], c[1] - mid[1])
        if cell not in best or dd < best[cell][0]:
            best[cell] = (dd, i)
    for _, i in best.values():
        new[i]["kind"] = "mosque"
        new[i]["levels"] = 1
        new[i]["height"] = 9.0

    out = {"seed": "footprints", "size": [2 * G, 2 * G], "focus": FOCUS[city],
           "streets": new_streets, "buildings": new,
           "street_corners": {str(k): v for k, v in sorted(corners.items())}}
    path = ROOT / f"data/maps_grow/{city}.json"
    path.parent.mkdir(exist_ok=True)
    json.dump(out, open(path, "w", encoding="utf-8"), ensure_ascii=False, separators=(",", ":"))
    print(f"{city}: {len(new)} footprints added ({skipped} over the real map's buildings or streets, {crossed} under a new street), "
          f"{len(new_streets)} streets, {len(corners)} real streets joined, {len(best)} mosques, size {out['size']} m -> {path}")

    if plan:
        s = 0.5
        pim = Image.new("RGB", (int(2 * G * s), int(2 * G * s)), (238, 232, 216))
        pd = ImageDraw.Draw(pim)
        P = lambda q: ((q[0] + G) * s, (q[1] + G) * s)
        for b in own:
            pd.polygon([P(q) for q in b["poly"]], fill=(120, 100, 90))
        for b in new:
            pd.polygon([P(q) for q in b["poly"]], fill=(40, 120, 40) if b["kind"] == "mosque" else (150, 135, 110))
        for st in streets:
            pd.line([P(q) for q in (corners.get(streets.index(st)) or st["pts"])], fill=(190, 50, 50), width=1)
        for st in new_streets:
            pd.line([P(q) for q in st["pts"]], fill=(40, 70, 200), width=max(1, int(st["width"] * s)))
        pd.rectangle([P((-hw, -hh)), P((hw, hh))], outline=(0, 0, 0))
        pim.save(plan)


if __name__ == "__main__":
    main()
