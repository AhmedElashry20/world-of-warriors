"""What a district's ground looks like from above, in cells of half a metre: houses, roads, what stands there
already, and what has to stay open. The rules' metres; x and z; a turn of 0 looks along +z. Plain Python: it runs
in the editor too (layout.py lays the streets' things out on it)."""

import array
import json
import math
import os

CELL = 0.5
HOUSE, ROAD, WAY, TAKEN, OPEN, LAWN = 1, 2, 4, 8, 16, 32       # a wall or water; a road's surface; its clear middle; something stands there; must stay open; watered grass
QUIET = ("mosque", "worship")                        # closed, and nothing is put against them

# What the old kit left lying about that this one does better: told by the picture on it.
REPLACED = ("trashbag",)


def turned(dx, dz):
    """The turn (degrees) of a thing that looks along (dx, dz)."""
    return math.degrees(math.atan2(dx, dz))


class Ground:
    def __init__(self, name, cities, plan, margin=30.0):
        self.name = name
        self.folder = os.path.join(cities, name)
        with open(os.path.join(self.folder, "city.json"), encoding="utf-8") as f:
            self.city = json.load(f)
        path = plan
        self.map = {"buildings": [], "streets": [], "water": []}
        if os.path.exists(path):
            with open(path, encoding="utf-8") as f:
                self.map.update(json.load(f))
        (cx, cz), (hx, hz) = self.city["play"]["centre"], self.city["play"]["half"]
        sx, sz = self.city["size"][0] / 2.0, self.city["size"][1] / 2.0
        self.play = (max(cx - hx, -sx), min(cx + hx, sx), max(cz - hz, -sz), min(cz + hz, sz))
        self.x0, self.z0 = self.play[0] - margin, self.play[2] - margin
        self.nx = int((self.play[1] - self.play[0] + 2 * margin) / CELL) + 1
        self.nz = int((self.play[3] - self.play[2] + 2 * margin) / CELL) + 1
        self.g = bytearray(self.nx * self.nz)
        self.whose = array.array("h", [-1]) * (self.nx * self.nz)
        self.mark = tuple(self.city["landmark"]["at"])
        self.houses, self.edges = [], []
        self._houses()
        self._roads()
        self._openings()
        self._standing()
        self._open()
        self._lawns()

    def within(self, x, z, margin=0.0):
        return self.play[0] - margin < x < self.play[1] + margin and self.play[2] - margin < z < self.play[3] + margin

    # ---- Filling

    def fill(self, poly, bit, whose=None):
        """Every cell whose middle lies in the outline."""
        n = len(poly)
        zs = [p[1] for p in poly]
        for j in range(max(0, int((min(zs) - self.z0) / CELL)), min(self.nz, int((max(zs) - self.z0) / CELL) + 2)):
            z = self.z0 + (j + 0.5) * CELL
            cuts = []
            for k in range(n):
                (ax, az), (bx, bz) = poly[k], poly[(k + 1) % n]
                if (az > z) != (bz > z):
                    cuts.append(ax + (z - az) / (bz - az) * (bx - ax))
            cuts.sort()
            for a, b in zip(cuts[::2], cuts[1::2]):
                i0, i1 = max(0, int(math.ceil((a - self.x0) / CELL - 0.5))), min(self.nx - 1, int(math.floor((b - self.x0) / CELL - 0.5)))
                for q in range(j * self.nx + i0, j * self.nx + i1 + 1):
                    self.g[q] |= bit
                    if whose is not None:
                        self.whose[q] = whose

    @staticmethod
    def corners(x, z, yaw, w, d):
        s, c = math.sin(math.radians(yaw)), math.cos(math.radians(yaw))
        return [(x + a * c + b * s, z - a * s + b * c) for a, b in ((-w / 2, -d / 2), (w / 2, -d / 2), (w / 2, d / 2), (-w / 2, d / 2))]

    def box(self, x, z, yaw, w, d, bit):
        self.fill(self.corners(x, z, yaw, w, d), bit)

    def disc(self, x, z, r, bit):
        for j in range(max(0, int((z - r - self.z0) / CELL)), min(self.nz, int((z + r - self.z0) / CELL) + 1)):
            for i in range(max(0, int((x - r - self.x0) / CELL)), min(self.nx, int((x + r - self.x0) / CELL) + 1)):
                if (self.x0 + (i + 0.5) * CELL - x) ** 2 + (self.z0 + (j + 0.5) * CELL - z) ** 2 <= r * r:
                    self.g[j * self.nx + i] |= bit

    def at(self, x, z):
        i, j = int((x - self.x0) / CELL), int((z - self.z0) / CELL)
        return self.g[j * self.nx + i] if 0 <= i < self.nx and 0 <= j < self.nz else HOUSE

    def free(self, x, z, yaw, w, d, bits):
        """None of `bits` anywhere under a box."""
        s, c = math.sin(math.radians(yaw)), math.cos(math.radians(yaw))
        nw, nd = max(1, int(w / 0.4)), max(1, int(d / 0.4))
        for a in range(nw + 1):
            u = (a / nw - 0.5) * w
            for b in range(nd + 1):
                v = (b / nd - 0.5) * d
                if self.at(x + u * c + v * s, z - u * s + v * c) & bits:
                    return False
        return True

    # ---- What is there

    def _water(self):
        """The sea, the creek, the river as they are drawn (the map's own outlines hold only some of them: cars
        stood on Deira's creek). A bridge's road stays what it is."""
        path = os.path.join(self.folder, "city.bin")
        if not os.path.exists(path) or not any(m["kind"] == "city_water" for m in self.city["materials"]):
            return
        import dry_land
        x1, z1 = self.x0 + self.nx * CELL, self.z0 + self.nz * CELL
        with open(path, "rb") as f:
            for mesh, s, at in dry_land._sections(self.city, lambda kind: kind == "city_water"):
                v, i = dry_land._read(f, s["at"], "f", s["vertices"] * 3), dry_land._read(f, at, "i", s["indices"])
                ox, _, oz = mesh["origin"]
                for k in range(0, len(i), 3):
                    p = [(v[3 * q] + ox, v[3 * q + 2] + oz) for q in i[k:k + 3]]
                    if max(a[0] for a in p) > self.x0 and min(a[0] for a in p) < x1 and max(a[1] for a in p) > self.z0 and min(a[1] for a in p) < z1:
                        self.fill(p, HOUSE)

    def _lawns(self):
        """The parks' grass as it is drawn: green in its corners' colours, flat, near the ground. Nobody parks there."""
        path = os.path.join(self.folder, "city.bin")
        if not os.path.exists(path) or not any(m["kind"] == "corniche" for m in self.city["materials"]):
            return
        import dry_land
        with open(path, "rb") as f:
            for mesh, s, at in dry_land._sections(self.city, lambda kind: kind == "corniche"):
                n = s["vertices"]
                v, i, c = dry_land._read(f, s["at"], "f", n * 3), dry_land._read(f, at, "i", s["indices"]), dry_land._read(f, s["at"] + n * 40, "B", n * 4)
                ox, _, oz = mesh["origin"]
                for k in range(0, len(i), 3):
                    a, b, d = i[k:k + 3]
                    if c[4 * a + 1] > c[4 * a] * 1.15 and c[4 * a + 1] > c[4 * a + 2] * 1.15 and max(v[3 * q + 1] for q in (a, b, d)) < 0.3:
                        self.fill([(v[3 * q] + ox, v[3 * q + 2] + oz) for q in (a, b, d)], LAWN)

    def _houses(self):
        for w in self.map.get("water", []):
            poly = w["poly"] if isinstance(w, dict) and "poly" in w else w if isinstance(w, list) else None
            if poly and len(poly) > 2:
                self.fill([(p[0], p[1]) for p in poly], HOUSE)
        self._water()
        for b in self.map["buildings"]:
            poly = [(p[0], p[1]) for p in b["poly"]]
            if len(poly) < 3 or not any(self.within(x, z, 40) for x, z in poly):
                continue
            if poly[0] == poly[-1]:
                poly.pop()
            area = sum(a[0] * c[1] - c[0] * a[1] for a, c in zip(poly, poly[1:] + poly[:1])) / 2
            if area < 0:
                poly.reverse()
            h = len(self.houses)
            self.houses.append(dict(poly=poly, height=b["height"], kind=b["kind"], name=b.get("name", ""), ar=b.get("name_ar", "")))
            self.fill(poly, HOUSE, h)
            for k in range(len(poly)):
                (ax, az), (cx, cz) = poly[k], poly[(k + 1) % len(poly)]
                run = math.hypot(cx - ax, cz - az)
                if run > 0.6:
                    ux, uz = (cx - ax) / run, (cz - az) / run
                    self.edges.append(dict(a=(ax, az), u=(ux, uz), n=(uz, -ux), run=run, height=b["height"], kind=b["kind"], house=h, holes=[]))
            if b["kind"] in QUIET:
                for (ax, az), (cx, cz) in zip(poly, poly[1:] + poly[:1]):
                    run = math.hypot(cx - ax, cz - az)
                    if run > 0.1:
                        self.box((ax + cx) / 2, (az + cz) / 2, turned(cz - az, ax - cx), run + 5, 5, OPEN)
        # (Which edges lie in each square of eight metres, for looking one up from a place.)
        self.near = {}
        for e in self.edges:
            for k in range(int(e["run"] / 4) + 2):
                t = min(e["run"], k * 4.0)
                self.near.setdefault((int((e["a"][0] + e["u"][0] * t) // 8), int((e["a"][1] + e["u"][1] * t) // 8)), {})[id(e)] = e

    def _roads(self):
        self.streets = []
        for s in self.map["streets"]:
            pts = [(p[0], p[1]) for p in s["pts"]]
            if not any(self.within(x, z, 40) for x, z in pts):
                # (A long straight one may cross the ground without a point on it.)
                if not any(self.within((a[0] + b[0]) / 2, (a[1] + b[1]) / 2, 40) for a, b in zip(pts, pts[1:])):
                    continue
            kind, w = s["kind"], s["width"]
            fast = kind.split("_")[0] in ("motorway", "trunk", "primary", "secondary", "tertiary")
            clear = w / 2 - 2.3 if fast or w >= 9 else 1.35 if w >= 6 else 0.95
            if kind == "steps":
                clear = w / 2 + 0.4
            for a, b in zip(pts, pts[1:]):
                run = math.hypot(b[0] - a[0], b[1] - a[1])
                if run < 0.05:
                    continue
                yaw, mid = turned(b[0] - a[0], b[1] - a[1]), ((a[0] + b[0]) / 2, (a[1] + b[1]) / 2)
                self.box(*mid, yaw, w, run + 0.5, ROAD)
                self.box(*mid, yaw, clear * 2, run + 1.0, WAY)
            for p in pts:
                self.disc(*p, w / 2, ROAD)
                self.disc(*p, clear, WAY)
            self.streets.append(dict(pts=pts, kind=kind, w=w, clear=clear, fast=fast, name=s.get("name", ""), ar=s.get("name_ar", "")))

    def _find(self, x, z, reach):
        """The wall nearest a place, how far, and where along it."""
        best = (reach, None, 0.0)
        qx, qz = int(x // 8), int(z // 8)
        seen = {}
        for i in (-1, 0, 1):
            for j in (-1, 0, 1):
                seen.update(self.near.get((qx + i, qz + j), {}))
        for e in seen.values():
            t = (x - e["a"][0]) * e["u"][0] + (z - e["a"][1]) * e["u"][1]
            if -0.3 < t < e["run"] + 0.3:
                d = abs((x - e["a"][0]) * e["n"][0] + (z - e["a"][1]) * e["n"][1])
                if d < best[0]:
                    best = (d, e, t)
        return best

    def _openings(self):
        """Where each wall has its windows and doors: from the fronts' own record when there is one
        (Import/Cities/<name>/fronts.json), else from the shapes of the city's openings."""
        path = os.path.join(self.folder, "fronts.json")
        self.doors = []
        if os.path.exists(path):
            with open(path, encoding="utf-8") as f:
                d = json.load(f)
            for b in d["buildings"]:
                poly = b["poly"]
                for o in b["openings"]:
                    p, q = poly[o["edge"]], poly[(o["edge"] + 1) % len(poly)]
                    run = math.hypot(q[0] - p[0], q[1] - p[1]) or 1.0
                    x, z = p[0] + (q[0] - p[0]) * o["t"] / run, p[1] + (q[1] - p[1]) * o["t"] / run
                    if self.within(x, z, 5):
                        self._hole(x, z, o["w"], o["y"], o["y"] + o["h"], o["what"] in ("door", "portal"))
        else:
            self._holes_drawn()
        # A house's carved door leaf is a prop of its own.
        for mesh, at in self.props("fronts"):
            for p in at:
                if self.within(p[0], p[2], 5):
                    self._hole(p[0], p[2], 1.2, 0.0, 2.3, True)

    def _hole(self, x, z, w, y0, y1, door):
        _, e, t = self._find(x, z, 0.9)
        if e is None:
            return
        e["holes"].append((t - w / 2, t + w / 2, y0, y1, door))
        if door and y0 < 1.0:
            wx, wz = e["a"][0] + e["u"][0] * t, e["a"][1] + e["u"][1] * t
            self.doors.append((wx, wz, e["n"][0], e["n"][1]))
            self.box(wx + e["n"][0] * 1.1, wz + e["n"][1] * 1.1, turned(*e["n"]), max(w, 1.0) + 0.7, 2.4, OPEN)

    def _holes_drawn(self):
        kinds = {i for i, m in enumerate(self.city["materials"]) if m["kind"] in ("openings", "own_fronts", "souq_shops", "shop_shutters", "shop_signs", "lit_windows")}
        with open(os.path.join(self.folder, "city.bin"), "rb") as f:
            for m in self.city["meshes"]:
                o = m.get("origin")
                if not o or not self.within(o[0], o[2], 26):
                    continue
                for s in m["sections"]:
                    if s["material"] not in kinds:
                        continue
                    f.seek(s["at"])
                    v = array.array("f")
                    v.frombytes(f.read(12 * s["vertices"]))
                    done = set()
                    for k in range(0, len(v) - 11, 12):
                        x, y, z = (v[k] + v[k + 6]) / 2, (v[k + 1] + v[k + 7]) / 2, (v[k + 2] + v[k + 8]) / 2
                        h, w = abs(v[k + 1] - v[k + 7]), math.hypot(v[k] - v[k + 6], v[k + 2] - v[k + 8])
                        if w < 0.35 or h < 0.35 or w > 6 or y > 14:
                            continue
                        key = (int(x * 3), int(y * 2), int(z * 3))
                        if key in done:
                            continue
                        done.add(key)
                        self._hole(x + o[0], z + o[2], w, y - h / 2, y + h / 2, False)

    def bands(self):
        """The painted bands over the drawn shops' windows that nobody's name stands on: [(x, y, z, width)]. All of them,
        named or not, are in self.boards after this: [(x, y, z, width, height)]."""
        self.boards = []
        looks = {i: m["kind"] for i, m in enumerate(self.city["materials"]) if m["kind"] in ("openings", "souq_shops", "shop_signs")}
        bands, named = {}, []
        with open(os.path.join(self.folder, "city.bin"), "rb") as f:
            for m in self.city["meshes"]:
                o = m.get("origin")
                if not o or not self.within(o[0], o[2], 26):
                    continue
                for s in m["sections"]:
                    if s["material"] not in looks:
                        continue
                    f.seek(s["at"])
                    v = array.array("f")
                    v.frombytes(f.read(12 * s["vertices"]))
                    for k in range(0, len(v) - 11, 12):
                        xs, ys, zs = v[k:k + 12:3], v[k + 1:k + 12:3], v[k + 2:k + 12:3]
                        h, w, y = max(ys) - min(ys), math.hypot(max(xs) - min(xs), max(zs) - min(zs)), (max(ys) + min(ys)) / 2
                        if not 2.7 < y < 4.4 or not 0.4 < h < 0.75:
                            continue
                        x, z = sum(xs) / 4 + o[0], sum(zs) / 4 + o[2]
                        self.boards.append((x, y, z, w, h))
                        if looks[s["material"]] != "openings":
                            named.append((x, y, z))
                        elif w > 2.7:
                            bands[(int(x * 2), int(y * 2), int(z * 2))] = (x, y, z, w)
        near = {}
        for x, y, z in named:
            near.setdefault((int(x // 4), int(z // 4)), []).append((x, z))
        return [b for b in bands.values() if not any(math.hypot(p[0] - b[0], p[1] - b[2]) < 1.9
            for i in (-1, 0, 1) for j in (-1, 0, 1) for p in near.get((int(b[0] // 4) + i, int(b[2] // 4) + j), ()))]

    def props(self, picture):
        """[(mesh, [(x, y, z)])] of the district's props that wear a picture whose path holds `picture`."""
        looks = {i for i, m in enumerate(self.city["materials"]) if any(picture in str(t) for t in m["textures"].values()) or picture == m.get("name")}
        dressed = {m["name"] for m in self.city["meshes"] if any(s["material"] in looks for s in m["sections"])}
        out = []
        with open(os.path.join(self.folder, "city.bin"), "rb") as f:
            for i in self.city["instances"]:
                if i["mesh"] in dressed:
                    f.seek(i["at"])
                    a = array.array("f")
                    a.frombytes(f.read(80 * i["count"]))
                    out.append((i["mesh"], [(a[k + 9], a[k + 10], a[k + 11]) for k in range(0, len(a), 20)]))
        return out

    def _wares(self):
        """The old carts and stalls: the props of the wares' picture that are as big as one."""
        looks = {i for i, m in enumerate(self.city["materials"]) if m["kind"] == "own_wares"}
        big = set()
        with open(os.path.join(self.folder, "city.bin"), "rb") as f:
            props = {i["mesh"] for i in self.city["instances"]}
            for m in self.city["meshes"]:
                if m["name"] in props and any(s["material"] in looks for s in m["sections"]):
                    v = array.array("f")
                    for s in m["sections"]:
                        f.seek(s["at"])
                        v.frombytes(f.read(12 * s["vertices"]))
                    size = [max(v[k::3]) - min(v[k::3]) for k in range(3)]
                    if max(size[0], size[2]) > 1.35 and size[1] < 3.2 and max(size) < 4.0 and min(v[1::3]) > -0.4:
                        big.add(m["name"])
        return big

    def _standing(self):
        """What already stands about; `gone`: what of it the streets' own things take the place of."""
        self.gone = {}
        wares = self._wares()
        for picture in REPLACED:
            for mesh, at in self.props(picture):
                self.gone[mesh] = at
        for i in self.city["instances"]:
            if i["mesh"] in wares:
                with open(os.path.join(self.folder, "city.bin"), "rb") as f:
                    f.seek(i["at"])
                    a = array.array("f")
                    a.frombytes(f.read(80 * i["count"]))
                at = [(a[k + 9], a[k + 10], a[k + 11]) for k in range(0, len(a), 20)]
                if sum(p[1] > 2.5 for p in at) * 4 < len(at):       # (not the tanks on the roofs)
                    self.gone[i["mesh"]] = at
        lost = {}
        for at in self.gone.values():
            for p in at:
                lost.setdefault((int(p[0] // 4), int(p[2] // 4)), []).append(p)
        c = self.city["colliders"]
        with open(os.path.join(self.folder, "city.bin"), "rb") as f:
            f.seek(c["boxes_at"])
            a = array.array("f")
            a.frombytes(f.read(48 * c["boxes"]))
        for k in range(0, len(a), 12):
            x, y, z = a[k + 9], a[k + 10], a[k + 11]
            tall = abs(a[k + 1]) + abs(a[k + 4]) + abs(a[k + 7])
            if not self.within(x, z, 20) or y + tall / 2 < 0.3 or y - tall / 2 > 2.2:
                continue
            w, d = math.hypot(a[k], a[k + 2]), math.hypot(a[k + 6], a[k + 8])
            if max(w, d) > 40:
                continue
            if max(w, d) < 3.0 and any(math.hypot(p[0] - x, p[2] - z) < 1.0 for i in (-1, 0, 1) for j in (-1, 0, 1) for p in lost.get((int(x // 4) + i, int(z // 4) + j), ())):
                continue
            self.box(x, z, turned(a[k + 6], a[k + 8]), w + 0.3, d + 0.3, TAKEN)

    def _open(self):
        """What must stay open: where soldiers start and walk, and the loot."""
        for p in self.city["streets"]:
            if self.within(p[0], p[2], 5):
                self.disc(p[0], p[2], 1.0, OPEN)
        for side in self.city["landmark"].get("sides", []) + [self.city.get("spawns") or []]:
            for p in side:
                if isinstance(p, (list, tuple)) and len(p) >= 3 and isinstance(p[0], (int, float)):
                    self.disc(p[0], p[2], 1.6, OPEN)
        for p in self.city["loot"]:
            if self.within(p[0], p[2], 5) and p[1] < 1.5:
                self.disc(p[0], p[2], 0.8, OPEN)

    # ---- Looking along the ground

    def wall(self, x, z, dx, dz, reach):
        """The first house's wall from a place along a way: (how far, its edge, where along it) or None."""
        t = 0.0
        while t < reach:
            i, j = int((x + dx * t - self.x0) / CELL), int((z + dz * t - self.z0) / CELL)
            if not (0 <= i < self.nx and 0 <= j < self.nz):
                return None
            h = self.whose[j * self.nx + i]
            if h >= 0:
                break
            if self.g[j * self.nx + i] & HOUSE:
                return None
            t += 0.25
        else:
            return None
        poly = self.houses[h]["poly"]
        best = None
        for e in self.house_edges(h):
            down = dx * e["n"][0] + dz * e["n"][1]
            if down > -0.2:
                continue
            q = ((e["a"][0] - x) * e["n"][0] + (e["a"][1] - z) * e["n"][1]) / down
            along = (x + dx * q - e["a"][0]) * e["u"][0] + (z + dz * q - e["a"][1]) * e["u"][1]
            if -0.05 <= q < reach + 1 and 0 <= along <= e["run"] and (best is None or q < best[0]):
                best = (q, e, along)
        return best if poly else None

    def house_edges(self, h):
        if not hasattr(self, "_by_house"):
            self._by_house = {}
            for e in self.edges:
                self._by_house.setdefault(e["house"], []).append(e)
        return self._by_house.get(h, [])
