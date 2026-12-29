"""The ground's height at every place of a district: the real heights, smoothed, the streets laid across
them level from side to side and no steeper than they may be.

Squares of 2 m in the playable part, 4 m as far as whole houses are drawn, 32 m to the edge of the map and
256 m to the horizon; each square two triangles, cut from its north-west corner to its south-east one, so
that the ground drawn, the ground collided with and height() are the same surface."""

import array
import gzip
import json
import math
import os

HEIGHTS = os.path.join(os.path.dirname(os.path.dirname(os.path.abspath(__file__))), "data", "heights")
# The steepest a street may run (metres up for each along), by its kind; None: a foot's way, which takes steps.
STEEPEST = {"trunk": 0.10, "primary": 0.12, "secondary": 0.13, "tertiary": 0.14, "residential": 0.17, "unclassified": 0.17, "living_street": 0.17, "service": 0.18}
FOOT = 0.52          # a stair's own steepest
STAIR_FROM = 0.18    # a lane steeper than this has steps
APART = 4.0          # between a street's known heights (metres)
SEA_FROM = 20000.0   # water larger than this is the sea (square metres)
QUAY = 2.2           # the least the land stands over it at its edge
WALL_FROM = 1.3      # a bank by a street steeper than this over WALL_OUT is held by a wall (metres)
WALL_OUT = 7.0
LAND = 0.012         # what the land's own height weighs beside a street's or a house's


def spline(t):
    """The four weights of a smooth curve through blurred samples (a cubic B-spline)."""
    u = 1.0 - t
    return u * u * u / 6.0, (3 * t * t * t - 6 * t * t + 4) / 6.0, (3 * u * u * u - 6 * u * u + 4) / 6.0, t * t * t / 6.0


class Real:
    """The real heights (Tools/cut_heights.py), in metres over the sea, at the map's own x and z."""

    def __init__(self, city, blur=1.0):
        with gzip.open(os.path.join(HEIGHTS, city + ".gz")) as f:
            head = json.loads(f.readline())
            body = f.read()
        self.kx, self.kz = 111320.0 * math.cos(math.radians(head["lat"])), 110540.0
        self.lat, self.lon = head["lat"] * 3600.0, head["lon"] * 3600.0
        at, self.grids = 0, []
        for name in ("fine", "far"):
            g = head[name]
            n = g["rows"] * g["columns"]
            a = array.array("h")
            a.frombytes(body[at:at + 2 * n])
            a.byteswap()
            at += 2 * n
            self.grids.append((g, self._blurred(list(map(float, a)), g["columns"], g["rows"], blur if name == "fine" else 0.5)))

    @staticmethod
    def _blurred(a, w, h, sigma):
        """(The radar saw roofs and trees as ground: a blur takes them off.)"""
        r = max(1, int(3 * sigma + 0.5))
        k = [math.exp(-0.5 * (i / sigma) ** 2) for i in range(-r, r + 1)]
        s = sum(k)
        k = [v / s for v in k]
        out = []
        for j in range(h):
            row = a[j * w:(j + 1) * w]
            row = [row[0]] * r + row + [row[-1]] * r
            out += [sum(k[q] * row[i + q] for q in range(2 * r + 1)) for i in range(w)]
        col = [out[i::w] for i in range(w)]
        for i in range(w):
            c = [col[i][0]] * r + col[i] + [col[i][-1]] * r
            col[i] = [sum(k[q] * c[j + q] for q in range(2 * r + 1)) for j in range(h)]
        return [col[i][j] for j in range(h) for i in range(w)]

    def at(self, x, z):
        g, a = self.grids[0]
        step, w = g["step"], g["columns"]
        c = (self.lon + x / self.kx * 3600.0 - g["west"]) / step
        r = (g["north"] - (self.lat - z / self.kz * 3600.0)) / step
        if not (1.0 <= c < w - 2 and 1.0 <= r < g["rows"] - 2):
            g, a = self.grids[1]
            step, w = g["step"], g["columns"]
            c = min(max((self.lon + x / self.kx * 3600.0 - g["west"]) / step, 1.0), w - 2.001)
            r = min(max((g["north"] - (self.lat - z / self.kz * 3600.0)) / step, 1.0), g["rows"] - 2.001)
        i, j = int(c), int(r)
        p, q = spline(c - i), spline(r - j)
        o = (j - 1) * w + i - 1
        return sum(q[m] * (p[0] * a[o + m * w] + p[1] * a[o + m * w + 1] + p[2] * a[o + m * w + 2] + p[3] * a[o + m * w + 3]) for m in range(4))


