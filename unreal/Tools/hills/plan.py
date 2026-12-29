"""The houses of a district's plan: which one a point belongs to, and how high each one's floor stands."""

import array
import math

NEAR = 1.75          # what hangs on a wall, a balcony or an awning, stands out no further than this (metres)
CELL = 0.5           # the squares a house is looked up by
FLOOR_AT = 0.6       # a house's floor: this share of the ground along its street walls lies under it
STEP_IN = 0.02       # and its floor is this much over its doorstep
NOBODY = -1


class House:
    def __init__(self, number, b):
        self.number, self.kind, self.name = number, b["kind"], b.get("name_ar") or b.get("name") or ""
        self.poly = [(float(p[0]), float(p[1])) for p in b["poly"]]
        self.height, self.storeys = float(b["height"]), int(b["levels"])
        area = sum(p[0] * q[1] - q[0] * p[1] for p, q in zip(self.poly, self.poly[1:] + self.poly[:1]))
        self.way = 1.0 if area > 0 else -1.0
        self.area = abs(area) / 2
        x, z = [p[0] for p in self.poly], [p[1] for p in self.poly]
        self.box = (min(x), min(z), max(x), max(z))
        self.middle = ((self.box[0] + self.box[2]) / 2, (self.box[1] + self.box[3]) / 2)
        self.door = None          # an open house's: (x, z), the middle of its doorway
        self.floor = 0.0
        self.low = self.high = 0.0      # the ground along its walls

    def edges(self):
        """(from, to, long, along, outwards) of each wall."""
        n = len(self.poly)
        for k in range(n):
            a, b = self.poly[k], self.poly[(k + 1) % n]
            long = math.hypot(b[0] - a[0], b[1] - a[1])
            if long > 0.05:
                d = ((b[0] - a[0]) / long, (b[1] - a[1]) / long)
                yield a, b, long, d, (d[1] * self.way, -d[0] * self.way)


def inside(poly, x, z):
    r, j = False, len(poly) - 1
    for i in range(len(poly)):
        a, b = poly[i], poly[j]
        if (a[1] > z) != (b[1] > z) and x < (b[0] - a[0]) * (z - a[1]) / (b[1] - a[1]) + a[0]:
            r = not r
        j = i
    return r