class Grid:
    """Heights at the corners of equal squares."""

    def __init__(self, x0, z0, nx, nz, cell):
        self.x0, self.z0, self.nx, self.nz, self.cell = x0, z0, nx, nz, cell      # squares each way
        self.x1, self.z1 = x0 + nx * cell, z0 + nz * cell
        self.h = array.array("d", bytes(8 * (nx + 1) * (nz + 1)))

    def holds(self, x, z):
        return self.x0 <= x < self.x1 and self.z0 <= z < self.z1

    def height(self, x, z):
        u, v = (x - self.x0) / self.cell, (z - self.z0) / self.cell
        i, j = min(max(int(u), 0), self.nx - 1), min(max(int(v), 0), self.nz - 1)
        u, v, k = u - i, v - j, j * (self.nx + 1) + i
        a, d = self.h[k], self.h[k + self.nx + 2]
        if u >= v:
            b = self.h[k + 1]
            return a + (b - a) * u + (d - b) * v
        b = self.h[k + self.nx + 1]
        return a + (d - b) * u + (b - a) * v

    def corners(self):
        for j in range(self.nz + 1):
            z = self.z0 + j * self.cell
            for i in range(self.nx + 1):
                yield j * (self.nx + 1) + i, self.x0 + i * self.cell, z


class Street:
    """One street as the ground knows it: its middle line in short pieces, and its height along it."""

    def __init__(self, number, kind, width, name, pts):
        self.number, self.kind, self.width, self.name = number, kind, width, name
        self.foot = kind not in STEEPEST
        self.steepest = STEEPEST.get(kind, FOOT)
        self.pts, self.at = [], []
        run = 0.0
        for k in range(len(pts) - 1):
            a, b = pts[k], pts[k + 1]
            long = math.hypot(b[0] - a[0], b[1] - a[1])
            if long < 0.01:
                continue
            n = max(1, int(math.ceil(long / APART)))
            for q in range(n):
                self.pts.append((a[0] + (b[0] - a[0]) * q / n, a[1] + (b[1] - a[1]) * q / n))
                self.at.append(run + long * q / n)
            run += long
        self.pts.append((pts[-1][0], pts[-1][1]))
        self.at.append(run)
        self.long = run
        self.h = []

    def slopes(self):
        return [(self.h[k + 1] - self.h[k]) / max(self.at[k + 1] - self.at[k], 0.01) for k in range(len(self.h) - 1)]


def near(p, a, b):
    """The nearest place to p on a-b: (how far along, 0 to 1; how far off)."""
    dx, dz = b[0] - a[0], b[1] - a[1]
    l2 = dx * dx + dz * dz
    t = 0.0 if l2 < 1e-9 else min(max(((p[0] - a[0]) * dx + (p[1] - a[1]) * dz) / l2, 0.0), 1.0)
    return t, math.hypot(p[0] - a[0] - dx * t, p[1] - a[1] - dz * t)