class Plan:
    def __init__(self, plan, box):
        """`box`: the part (x0, z0, x1, z1) where a point's house is known to half a metre."""
        self.houses = [House(k, b) for k, b in enumerate(plan["buildings"])]
        self.box = box
        self.w, self.d = int((box[2] - box[0]) / CELL), int((box[3] - box[1]) / CELL)
        self.of = array.array("i", [NOBODY]) * (self.w * self.d)
        self.rooms = {}
        for h in self.houses:
            for i in range(int(h.box[0] // 16), int(h.box[2] // 16) + 1):
                for j in range(int(h.box[1] // 16), int(h.box[3] // 16) + 1):
                    self.rooms.setdefault((i, j), []).append(h.number)
        self.here = [h for h in self.houses if h.box[2] > box[0] and h.box[0] < box[2] and h.box[3] > box[1] and h.box[1] < box[3]]
        self._around()
        for h in self.here:
            self._fill(h)

    def _fill(self, h):
        x0, z0 = self.box[0], self.box[1]
        poly = h.poly
        for j in range(max(0, int((h.box[1] - z0) / CELL)), min(self.d, int((h.box[3] - z0) / CELL) + 1)):
            z = z0 + (j + 0.5) * CELL
            cut = sorted(a[0] + (z - a[1]) * (b[0] - a[0]) / (b[1] - a[1]) for a, b in zip(poly, poly[1:] + poly[:1]) if (a[1] > z) != (b[1] > z))
            for q in range(0, len(cut) - 1, 2):
                i0, i1 = max(0, int(math.ceil((cut[q] - x0) / CELL - 0.5))), min(self.w, int(math.floor((cut[q + 1] - x0) / CELL - 0.5)) + 1)
                if i1 > i0:
                    self.of[j * self.w + i0:j * self.w + i1] = array.array("i", [h.number]) * (i1 - i0)

    def _around(self):
        """Out from each wall as far as things hang on it: the nearest house's."""
        best = {}
        x0, z0, w = self.box[0], self.box[1], self.w
        for h in self.here:
            for a, b, long, d, _ in h.edges():
                i0, i1 = max(0, int((min(a[0], b[0]) - NEAR - x0) / CELL)), min(w - 1, int((max(a[0], b[0]) + NEAR - x0) / CELL))
                j0, j1 = max(0, int((min(a[1], b[1]) - NEAR - z0) / CELL)), min(self.d - 1, int((max(a[1], b[1]) + NEAR - z0) / CELL))
                for j in range(j0, j1 + 1):
                    pz = z0 + (j + 0.5) * CELL - a[1]
                    for i in range(i0, i1 + 1):
                        px = x0 + (i + 0.5) * CELL - a[0]
                        t = min(max(px * d[0] + pz * d[1], 0.0), long)
                        e = (px - d[0] * t) ** 2 + (pz - d[1] * t) ** 2
                        if e < NEAR * NEAR:
                            k = j * w + i
                            had = best.get(k)
                            if had is None or e < had[0]:
                                best[k] = (e, h.number)
        for k, (_, n) in best.items():
            self.of[k] = n

    def at(self, x, z):
        """The house whose outline holds the point, or whose wall it is close to (NOBODY: neither)."""
        i, j = int((x - self.box[0]) / CELL), int((z - self.box[1]) / CELL)
        if 0 <= i < self.w and 0 <= j < self.d and x >= self.box[0] and z >= self.box[1]:
            return self.of[j * self.w + i]
        return self.within(x, z)

    def within(self, x, z):
        """The house whose outline holds the point."""
        for n in self.rooms.get((int(x // 16), int(z // 16)), ()):
            h = self.houses[n]
            if h.box[0] <= x <= h.box[2] and h.box[1] <= z <= h.box[3] and inside(h.poly, x, z):
                return n
        return NOBODY

    def stand(self, surface):
        """Sets every house's floor: an open one's at its door, any other's where most of its street walls meet the ground."""
        g0, g1 = surface.grids[:2]
        for h in self.houses:
            near = h.box[2] > self.box[0] and h.box[0] < self.box[2] and h.box[3] > self.box[1] and h.box[1] < self.box[3]
            seen, lo, hi = [], 1e9, -1e9
            for a, b, long, d, out in h.edges():
                n = max(1, int(long / (2.0 if near else 12.0)))
                for q in range(n + 1):
                    x, z = a[0] + d[0] * long * q / n + out[0] * 0.7, a[1] + d[1] * long * q / n + out[1] * 0.7
                    y = surface.height(x, z)
                    lo, hi = min(lo, y), max(hi, y)
                    weight = long / (n + 1)
                    if near and self.at(x + out[0] * 0.6, z + out[1] * 0.6) not in (NOBODY, h.number):
                        weight *= 0.05          # (a wall with a neighbour against it)
                    elif near:
                        g, off = (g0, surface.off[0]) if g0.holds(x, z) else (g1, surface.off[1])
                        i, j = int((x - g.x0) / g.cell + 0.5), int((z - g.z0) / g.cell + 0.5)
                        k = min(max(j, 0), g.nz) * (g.nx + 1) + min(max(i, 0), g.nx)
                        weight *= 4.0 if off[k] < 3.5 else 1.0
                    seen.append((y, weight))
            h.low, h.high = lo, hi
            if h.door:
                h.floor = surface.height(*h.door) + STEP_IN
                continue
            seen.sort()
            left = FLOOR_AT * sum(w for _, w in seen)
            for y, w in seen:
                left -= w
                if left <= 0:
                    h.floor = y + STEP_IN
                    break


def doors(plan, faces):
    """Finds the open houses' doorways in the collision's faces: the lintel over one is 1.2 m wide, its foot at 2.3 m
    (city_map.gd _extrude_open). `faces`: nine numbers a triangle. How many were found."""
    found = 0
    for k in range(0, len(faces), 9):
        y = (faces[k + 1], faces[k + 4], faces[k + 7])
        if abs(min(y) - 2.3) > 0.002:
            continue
        low = [q for q in range(3) if abs(y[q] - 2.3) < 0.002]
        if len(low) != 2:
            continue
        a, b = ((faces[k + 3 * q], faces[k + 3 * q + 2]) for q in low)
        if abs(math.hypot(a[0] - b[0], a[1] - b[1]) - 1.2) > 0.01:
            continue
        x, z = (a[0] + b[0]) / 2, (a[1] + b[1]) / 2
        d = ((b[0] - a[0]) / 1.2, (b[1] - a[1]) / 1.2)
        for side in (1, -1):
            n = plan.within(x - d[1] * 0.4 * side, z + d[0] * 0.4 * side)
            if n != NOBODY:
                # (The street's side of it is the other one.)
                plan.houses[n].door = (x + d[1] * 0.6 * side, z - d[0] * 0.6 * side)
                found += 1
                break
    return found