class Surface:
    REACH = 13.0          # a street bends the ground this far past its edge (metres)
    SIDE = 1.6            # and holds it level this far past it: the pavement
    YARD = 5.0            # a house draws the ground to its floor this far out

    def __init__(self, city, plan, middle, half, spec, open_to=None):
        """`plan`: data/maps/<city>.json. `middle`, `half`: the playable square (metres). `open_to(x, z)`: whether no
        house stands there (a retaining wall may)."""
        self.spec = spec
        self.real = Real(city, spec.get("blur", 1.0))
        self.datum, self.strength = spec["datum"], spec["strength"]
        cx, cz = (32.0 * round(c / 32.0) for c in middle)
        r0 = 32.0 * math.ceil((half + 12.0) / 32.0)
        r1 = r0 + 256.0
        self.middle = (cx, cz)
        self.grids = [Grid(cx - r, cz - r, int(2 * r / c), int(2 * r / c), c) for r, c in ((r0, 2.0), (r1, 4.0), (4096.0 + 32.0 * 8, 32.0), (256.0 * 60, 256.0))]
        # (The two coarse ones share corners with the finer: their own are multiples of the coarser square.)
        for k, c, on in ((2, 32.0, 256.0), (3, 256.0, 256.0)):
            n = self.grids[k].nx
            self.grids[k] = Grid(on * round((cx - n * c / 2) / on), on * round((cz - n * c / 2) / on), n, n, c)
        # The sea: the water that is no pool.
        self.sea = [w["poly"] for w in plan.get("water", ()) if abs(sum(p[0] * q[1] - q[0] * p[1] for p, q in zip(w["poly"], w["poly"][1:] + w["poly"][:1]))) > 2 * SEA_FROM]
        self.open = open_to or (lambda x, z: True)
        self.box = (cx - r1, cz - r1, cx + r1, cz + r1)
        self.streets = []
        for i, s in enumerate(plan["streets"]):
            pts = s["pts"]
            if any(self.box[0] - 60 < p[0] < self.box[2] + 60 and self.box[1] - 60 < p[1] < self.box[3] + 60 for p in pts):
                self.streets.append(Street(i, s["kind"], float(s["width"]), s.get("name_ar") or s.get("name") or "", pts))
        self._by = {}
        for s in self.streets:
            for p in s.pts:
                for i in (-1, 0, 1):
                    for j in (-1, 0, 1):
                        at = self._by.setdefault((int(p[0] // 16) + i, int(p[1] // 16) + j), [])
                        if s not in at[-1:]:
                            at.append(s)
        self._profiles()
        self._banks()
        self._lay()

    # ---- What the land does by itself
    def land(self, x, z):
        h = (self.real.at(x, z) - self.datum) * self.strength
        for f in self.spec.get("flats", ()):       # a square, a quay: level, or on its own slope
            d = math.hypot(x - f["at"][0], z - f["at"][1])
            if d < f["r"] + f["soft"]:
                k = min(max((f["r"] + f["soft"] - d) / f["soft"], 0.0), 1.0)
                k = k * k * (3 - 2 * k)
                h += (f["h"] - h) * k
        return h

    # ---- The streets' own heights
    def _profiles(self):
        """Each street's height along its middle: the land's, evened out, then no steeper than it may be.
        Streets that meet share the corner they meet at."""
        spot, h, want, joined, runs = {}, [], [], [], []
        for s in self.streets:
            run = []
            for p in s.pts:
                key = (round(p[0], 1), round(p[1], 1))
                if key not in spot:
                    spot[key] = len(h)
                    h.append(self.land(*p))
                    joined.append(0)
                run.append(spot[key])
            for i in run:
                joined[i] += 1
            runs.append(run)
        want = list(h)
        for turn in range(90):
            total, count = [0.0] * len(h), [0] * len(h)
            for run, s in zip(runs, self.streets):
                k = 0.10 if s.foot else 0.42
                for q in range(1, len(run) - 1):
                    a, b, c = run[q - 1], run[q], run[q + 1]
                    la, lc = s.at[q] - s.at[q - 1], s.at[q + 1] - s.at[q]
                    total[b] += k * ((h[a] * lc + h[c] * la) / (la + lc) - h[b])
                    count[b] += 1
            for i in range(len(h)):
                if count[i]:
                    h[i] += total[i] / count[i]
                h[i] += (want[i] - h[i]) * 0.05
        for turn in range(260):
            worst = 0.0
            for run, s in zip(runs, self.streets):
                for q in range(len(run) - 1):
                    a, b = run[q], run[q + 1]
                    if a == b:
                        continue
                    most = s.steepest * 0.97 * (s.at[q + 1] - s.at[q])
                    over = abs(h[b] - h[a]) - most
                    if over > 0:
                        worst = max(worst, over)
                        k = 0.5 * over if h[b] > h[a] else -0.5 * over
                        h[a] += k
                        h[b] -= k
            if worst < 0.01:
                break
        for run, s in zip(runs, self.streets):
            s.h = [h[i] for i in run]
        self.crossings = [joined[i] for i in range(len(h))]

    def _banks(self):
        """Which stretches of which street's sides are held by a wall: where the land beside climbs or falls away
        and no house stands in between. By street: {side: [a rise for each of its points, or None]}."""
        x0, z0, x1, z1 = self.grids[0].x0 + 4, self.grids[0].z0 + 4, self.grids[0].x1 - 4, self.grids[0].z1 - 4
        for s in self.streets:
            s.banks = {1: [None] * len(s.pts), -1: [None] * len(s.pts)}
            if s.long < 8.0:
                continue
            for q, p in enumerate(s.pts):
                if not (x0 < p[0] < x1 and z0 < p[1] < z1):
                    continue
                a, b = s.pts[max(q - 1, 0)], s.pts[min(q + 1, len(s.pts) - 1)]
                n = math.hypot(b[0] - a[0], b[1] - a[1]) or 1.0
                ox, oz = -(b[1] - a[1]) / n, (b[0] - a[0]) / n
                for side in (1, -1):
                    at = [(p[0] + ox * side * (s.width / 2 + e), p[1] + oz * side * (s.width / 2 + e)) for e in (self.SIDE - 0.3, self.SIDE + 1.5, self.SIDE + 3.5, WALL_OUT)]
                    if not all(self.open(*w) for w in at) or any(self._street_at(w, s) for w in at):
                        continue
                    rise = self.land(*at[-1]) - s.h[q]
                    if abs(rise) > WALL_FROM:
                        s.banks[side][q] = rise
            for side in (1, -1):        # (no wall of one post)
                b = s.banks[side]
                for q in range(len(b)):
                    if b[q] is not None and (q == 0 or b[q - 1] is None) and (q == len(b) - 1 or b[q + 1] is None):
                        b[q] = None

    def _street_at(self, p, but):
        """Whether another street runs there."""
        for t in self._by.get((int(p[0] // 16), int(p[1] // 16)), ()):
            if t is not but:
                for q in range(len(t.pts) - 1):
                    if near(p, t.pts[q], t.pts[q + 1])[1] < t.width / 2 + 1.0:
                        return True
        return False

    def _lay(self):
        """The corners' heights: each street's own inside it, the land's away from them, one easing into the other."""
        g0, g1, g2, g3 = self.grids
        for g in (g2, g3):
            for k, x, z in g.corners():
                g.h[k] = self.land(x, z)
        self.pulls = []
        self.off = []           # by grid: how far each corner is from the nearest street's edge (metres, less than 0: in it)
        for g in (g0, g1):
            n = len(g.h)
            top, low = array.array("d", bytes(8 * n)), array.array("d", bytes(8 * n))
            off = array.array("f", [99.0]) * n
            w = g.nx + 1
            for s in self.streets:
                half = s.width / 2.0
                reach = half + self.SIDE + self.REACH
                best = {}
                for q in range(len(s.pts) - 1):
                    a, b, ha, hb = s.pts[q], s.pts[q + 1], s.h[q], s.h[q + 1]
                    i0, i1 = max(0, int(math.ceil((min(a[0], b[0]) - reach - g.x0) / g.cell))), min(g.nx, int((max(a[0], b[0]) + reach - g.x0) / g.cell))
                    j0, j1 = max(0, int(math.ceil((min(a[1], b[1]) - reach - g.z0) / g.cell))), min(g.nz, int((max(a[1], b[1]) + reach - g.z0) / g.cell))
                    dx, dz = b[0] - a[0], b[1] - a[1]
                    l2 = max(dx * dx + dz * dz, 1e-9)
                    for j in range(j0, j1 + 1):
                        pz = g.z0 + j * g.cell - a[1]
                        for i in range(i0, i1 + 1):
                            px = g.x0 + i * g.cell - a[0]
                            t = (px * dx + pz * dz) / l2
                            t = 0.0 if t < 0 else 1.0 if t > 1 else t
                            ex, ez = px - dx * t, pz - dz * t
                            d = ex * ex + ez * ez
                            k = j * w + i
                            had = best.get(k)
                            if had is None or d < had[0]:
                                best[k] = (d, ha + (hb - ha) * t, q if t < 0.5 else q + 1, 1 if dx * ez - dz * ex > 0 else -1)
                side = half + self.SIDE
                for k, (d, h, q, hand) in best.items():
                    d = math.sqrt(d)
                    if d > reach:
                        continue
                    if d - half < off[k]:
                        off[k] = d - half
                    e = d - side
                    e = 0.0 if e < 0 else e
                    v = 1.0 - e / self.REACH
                    v = v * v / (e * e + 0.12)
                    if e > 0.6 and s.banks[hand][q] is not None:
                        v *= 0.02            # (past the wall the land is its own)
                    top[k] += v * h
                    low[k] += v
            land = array.array("d", (self.land(x, z) for _, x, z in g.corners()))
            for k in range(n):
                g.h[k] = (top[k] + LAND * land[k]) / (low[k] + LAND)
            self.off.append(off)
            self.pulls.append((top, low, land))
        self._seams()

    def bowls(self):
        """The ground under a theatre's seats lies below them: it was cut into the hill (places.py lays the seats)."""
        for b in self.spec.get("bowls", ()):
            for g in self.grids[:2]:
                for k, x, z in g.corners():
                    dx, dz = x - b["at"][0], z - b["at"][1]
                    r = math.hypot(dx, dz)
                    if r < b["out"] + 0.8 and dx * b["open"][0] + dz * b["open"][1] < 4.0:
                        g.h[k] = min(g.h[k], b["h"] - (0.02 if r < b["in"] - 1.5 else 0.6)) if r > b["in"] - 1.5 else b["h"] - 0.02
        self._seams()

    def shore(self):
        """The sea's bed, and the quay's edge over it. Last of all, over what the streets and houses asked for."""
        if not self.sea:
            return
        for g in self.grids:
            w = g.nx + 1
            wet = bytearray(len(g.h))
            for poly in self.sea:
                for j in range(g.nz + 1):
                    z = g.z0 + j * g.cell + 0.01
                    cut = sorted(a[0] + (z - a[1]) * (b[0] - a[0]) / (b[1] - a[1]) for a, b in zip(poly, poly[1:] + poly[:1]) if (a[1] > z) != (b[1] > z))
                    for q in range(0, len(cut) - 1, 2):
                        i0, i1 = max(0, int(math.ceil((cut[q] - g.x0) / g.cell))), min(g.nx, int((cut[q + 1] - g.x0) / g.cell))
                        for i in range(i0, i1 + 1):
                            wet[j * w + i] = 1
            for k in range(len(g.h)):
                if wet[k]:
                    g.h[k] = -3.0
                elif g.h[k] < QUAY:
                    g.h[k] = QUAY
        self._seams()

    def terraces(self, houses):
        """The ground by a house's walls drawn to its floor, away from the streets: yards and terraces, which
        leave the slope to the walls between them. After Plan.stand()."""
        for g, (top, low, land) in zip(self.grids[:2], self.pulls):
            w, r = g.nx + 1, self.YARD
            for h in houses:
                if h.box[2] < g.x0 - r or h.box[0] > g.x1 + r or h.box[3] < g.z0 - r or h.box[1] > g.z1 + r:
                    continue
                best = {}
                for a, b, long, d, _ in h.edges():
                    i0, i1 = max(0, int(math.ceil((min(a[0], b[0]) - r - g.x0) / g.cell))), min(g.nx, int((max(a[0], b[0]) + r - g.x0) / g.cell))
                    j0, j1 = max(0, int(math.ceil((min(a[1], b[1]) - r - g.z0) / g.cell))), min(g.nz, int((max(a[1], b[1]) + r - g.z0) / g.cell))
                    for j in range(j0, j1 + 1):
                        pz = g.z0 + j * g.cell - a[1]
                        for i in range(i0, i1 + 1):
                            px = g.x0 + i * g.cell - a[0]
                            t = min(max(px * d[0] + pz * d[1], 0.0), long)
                            e = (px - d[0] * t) ** 2 + (pz - d[1] * t) ** 2
                            k = j * w + i
                            if e < r * r and e < best.get(k, 1e9):
                                best[k] = e
                for k, e in best.items():
                    v = 1.0 - math.sqrt(e) / r
                    v = (0.45 if h.door else 0.12) * v * v / (e + 0.6)
                    top[k] += v * h.floor
                    low[k] += v
            for k in range(len(g.h)):
                g.h[k] = (top[k] + LAND * land[k]) / (low[k] + LAND)
        self._seams()

    def _seams(self):
        g0, g1, g2, g3 = self.grids
        # Along each finer grid's rim its corners lie on the coarser one's faces: no crack between the two.
        for fine, coarse in ((g0, g1), (g1, g2), (g2, g3)):
            w = fine.nx + 1
            for k, x, z in fine.corners():
                i, j = k % w, k // w
                if i in (0, fine.nx) or j in (0, fine.nz):
                    fine.h[k] = coarse.height(x, z)

    def grid_at(self, x, z):
        for g in self.grids:
            if g.holds(x, z):
                return g
        return self.grids[-1]

    def height(self, x, z):
        return self.grid_at(x, z).height(x, z)

    def tilt(self, x, z, reach=1.6):
        """The ground's normal there, over a car's length."""
        dx = (self.height(x + reach, z) - self.height(x - reach, z)) / (2 * reach)
        dz = (self.height(x, z + reach) - self.height(x, z - reach)) / (2 * reach)
        n = math.sqrt(dx * dx + dz * dz + 1)
        return -dx / n, 1 / n, -dz / n
