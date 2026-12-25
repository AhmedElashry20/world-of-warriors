"""World of Warriors' own cars: designed here in code, no real make, badge or part copied.

    python3 tools/assets/blender/own/make_cars.py [style ...] [--rays 48]     (needs numpy, Pillow, bpy)

Each goes to assets/vehicles/own/<style>/: <style>.glb with "near" (a Body and a Glass surface, the
cabin fitted out behind the glass) and "far" (one Body surface, its glass dark paint), and the picture
sheet both share. Nose to -z, wheels on the ground at y 0, and inside the solid boxes the city's
parked cars and Vehicle already have (sedans 4.6 x 1.9 m, pickups 5.2 x 1.9 m), so cover plays the same."""
import math
import os
import sys
import numpy as np
sys.path.insert(0, os.path.dirname(os.path.abspath(__file__)))
from meshkit import Mesh, write_glb
from paint import Sheet

ROOT = os.path.abspath(os.path.join(os.path.dirname(__file__), "..", "..", "..", ".."))
OUT = os.path.join(ROOT, "assets", "vehicles", "own")
FONT = os.path.join(ROOT, "assets", "fonts", "IBMPlexSansArabic-Bold.ttf")
S = 2048.0

# The styles. Heights by z are lists of (z, y); insets by y are how far the skin sits in from the plan
# outline at that height, on the nose, along the sides and at the tail.
SEDAN = dict(
    zf=-2.26, zr=2.27, W=0.915, nose=0.62, tail=0.50, nexp=2.7, texp=3.4, rocker=0.2, wr=0.332, arch=0.385, wz=(-1.38, 1.38), tyre=0.215,
    top=[(-2.26, 0.665), (-2.1, 0.735), (-1.7, 0.815), (-1.05, 0.90), (0.0, 0.935), (1.2, 0.965), (1.75, 0.985), (2.1, 0.985), (2.27, 0.965)],
    crown=[(-2.26, 0.03), (-1.7, 0.055), (-1.0, 0.055), (0, 0.03), (1.7, 0.035), (2.27, 0.02)],
    nose_in=[(0.1, 0.12), (0.2, 0.08), (0.27, 0.02), (0.36, 0.0), (0.47, 0.004), (0.52, 0.03), (0.62, 0.055), (0.75, 0.11)],
    side_in=[(0.1, 0.07), (0.2, 0.045), (0.27, 0.022), (0.42, 0.012), (0.58, 0.0), (0.70, 0.006), (0.745, 0.016), (0.80, 0.02), (0.95, 0.05)],
    tail_in=[(0.1, 0.14), (0.2, 0.10), (0.28, 0.03), (0.42, 0.0), (0.52, 0.004), (0.56, 0.03), (0.75, 0.045), (0.93, 0.03), (1.0, 0.04)],
    round=0.045, cabin=(-1.03, 1.70), roof=(-0.20, 0.98), bow=(-0.12, 0.09), xroof=0.575, yroof=1.435, belt_in=0.105, bulge=0.028,
    apil=0.13, bpil=(0.375, 0.465), cpil=0.24, ytop=1.03, doors=(-0.86, 0.42, 0.965), look="modern", bed=None)
# A square-cut saloon of thirty years ago: what still drives as a taxi from Cairo to Baghdad.
CLASSIC = dict(SEDAN, 
    zf=-2.24, zr=2.24, W=0.865, nose=0.34, tail=0.30, nexp=4.2, texp=4.6, wr=0.315, arch=0.365, tyre=0.185, wz=(-1.36, 1.34), rocker=0.23,
    top=[(-2.24, 0.775), (-2.1, 0.80), (-1.0, 0.875), (0.0, 0.905), (1.6, 0.93), (2.1, 0.925), (2.24, 0.915)],
    crown=[(-2.24, 0.015), (-1.0, 0.03), (0, 0.02), (2.24, 0.015)],
    nose_in=[(0.1, 0.12), (0.22, 0.09), (0.30, 0.06), (0.37, 0.055), (0.385, 0.0), (0.51, 0.0), (0.525, 0.06), (0.8, 0.075)],
    side_in=[(0.1, 0.06), (0.23, 0.035), (0.30, 0.015), (0.55, 0.0), (0.66, 0.004), (0.69, 0.016), (0.95, 0.04)],
    tail_in=[(0.1, 0.12), (0.22, 0.09), (0.30, 0.06), (0.37, 0.055), (0.385, 0.0), (0.51, 0.0), (0.525, 0.05), (0.92, 0.075)],
    round=0.028, cabin=(-0.96, 1.52), roof=(-0.42, 1.10), bow=(-0.07, 0.05), xroof=0.60, yroof=1.415, belt_in=0.085, bulge=0.016,
    apil=0.09, bpil=(0.36, 0.44), cpil=0.20, doors=(-0.86, 0.40, 0.955), look="classic")
PICKUP = dict(SEDAN,
    zf=-2.58, zr=2.57, W=0.935, nose=0.52, tail=0.16, nexp=3.2, texp=6.0, wr=0.385, arch=0.45, tyre=0.245, wz=(-1.66, 1.42), rocker=0.33,
    top=[(-2.58, 0.92), (-2.4, 0.975), (-1.9, 1.02), (-1.25, 1.065), (0.0, 1.085), (0.6, 1.09), (2.57, 1.09)],
    crown=[(-2.58, 0.02), (-1.9, 0.05), (-1.2, 0.05), (0, 0.02), (2.57, 0.0)],
    nose_in=[(0.2, 0.14), (0.33, 0.10), (0.42, 0.02), (0.50, 0.0), (0.62, 0.0), (0.66, 0.05), (0.88, 0.06), (1.0, 0.09)],
    side_in=[(0.2, 0.06), (0.33, 0.04), (0.42, 0.02), (0.62, 0.004), (0.80, 0.0), (0.93, 0.012), (1.1, 0.035)],
    tail_in=[(0.2, 0.10), (0.33, 0.06), (0.42, 0.005), (0.50, 0.0), (0.62, 0.0), (0.64, 0.05), (1.1, 0.055)],
    round=0.035, cabin=(-1.28, 0.60), roof=(-0.62, 0.50), bow=(-0.10, 0.03), xroof=0.62, yroof=1.70, belt_in=0.085, bulge=0.022,
    apil=0.12, bpil=(0.40, 0.50), cpil=0.08, ytop=1.16, doors=(-1.12, 0.45, 0.45), look="pickup", bed=(0.72, 2.50, 0.62))
# The shared-ride minibus of Cairo, Khartoum and Baghdad: one box, a short nose, three panes a side.
MINIBUS = dict(SEDAN,
    zf=-2.36, zr=2.36, W=0.845, nose=0.36, tail=0.22, nexp=3.4, texp=5.0, wr=0.315, arch=0.365, tyre=0.18, wz=(-1.52, 1.36), rocker=0.26,
    top=[(-2.36, 0.90), (-2.2, 0.96), (-1.95, 1.02), (-1.5, 1.04), (0.0, 1.05), (2.36, 1.05)],
    crown=[(-2.36, 0.02), (-1.9, 0.04), (0, 0.02), (2.36, 0.01)],
    nose_in=[(0.1, 0.12), (0.26, 0.05), (0.33, 0.0), (0.50, 0.0), (0.53, 0.035), (0.85, 0.07), (1.0, 0.10)],
    side_in=[(0.1, 0.06), (0.26, 0.03), (0.36, 0.01), (0.60, 0.0), (0.84, 0.006), (0.88, 0.016), (1.05, 0.03)],
    tail_in=[(0.1, 0.10), (0.26, 0.05), (0.33, 0.0), (0.50, 0.0), (0.53, 0.04), (1.05, 0.05)],
    round=0.03, cabin=(-1.93, 2.24), roof=(-1.50, 2.10), bow=(-0.10, 0.03), xroof=0.68, yroof=1.98, belt_in=0.055, bulge=0.018,
    apil=0.13, bpil=(-0.98, -0.88), cpil=0.12, ytop=1.12, doors=(-1.86, -0.93, 0.28), look="minibus", bed=None,
    panes=[(-1.80, -0.98), (-0.88, 0.24), (0.34, 1.18), (1.28, 2.12)])
STYLES = {"sedan": SEDAN, "classic": CLASSIC, "pickup": PICKUP, "minibus": MINIBUS}


def lerp(tab, x):
    return float(np.interp(x, [a for a, _ in tab], [b for _, b in tab]))


def smooth_tab(tab, x):
    """The table with its corners eased (the mean of a short stretch round x)."""
    return sum(lerp(tab, x + d) for d in (-0.12, -0.06, 0.0, 0.06, 0.12)) / 5.0


class Car:
    def __init__(self, name, far=False):
        self.name, self.c, self.far = name, STYLES[name], far
        self.m = Mesh()
        c = self.c
        self.a_f, self.a_r = 1.35, 1.25       # the sheet's dense stretches round the nose and the tail (m)
        # The arc length along the outline is measured on a fine outline, the same for near and far.
        fine = self._outline_pts(400)
        d = np.linalg.norm(np.diff(fine[:, :2], axis=0), axis=1)
        self._arc = np.concatenate([[0], np.cumsum(d)])
        self._fine = fine
        self.A = self._arc[-1]

    # --- the plan outline (right half), from the middle of the nose to the middle of the tail
    def _nose_pt(self, th):
        c = self.c
        e = 2 / c["nexp"]
        return c["W"] * math.sin(th) ** e, c["zf"] + c["nose"] * (1 - max(math.cos(th), 0) ** e)

    def _tail_pt(self, th):
        c = self.c
        e = 2 / c["texp"]
        return c["W"] * max(math.cos(th), 0) ** e, c["zr"] - c["tail"] * (1 - math.sin(th) ** e)

    def _outline_pts(self, n):
        c = self.c
        a = [self._nose_pt(t) for t in np.linspace(0, math.pi / 2, n)]
        b = [(c["W"], z) for z in np.linspace(c["zf"] + c["nose"], c["zr"] - c["tail"], n)][1:-1]
        d = [self._tail_pt(t) for t in np.linspace(0, math.pi / 2, n)]
        return np.array(a + b + d)

    def arc(self, x, z):
        i = int(np.argmin((self._fine[:, 0] - x) ** 2 + (self._fine[:, 1] - z) ** 2))
        return float(self._arc[i])

    # --- the sheet's places (px)
    def bx(self, a):
        """The band round the car: how far along the sheet the arc length `a` is."""
        A, f, r = self.A, self.a_f, self.a_r
        if a < f:
            return 2 + a / f * 688
        if a > A - r:
            return 2046 - (A - a) / r * 648
        return 690 + (a - f) / (A - r - f) * (2048 - 650 - 690)

    def by(self, y):
        return min((self.c["ytop"] - y) * 480.0, 452.0)

    def band_uv(self, a, y):
        return (self.bx(a) / S, min(max(self.by(y), 1.0), 447.0) / S)

    def cx(self, z):
        return (z - self.c["zf"] + 0.03) / (self.c["zr"] - self.c["zf"] + 0.06) * 2048

    def cap_uv(self, x, z):
        return (self.cx(z) / S, (458 + abs(x) * 430) / S)

    def px(self, z, t):
        """The cabin's side: `z` where the pillar stands on the belt line, `t` up it (0..1), so an
        upright line on the sheet leans as the pillars do."""
        z0, z1 = self.c["cabin"]
        return (8 + (z - z0 + 0.15) / (z1 - z0 + 0.3) * 1000, 1070 - t * 184)

    def pil_uv(self, z, t):
        a, b = self.px(z, t)
        return a / S, b / S

    @staticmethod
    def patch(name):
        i = PATCHES.index(name)
        return ((1028 + (i % 16) * 64 + 32) / S, (880 + (i // 16) * 64 + 32) / S)

    # --- the shape
    def height(self, x, z):
        c = self.c
        return smooth_tab(c["top"], z) + smooth_tab(c["crown"], z) * (1 - min(abs(x) / c["W"], 1) ** 2)

    def bottom(self, z, side):
        c = self.c
        y = c["rocker"]
        if side:
            for w in c["wz"]:
                d = abs(z - w)
                if d < c["arch"]:
                    y = max(y, c["wr"] + math.sqrt(c["arch"] ** 2 - d * d))
        return y

    def skin(self, x, z, n, y, more=0.0):
        """The outline's point (x, z) with its outward normal n, at height y."""
        c = self.c
        fw, rw = max(0.0, -n[1]) ** 1.4, max(0.0, n[1]) ** 1.4
        side = max(0.0, 1 - fw - rw)
        ins = fw * lerp(c["nose_in"], y) + rw * lerp(c["tail_in"], y) + side * lerp(c["side_in"], y) + more
        if side > 0.5:
            for w in c["wz"]:
                r = math.hypot(z - w, y - c["wr"])
                if r >= c["arch"] - 0.01:
                    ins -= 0.017 * math.exp(-((r - c["arch"]) / 0.06) ** 2) * side
        return np.array([x - n[0] * ins if x > 1e-6 else 0.0, y, z - n[1] * ins])

    def columns(self):
        c, far = self.c, self.far
        cols = []   # x, z, normal, side?
        nf = 4 if far else 10
        for i in range(nf):
            th = math.pi / 2 * (i / nf) ** (0.8 if c["nexp"] > 3 else 0.9)
            cols.append((*self._nose_pt(th), False))
        need = [c["cabin"][0], c["cabin"][1]] if far else [c["cabin"][0], c["cabin"][0] + c["apil"], *c["bpil"], c["cabin"][1] - c["cpil"], c["cabin"][1]]
        if c.get("panes") and not far:
            need += [z for p in c["panes"] for z in p]
        if c["bed"]:
            need += [c["bed"][0], c["bed"][1]]
        z0, z1 = c["zf"] + c["nose"], c["zr"] - c["tail"]
        zs = list(need)
        k = 5 if far else 11
        for w in c["wz"]:
            zs += [w + c["arch"] * math.cos(t) for t in np.linspace(math.pi, 0, k)]
            zs += [w - c["arch"] - 0.004, w + c["arch"] + 0.004]
        hard = set(round(v, 4) for v in zs)
        fill = np.linspace(z0, z1, 5 if far else 18)
        for v in fill:
            if min(abs(v - q) for q in zs) > (0.35 if far else 0.09):
                zs.append(v)
        zs = sorted(v for v in zs if z0 - 0.35 < v < z1 + 0.35)
        # (Two of the arch's and the cabin's columns nearly together: the cabin's kept.)
        out = []
        for v in zs:
            if out and v - out[-1] < 0.022 and v - out[-1] > 0.0045:
                keep_new = any(abs(v - q) < 1e-6 for q in need)
                keep_old = any(abs(out[-1] - q) < 1e-6 for q in need)
                if keep_new and not keep_old:
                    out[-1] = v
                    continue
                if not keep_new:
                    continue
            out.append(v)
        for v in out:
            if v < z0:
                th = math.acos(max(0.0, 1 - (v - c["zf"]) / c["nose"]) ** (c["nexp"] / 2))
                cols.append((*self._nose_pt(th), True))
            elif v > z1:
                th = math.asin(max(0.0, 1 - (c["zr"] - v) / c["tail"]) ** (c["texp"] / 2))
                cols.append((*self._tail_pt(th), True))
            else:
                cols.append((c["W"], v, True))
        nr = 4 if far else 9
        for i in range(1, nr + 1):
            th = math.pi / 2 * (1 - (1 - i / nr) ** 0.9)
            cols.append((*self._tail_pt(th), False))
        # In order along the outline, the nose's and tail's own points not past the sides' first and last.
        cols.sort(key=lambda q: self.arc(q[0], q[1]))
        res = []
        for q in cols:
            if res and math.hypot(q[0] - res[-1][0], q[1] - res[-1][1]) < 0.003:
                if q[2]:
                    res[-1] = q
                continue
            res.append(q)
        out = []
        for x, z, side in res:
            e = 1e-3
            i = int(np.argmin((self._fine[:, 0] - x) ** 2 + (self._fine[:, 1] - z) ** 2))
            a, b = self._fine[max(i - 1, 0)], self._fine[min(i + 1, len(self._fine) - 1)]
            t = b - a
            n = np.array([-t[1], t[0]]) * -1.0
            n = n / max(np.linalg.norm(n), e)
            if x < 1e-6:
                n = np.array([0.0, -1.0 if z < 0 else 1.0])
            out.append((x, z, n, side))
        return out

    def build(self):
        c, m, far = self.c, self.m, self.far
        cols = self.columns()
        n = len(cols)
        r = c["round"]
        nrow = 5 if far else 10
        zz = [q[1] for q in cols]
        iA = int(np.argmin([abs(z - c["cabin"][0]) if s else 9 for _, z, _, s in cols]))
        iC = int(np.argmin([abs(z - c["cabin"][1]) if s else 9 for _, z, _, s in cols]))
        rows, uvr, edge = [], [], []
        for x, z, nn, side in cols:
            yt = self.height(x, z)
            for _ in range(3):
                e = self.skin(x, z, nn, yt - r, r)
                yt = self.height(e[0], e[2])
            yb = self.bottom(z, side)
            a = self.arc(x, z)
            col, u = [], []
            for t in np.linspace(0, 1, nrow):
                y = yb + (yt - r - yb) * t
                col.append(self.skin(x, z, nn, y))
                u.append(self.band_uv(a, y))
            for ang in ((90,) if far else (30, 60, 90)):
                ar = math.radians(ang)
                p = self.skin(x, z, nn, yt - r, r * (1 - math.cos(ar)))
                p[1] = yt - r + r * math.sin(ar)
                col.append(p)
                u.append(self.band_uv(a, p[1]))
            rows.append(col)
            uvr.append(u)
            edge.append(col[-1])
        g = m.new_group()
        m.grid(rows, uvr, (0, 0.55, 0), crease=0.72)
        self.rows = rows
        # The arches' lips turned in, and the wells behind them.
        self._arches(cols, rows)
        # The top: from the shoulder's edge to the middle line, bowed like the windscreen's foot.
        fk = [0.0, None, 0.6, 1.0] if far else [0.0, None, None, 0.36, 0.62, 0.84, 1.0]
        first_side = next(i for i, q in enumerate(cols) if q[3])
        last_side = max(i for i, q in enumerate(cols) if q[3])
        def bow(z):
            z0, z1 = c["cabin"]
            return float(np.interp(z, [c["zf"], z0, z1, c["zr"]], [c["bow"][0], c["bow"][0], c["bow"][1], 0.0]))
        spine = []
        for i, (x, z, nn, side) in enumerate(cols):
            if i < first_side:
                a, b = edge[0][2] + 0.10, edge[first_side][2] + bow(edge[first_side][2])
                spine.append(a + (b - a) * i / first_side)
            elif i > last_side:
                a, b = edge[last_side][2] + bow(edge[last_side][2]), edge[-1][2] - 0.06
                spine.append(a + (b - a) * (i - last_side) / (n - 1 - last_side))
            else:
                spine.append(edge[i][2] + bow(edge[i][2]))
        cap, cu = [], []
        for i in range(n):
            xe, ze = edge[i][0], edge[i][2]
            f1 = min(c["belt_in"] / max(xe, 0.3), 0.3)
            fs = [f1 if (f is None and k == 1) else (f1 + 0.075 if f is None else f) for k, f in enumerate(fk)]
            line, lu = [], []
            for f in fs:
                xx = xe * (1 - f)
                zz_ = ze + (spine[i] - ze) * (1 - (1 - f) ** 2)
                p = np.array([xx, self.height(xx, zz_), zz_])
                if f == 0.0:
                    p = edge[i].copy()
                line.append(p)
                lu.append(self.cap_uv(xx, zz_))
            cap.append(line)
            cu.append(lu)
        self.cap = cap
        bed = c["bed"]
        ib0 = ib1 = -1
        if bed:
            ib0 = int(np.argmin([abs(z - bed[0]) if s else 9 for _, z, _, s in cols]))
            ib1 = int(np.argmin([abs(z - bed[1]) if s else 9 for _, z, _, s in cols]))
        def keep(i, j):
            if iA <= i < iC and j >= 1:
                return False
            if bed and ib0 <= i < ib1 and j >= 1:
                return False
            return True
        m.grid(cap, cu, (0, 0.3, 0), mask=keep, crease=0.72, group=g)
        self._cabin(cap, iA, iC)
        if bed:
            self._bed(cap, ib0, ib1)
        self._under(cols, rows)
        for z in c["wz"]:
            self._wheel(z)
        if not far:
            self._inside()
        self._trim()
        return m

    def _arches(self, cols, rows):
        c, m = self.c, self.m
        dark = self.patch("well")
        for w in c["wz"]:
            ii = [i for i, q in enumerate(cols) if q[3] and abs(q[1] - w) <= c["arch"] + 0.001]
            lip = [rows[i][0] for i in ii]
            m.new_group()
            a = [[p, p + np.array([-0.035, 0.012, 0.0])] for p in lip]
            uv = [[self.patch("plastic")] * 2 for _ in lip]
            m.grid(a, uv, ("dir", (0, -1, 0)), crease=0.3)
            m.new_group()
            b = [[p + np.array([-0.035, 0.012, 0.0]), np.array([0.50, p[1] + 0.012, p[2]])] for p in lip]
            m.grid(b, [[dark] * 2 for _ in lip], ("dir", (0, -1, 0)), crease=0.3)
            ctr = np.array([0.50, c["rocker"], w])
            for p, q in zip(b[:-1], b[1:]):
                for sx in (1, -1):
                    k = np.array([sx, 1, 1])
                    t = [ctr * k, p[1] * k, q[1] * k]
                    if np.cross(t[1] - t[0], t[2] - t[0])[0] * sx < 0:
                        t.reverse()
                    m.tri(*t, dark, dark, dark, crease=0.3)

    def _under(self, cols, rows):
        c, m = self.c, self.m
        dark = self.patch("under")
        m.new_group()
        y = c["rocker"] + 0.01
        pts = []
        for (x, z, nn, side), r in zip(cols, rows):
            p = self.skin(x, z, nn, c["rocker"])
            inset = 0.50 if side and any(abs(z - w) < c["arch"] + 0.002 for w in c["wz"]) else max(p[0] - 0.0, 0)
            pts.append([np.array([inset, y, p[2]]), np.array([0.0, y, p[2]])])
        m.grid(pts, [[dark] * 2 for _ in pts], ("dir", (0, -1, 0)), crease=0.2)

    # --- the cabin: a band of pillars and glass from the belt line to the roof, on the body's own columns
    def _cabin(self, cap, iA, iC):
        c, m, far = self.c, self.m, self.far
        z0, z1 = c["cabin"]
        r0, r1 = c["roof"]
        last = len(cap[0]) - 1
        base = [cap[iA][k] for k in range(last, 0, -1)] + [cap[i][1] for i in range(iA + 1, iC)] + [cap[iC][k] for k in range(1, last + 1)]
        kind = ["w"] * (last) + ["s"] * (iC - iA - 1) + ["r"] * (last)
        kind[last - 1] = "wA"
        kind[iC - iA + last - 1] = "rC"
        xb = cap[iA][1][0]
        xr = c["xroof"]
        zA, zC = cap[iA][1][2], cap[iC][1][2]
        def roof_y(x, z):
            zm, hl = (r0 + r1) / 2, (r1 - r0) / 2 + 0.12
            return c["yroof"] - 0.055 * min(abs(x) / xr, 1.1) ** 3 - 0.035 * min(abs(z - zm) / hl, 1.2) ** 4
        top = []
        for p, k in zip(base, kind):
            if k[0] == "w":
                x, z = p[0] / xb * xr, r0 + (p[2] - zA) * 0.9
            elif k[0] == "r":
                x, z = p[0] / cap[iC][1][0] * xr, r1 + (p[2] - zC) * 0.9
            else:
                x, z = xr, r0 + (p[2] - zA) / (zC - zA) * (r1 - r0)
            top.append(np.array([x, roof_y(x, z), z]))
        nb = len(base)
        out = []
        for i in range(nb):
            a, b = base[max(i - 1, 0)], base[min(i + 1, nb - 1)]
            t = b - a
            o = np.array([-t[2], 0, t[0]]) * -1.0
            if i in (0, nb - 1):
                o = np.array([0, 0, -1.0 if i == 0 else 1.0])
            out.append(o / max(np.linalg.norm(o), 1e-6))
        ts = [0, 0.08, 0.91, 1.0] if far else [0, 0.07, 0.35, 0.65, 0.92, 1.0]
        pts = [[base[i] * (1 - t) + top[i] * t + out[i] * math.sin(math.pi * t) * c["bulge"] for t in ts] for i in range(nb)]
        # What each stretch of the band is.
        A2, (B1, B2), C1 = z0 + c["apil"], c["bpil"], z1 - c["cpil"]
        def glass(i, j):
            if j == 0 or j == len(ts) - 2:
                return ""
            ka, kb = kind[i], kind[i + 1]
            if ka[0] == "w" and kb[0] == "w":
                return "" if (not far and kb == "wA") else "front"
            if ka[0] == "r" and kb[0] == "r":
                return "" if (not far and ka == "rC") else "back"
            if far:
                return "side"
            if c.get("panes"):
                m_ = (base[i][2] + base[i + 1][2]) / 2
                return "side" if any(a < m_ < b for a, b in c["panes"]) else ""
            za, zb = base[i][2], base[i + 1][2]
            mid = (za + zb) / 2
            if A2 - 0.02 < mid < B1:
                return "side"
            if B2 < mid < C1 + 0.02 and not c["bed"]:
                return "side"
            return ""
        g = m.new_group()
        black = self.patch("seal")
        ctr = np.array([0, 1.0, (z0 + z1) / 2])
        def along(ii):
            # Where a column stands along the side; the corners' last bits run on past its ends.
            k = kind[ii][0]
            return base[ii][2] if k == "s" else (zA - (xb - base[ii][0]) if k == "w" else zC + (cap[iC][1][0] - base[ii][0]))
        def cell(i, j, part, uvf, group):
            q = [pts[i][j], pts[i + 1][j], pts[i + 1][j + 1], pts[i][j + 1]]
            nn = np.cross(q[2] - q[0], q[3] - q[1])
            u = [uvf(p, ii, tt) for p, ii, tt in zip(q, (i, i + 1, i + 1, i), (ts[j], ts[j], ts[j + 1], ts[j + 1]))]
            if nn @ (sum(q) / 4 - ctr) < 0:
                q.reverse(); u.reverse()
            m.quad(*q, *u, part=part, crease=0.6, group=group)
            m.quad(*[p * np.array([-1, 1, 1]) for p in reversed(q)], *reversed(u), part=part, crease=0.6, group=group)
        gg = m.new_group()
        for i in range(nb - 1):
            for j in range(len(ts) - 1):
                w = glass(i, j)
                if w:
                    if far:
                        cell(i, j, "Body", lambda p, ii, tt, w=w: self.glass_uv(p, w), g)
                    else:
                        cell(i, j, "Glass", lambda p, ii, tt, w=w: self.glass_uv(p, w), gg)
                elif kind[i][0] in "wr" and kind[i][0] == kind[i + 1][0] and not ("A" in kind[i + 1] or "C" in kind[i]):
                    # Under and over the windscreen: its rubber, the roof's edge.
                    cell(i, j, "Body", (lambda p, ii, tt: self.cap_uv(p[0], c["roof"][0] + 0.03)) if j > 0 else (lambda p, ii, tt: black), g)
                else:
                    cell(i, j, "Body", lambda p, ii, tt: self.pil_uv(along(ii), tt), g)
        # The roof.
        fr = [0, 0.5, 1.0] if far else [0, 0.07, 0.3, 0.65, 1.0]
        zc0, zc1 = top[0][2] + 0.1, top[-1][2] - 0.1
        roof, ru = [], []
        L = np.concatenate([[0], np.cumsum([np.linalg.norm(b - a) for a, b in zip(top[:-1], top[1:])])])
        sp = [zc0 + (zc1 - zc0) * float(np.interp(t[2], [r0, r1], [0.12, 0.88])) if k[0] == "s" else (zc0 + (zc1 - zc0) * 0.12 * (i / max(last - 1, 1)) if k[0] == "w" else zc1 - (zc1 - zc0) * 0.12 * ((nb - 1 - i) / max(last - 1, 1))) for i, (t, k) in enumerate(zip(top, kind))]
        for i in range(nb):
            ln, lu = [], []
            for f in fr:
                x, z = top[i][0] * (1 - f), top[i][2] + (sp[i] - top[i][2]) * f
                p = np.array([x, roof_y(x, z), z])
                ln.append(p)
                lu.append(self.cap_uv(x, z))
            roof.append(ln)
            ru.append(lu)
        m.grid(roof, ru, (0, 0.5, (r0 + r1) / 2), crease=0.6, group=g)
        self.base, self.topl, self.kind = base, top, kind
        if far:
            return
        # The lining: the same shell a finger's breadth in, seen from inside.
        g = m.new_group()
        lin = self.patch("lining")
        for i in range(nb - 1):
            for j in range(len(ts) - 1):
                if glass(i, j):
                    continue
                q = [pts[i][j] - out[i] * 0.02, pts[i + 1][j] - out[i + 1] * 0.02, pts[i + 1][j + 1] - out[i + 1] * 0.02, pts[i][j + 1] - out[i] * 0.02]
                nn = np.cross(q[2] - q[0], q[3] - q[1])
                if nn @ (sum(q) / 4 - ctr) > 0:
                    q.reverse()
                m.quad(*q, lin, lin, lin, lin, crease=0.6, group=g)
                m.quad(*[p * np.array([-1, 1, 1]) for p in reversed(q)], lin, lin, lin, lin, crease=0.6, group=g)
        low = [[p - np.array([0, 0.018, 0]) for p in (ln[1], ln[2], ln[4])] for ln in roof]
        m.grid(low, [[lin] * 3 for _ in low], ("dir", (0, -1, 0)), crease=0.6, group=g)

    def glass_uv(self, p, w):
        c = self.c
        yb, yt = lerp(c["top"], 0) - 0.05, c["yroof"]
        v = (1676 + (yt - p[1]) / (yt - yb) * 366) / S
        if w == "side":
            z0, z1 = c["cabin"]
            return ((520 + (p[2] - z0) / (z1 - z0) * 900) / S, v)
        x = abs(p[0]) / 0.85
        return ((6 + x * 490) / S, v) if w == "front" else ((1440 + x * 490) / S, v)

    def _bed(self, cap, i0, i1):
        """The pickup's open bed: rails, ribbed walls and floor."""
        c, m = self.c, self.m
        z0, z1, yf = c["bed"]
        g = m.new_group()
        ur, uw = self.patch("bedrail"), self.patch("bed")
        rail = [cap[i][1] for i in range(i0, i1 + 1)]
        inner = [p + np.array([-0.012, -0.03, 0]) for p in rail]
        foot = [np.array([p[0] - 0.03, yf, p[2]]) for p in rail]
        pts = [[a, b, f] for a, b, f in zip(rail, inner, foot)]
        m.grid(pts, [[ur, uw, uw] for _ in pts], ("dir", (-1, 0, 0)), crease=0.6)
        m.new_group()
        x = foot[0][0]
        nx = 3 if self.far else 13
        xs = np.linspace(0, x, nx)
        fl = [[np.array([xx, yf + (0.012 if k % 2 and not self.far else 0), z]) for z in (rail[0][2], rail[-1][2])] for k, xx in enumerate(xs)]
        m.grid(fl, [[uw, uw] for _ in fl], ("dir", (0, 1, 0)), crease=0.9)
        for zz, d, k in ((rail[0][2], 1, i0), (rail[-1][2], -1, i1)):
            m.new_group()
            top = [cap[k][j] for j in range(1, len(cap[k]))]
            w = [[p, np.array([min(p[0], x), yf, zz])] for p in top]
            m.grid(w, [[ur, uw] for _ in w], ("dir", (0, 0, d)), crease=0.6)

    # --- wheels: a lathed tyre, a rim with real spokes
    def _wheel(self, z):
        c, m, far = self.c, self.m, self.far
        R, w = c["wr"], c["tyre"]
        xo = c["W"] - (0.012 if c["look"] != "classic" else 0.02)      # the tyre's outer face
        rr = R * (0.70 if c["look"] == "modern" else 0.66)
        seg = 10 if far else 20
        ctr = np.array([0, R, z])
        def ring(prof, uvf, crease, segs=seg, g=None):
            m.new_group()
            pts, uv = [], []
            for i in range(segs + 1):
                a = 2 * math.pi * i / segs
                pts.append([np.array([x, R + r * math.sin(a), z + r * math.cos(a)]) for r, x in prof])
                uv.append([uvf(r, a, k) for k, (r, x) in enumerate(prof)])
            for sx in (1, -1):
                # Faces away from the ring's own core.
                core = np.mean([x for _, x in prof])
                for i in range(segs):
                    for j in range(len(prof) - 1):
                        q = [pts[i][j], pts[i + 1][j], pts[i + 1][j + 1], pts[i][j + 1]]
                        u = [uv[i][j], uv[i + 1][j], uv[i + 1][j + 1], uv[i][j + 1]]
                        if sx < 0:
                            q = [v * np.array([-1, 1, 1]) for v in reversed(q)]
                            u.reverse()
                        m.quad(*q, *u, crease=crease)
        def face_uv(r, a, k):
            return ((256 + math.cos(a) * r / R * 250) / S, (1336 - math.sin(a) * r / R * 250) / S)
        def tread_uv(r, a, k):
            return ((4 + (a / (2 * math.pi) * 6 % 1.0001) * 500) / S, (1604 + (k - 3) / 3 * 56) / S)
        b = xo
        if far:
            ring([(0.001, b - 0.02), (rr, b - 0.01), (R - 0.03, b), (R, b - 0.03)], face_uv, 0.5)
            ring([(R, b - 0.03), (R, b - w)], lambda r, a, k: self.patch("rubber"), 0.5)
            return
        # Bead, sidewall, shoulder; tread; the inner side.
        ring([(rr + 0.004, b - 0.012), (rr + 0.02, b - 0.002), ((rr + R) / 2, b + 0.004), (R - 0.022, b - 0.006), (R - 0.004, b - 0.026)], face_uv, 0.4)
        ring([(R - 0.004, b - 0.026), (R, b - 0.045), (R, b - w + 0.04), (R - 0.006, b - w + 0.02), (rr, b - w)], lambda r, a, k: ((4 + (a / (2 * math.pi) * 6) % 1.0 * 500) / S, (1604 + min(k, 3) / 3 * 56) / S), 0.4)
        # The rim: lip, barrel going in, the disc's dark behind the spokes, then the spokes.
        ring([(rr - 0.028, b - 0.03), (rr - 0.012, b - 0.004), (rr + 0.006, b - 0.010)], face_uv, 0.3)
        ring([(0.0005, b - 0.10), (rr - 0.028, b - 0.105), (rr - 0.028, b - 0.03)], lambda r, a, k: self.patch("hub"), 0.4)
        if c["look"] in ("classic", "minibus"):
            # A pressed steel wheel under a plain dished cover with slots.
            ring([(0.0005, b - 0.004), (0.045, b - 0.006), (0.06, b - 0.022), (rr * 0.62, b - 0.030), (rr * 0.80, b - 0.014), (rr - 0.02, b - 0.026)], face_uv, 0.55)
            return
        n = 5 if c["look"] == "modern" else 6
        sm = Mesh()
        sm.new_group()
        for k in range(n):
            a0 = 2 * math.pi * k / n + math.pi / 2
            for s in ((-1, 1) if c["look"] == "modern" else (0,)):
                r0, r1 = 0.03, rr - 0.022
                w0, w1 = (0.020, 0.013) if s else (0.040, 0.030)
                sec = []
                for r, hw, x in ((r0, w0, b - 0.028), ((r0 + r1) * 0.5, (w0 + w1) / 2, b - 0.020), (r1, w1, b - 0.010)):
                    off = a0 + s * (0.10 + 0.13 * (r - r0) / (r1 - r0))
                    d = np.array([0, math.sin(off), math.cos(off)])
                    t = np.array([0, math.cos(off), -math.sin(off)])
                    p = ctr + d * r
                    sec.append([p + t * hw * 1.25 + [x - 0.045, 0, 0], p + t * hw + [x, 0, 0], p - t * hw + [x, 0, 0], p - t * hw * 1.25 + [x - 0.045, 0, 0]])
                uv = [[((256 + (p[2] - z) / R * 250) / S, (1336 - (p[1] - R) / R * 250) / S) for p in q] for q in sec]
                m.new_group()
                mid = ctr + np.array([b - 0.06, 0, 0]) + np.array([0, math.sin(a0), math.cos(a0)]) * rr * 0.5
                m.grid(sec, uv, ("dir", (1, 0, 0)), crease=0.55)
        ring([(0.0005, b - 0.014), (0.036, b - 0.017), (0.046, b - 0.034)], face_uv, 0.55, 12)
        # The brake disc.
        ring([(0.05, b - 0.085), (rr * 0.72, b - 0.085)], lambda r, a, k: self.patch("disc"), 0.5, 16)

    # --- the cabin's inside
    def _cbox(self, lo, hi, ch, uv, tilt=0.0, pivot=None, mirror=False, part="Body"):
        """A box with its edges cut and shaded round, tilted about x by `tilt` round `pivot` (z, y)."""
        b = Mesh()
        lo, hi = np.asarray(lo, float), np.asarray(hi, float)
        ctr, h = (lo + hi) / 2, (hi - lo) / 2
        b.new_group()
        r = (uv[0], uv[1], uv[0], uv[1]) if len(uv) == 2 else uv
        nn = 6
        import itertools
        def P(sx, sy, sz, ax):
            q = np.array([sx, sy, sz], float) * (h - ch)
            q[ax] += (sx, sy, sz)[ax] * ch
            return ctr + q
        def U(p):
            f = (p - lo) / np.maximum(hi - lo, 1e-6)
            k = f[1] if (hi - lo)[1] > (hi - lo)[2] else 1 - f[2]
            return (r[0] + (r[2] - r[0]) * f[0], r[3] + (r[1] - r[3]) * k)
        def F(ps):
            c0 = sum(ps) / len(ps)
            nrm = np.cross(ps[1] - ps[0], ps[2] - ps[0])
            if nrm @ (c0 - ctr) < 0:
                ps = ps[::-1]
            if len(ps) == 4:
                b.quad(*ps, *[U(p) for p in ps], crease=0.2, part=part)
            else:
                b.tri(*ps, *[U(p) for p in ps], crease=0.2, part=part)
        for ax in range(3):
            o = [i for i in range(3) if i != ax]
            for s in (-1, 1):
                q = []
                for u, v in ((-1, -1), (1, -1), (1, 1), (-1, 1)):
                    k = [0, 0, 0]
                    k[ax], k[o[0]], k[o[1]] = s, u, v
                    q.append(P(*k, ax))
                F(q)
            for u, v in itertools.product((-1, 1), repeat=2):
                k0, k1 = [0, 0, 0], [0, 0, 0]
                k0[ax], k1[ax] = -1, 1
                for k in (k0, k1):
                    k[o[0]], k[o[1]] = u, v
                F([P(*k0, o[0]), P(*k1, o[0]), P(*k1, o[1]), P(*k0, o[1])])
        for s in itertools.product((-1, 1), repeat=3):
            F([P(*s, 0), P(*s, 1), P(*s, 2)])
        ct, st = math.cos(tilt), math.sin(tilt)
        pz, py = pivot if pivot else (ctr[2], ctr[1])
        def xf(p):
            dz, dy = p[2] - pz, p[1] - py
            return np.array([p[0], py + dy * ct - dz * st, pz + dz * ct + dy * st])
        self.m.add(b, xf)
        if mirror:
            self.m.add(b, lambda p: xf(p) * np.array([-1, 1, 1]), flip=True)

    def _inside(self):
        c, m = self.c, self.m
        z0, z1 = c["cabin"]
        base = self.base
        fl = {"pickup": 0.44, "minibus": 0.40}.get(c["look"], 0.30)
        bus = c["look"] == "minibus"
        belt = lerp(c["top"], 0.0)
        pk = c["look"] == "pickup"
        zrear = z1 - 0.02
        # The tub: floor and door cards up to the belt line.
        card = (1044 / S, 1348 / S, 1548 / S, 1588 / S)
        loop = [p for p, k in zip(base, self.kind) if k[0] == "s" or k in ("wA", "rC")]
        pts, uv = [], []
        for p in loop:
            zf = min(max(p[2], z0 + 0.05), zrear)
            xw = p[0] - 0.02
            if not pk and not bus and p[2] > c["wz"][1] - c["arch"] - 0.03:
                xw = 0.53
            u = card[0] + (card[2] - card[0]) * np.clip((p[2] - c["doors"][0]) / (c["doors"][1] - c["doors"][0]) % 1.0, 0, 1)
            pts.append([p - np.array([0.022, 0.004, 0]), np.array([min(xw, p[0] - 0.05), (fl + belt) / 2, zf]), np.array([min(xw, p[0] - 0.05), fl, zf])])
            uv.append([(u, card[1]), (u, (card[1] + card[3]) / 2), (u, card[3])])
        m.new_group()
        m.grid(pts, uv, ("dir", (-1, 0, 0)), crease=0.6)
        car = self.patch("carpet")
        m.new_group()
        m.grid([[np.array([x, fl, z]) for z in (z0 + 0.05, zrear)] for x in (0, 0.5, loop[1][0] - 0.05)], [[car] * 2] * 3, ("dir", (0, 1, 0)))
        # Bulkhead, parcel shelf or back wall.
        dk = self.patch("trim")
        front = [p for p, k in zip(base, self.kind) if k[0] == "w"]
        back = [p for p, k in zip(base, self.kind) if k[0] == "r"]
        m.new_group()
        m.grid([[p - np.array([0, 0.005, -0.03]), np.array([p[0], fl, z0 + 0.06])] for p in front], [[dk] * 2 for _ in front], ("dir", (0, 0, 1)))
        m.new_group()
        if pk or bus:
            m.grid([[p - np.array([0, 0.005, 0.03]), np.array([p[0], fl, zrear])] for p in back], [[self.patch("lining")] * 2 for _ in back], ("dir", (0, 0, -1)))
        else:
            m.grid([[p - np.array([0.0, 0.004, 0.0]), np.array([min(p[0], 0.70), belt - 0.03, z1 - 0.42])] for p in back], [[dk] * 2 for _ in back], ("dir", (0, 1, 0)))
        # The dashboard: a profile drawn across, its cowl over the instruments, and its picture.
        zd = z0 + (0.40 if not pk else 0.38)
        prof = [(z0 + 0.02, belt - 0.03), (z0 + 0.2, belt + 0.01), (zd - 0.03, belt + 0.0), (zd, belt - 0.035), (zd - 0.015, belt - 0.19), (zd - 0.10, belt - 0.24), (zd - 0.12, belt - 0.42)]
        xd = loop[1][0] - 0.06
        d = (1044 / S, 1084 / S, 1548 / S, 1332 / S)
        pts, uv = [], []
        for x in np.linspace(-xd, xd, 7):
            pts.append([np.array([x, y, z]) for z, y in prof])
            u = d[0] + (d[2] - d[0]) * (x + xd) / (2 * xd)
            uv.append([(u, d[1] + (d[3] - d[1]) * t) for t in (0, 0.12, 0.27, 0.33, 0.78, 0.9, 1.0)])
        m.new_group()
        m.grid(pts, uv, ("dir", (0, 0.6, 1)), mirror=False, crease=0.75)
        seat = (524 / S, 1084 / S, 1028 / S, 1588 / S)
        sb = (seat[0], seat[1], seat[2], (seat[1] + seat[3]) / 2)       # a back
        sc = (seat[0], (seat[1] + seat[3]) / 2, seat[2], seat[3])       # a cushion
        fz, sy = {"pickup": -0.42, "minibus": -1.18}.get(c["look"], 0.02), fl + (0.10 if bus else 0.02)
        sx = 0.385
        top = c["yroof"] - 0.10
        back_h = min(sy + 0.80, top - 0.21)
        self._cbox((sx - 0.25, sy + 0.05, fz - 0.10), (sx + 0.25, sy + 0.23, fz + 0.42), 0.045, sc, 0.10, mirror=True)
        self._cbox((sx - 0.24, sy + 0.16, fz + 0.36), (sx + 0.24, back_h, fz + 0.49), 0.045, sb, 0.30, (fz + 0.40, sy + 0.18), mirror=True)
        self._cbox((sx - 0.13, back_h + 0.015, fz + 0.37), (sx + 0.13, back_h + 0.185, fz + 0.46), 0.035, sb, 0.30, (fz + 0.40, sy + 0.18), mirror=True)
        self._cbox((sx - 0.19, fl, fz), (sx + 0.19, sy + 0.08, fz + 0.36), 0.01, self.patch("trim"), mirror=True)
        # Between the seats, and the back bench.
        self._cbox((-0.10, fl, fz - 0.45), (0.10, fl + 0.24, fz + 0.42), 0.02, dk)
        self._cbox((-0.012, fl + 0.22, fz - 0.20), (0.012, fl + 0.36, fz - 0.176), 0.005, dk, -0.2)
        self._cbox((-0.026, fl + 0.34, fz - 0.23), (0.026, fl + 0.39, fz - 0.18), 0.015, dk, -0.2)
        if bus:
            # Three benches behind the driver.
            for bz in (-0.25, 0.62, 1.50):
                self._cbox((-0.66, sy + 0.12, bz - 0.12), (0.52 if bz < 1 else 0.66, sy + 0.24, bz + 0.32), 0.04, sc, 0.06)
                self._cbox((-0.66, sy + 0.18, bz + 0.28), (0.52 if bz < 1 else 0.66, belt + 0.16, bz + 0.38), 0.04, sb, 0.16, (bz + 0.30, sy + 0.2))
                self._cbox((-0.60, fl, bz), (0.46, sy + 0.12, bz + 0.05), 0.01, self.patch("trim"))
        elif not pk:
            bz = 0.98
            self._cbox((-0.53, sy + 0.02, bz - 0.10), (0.53, sy + 0.22, bz + 0.40), 0.045, sc, 0.12)
            self._cbox((-0.53, sy + 0.14, bz + 0.34), (0.53, belt + 0.02, bz + 0.46), 0.045, sb, 0.30, (bz + 0.36, sy + 0.16))
            self._cbox((0.18, belt + 0.03, bz + 0.33), (0.42, belt + 0.15, bz + 0.41), 0.03, sb, 0.30, (bz + 0.36, sy + 0.16), mirror=True)
        # The steering wheel, on the left.
        w = Mesh()
        w.new_group()
        n1, n2, R0, r0 = 18, 5, 0.18, 0.016
        ring = [[np.array([(R0 + r0 * math.cos(b)) * math.cos(a), (R0 + r0 * math.cos(b)) * math.sin(a), r0 * math.sin(b)]) for b in np.linspace(0, 2 * math.pi, n2 + 1)] for a in np.linspace(0, 2 * math.pi, n1 + 1)]
        for i in range(n1):
            for j in range(n2):
                q = [ring[i][j], ring[i + 1][j], ring[i + 1][j + 1], ring[i][j + 1]]
                w.quad(*q, dk, dk, dk, dk, crease=0.0)
        w.box((-0.17, -0.022, -0.012), (0.17, 0.022, 0.006), dk)
        w.box((-0.02, -0.17, -0.012), (0.02, 0.0, 0.006), dk)
        w.box((-0.065, -0.055, -0.03), (0.065, 0.045, 0.016), dk, taper=(0.9, 1))
        tl = 0.42
        at = np.array([-sx, belt - 0.09, zd + 0.13])
        m.add(w, lambda p: at + np.array([p[0], p[1] * math.cos(tl) + p[2] * math.sin(tl) * 1.0, p[2] * math.cos(tl) - p[1] * math.sin(tl)]))
        # The mirror over the windscreen.
        ymir = c["yroof"] - 0.17
        zm = c["roof"][0] - 0.12
        self._cbox((-0.12, ymir, zm), (0.12, ymir + 0.065, zm + 0.025), 0.01, dk)

    # --- handles, mirrors, wipers, plates, pipe
    def _trim(self):
        c, m, far = self.c, self.m, self.far
        belt = lerp(c["top"], 0)
        W, z0 = c["W"], c["cabin"][0]
        pk, cl = c["look"] == "pickup", c["look"] == "classic"
        paint, blk, chrome = self.patch("paint"), self.patch("plastic"), self.patch("chrome")
        # Mirrors: a shell in paint (black on the old one), the glass at its back.
        mz = z0 + c["apil"] + 0.10
        my = lerp(c["top"], mz) + 0.10
        hx, hy, hz = (0.095, 0.062, 0.05) if not pk else (0.10, 0.10, 0.05)
        x0 = W - 0.045
        if far:
            m.new_group()
            m.box((x0 - 0.02, my - hy, mz - hz), (x0 + hx * 1.5, my + hy, mz + hz), blk if cl else paint, mirror=True, crease=0.5)
        else:
            self._cbox((x0 - 0.015, my - hy, mz - hz), (x0 + 2 * hx - 0.03, my + hy, mz + hz), 0.03, blk if cl else paint, mirror=True)
            m.new_group()
            m.box((x0 + 0.01, my - hy + 0.018, mz + hz - 0.004), (x0 + 2 * hx - 0.055, my + hy - 0.018, mz + hz + 0.003), self.patch("mirror"), mirror=True, skip=("-z",))
            m.box((x0 - 0.075, my - hy - 0.012, mz - 0.03), (x0 + 0.03, my - hy + 0.02, mz + 0.03), blk, mirror=True)
        if far:
            self._plates()
            return
        # Handles by each door's back edge.
        hy_ = belt - (0.115 if not pk else 0.15)
        for ze in ([c["doors"][1] - 0.12, c["doors"][2] + 0.03] if not (pk or c["look"] == "minibus") else [c["doors"][1] - 0.13]):
            xh = W - lerp(c["side_in"], hy_)
            self._cbox((xh - 0.004, hy_ - 0.013, ze - 0.10), (xh + 0.024, hy_ + 0.013, ze + 0.08), 0.008, chrome if cl else (blk if pk else paint), mirror=True)
        # Wipers lying on the foot of the windscreen.
        for x, l in ((-0.42, 0.52), (0.12, 0.50)):
            m.new_group()
            pts = []
            for t in (0.0, 0.5, 1.0):
                xx = x + l * t
                zz = z0 + c["bow"][0] * (1 - (xx / 0.8) ** 2) + 0.035 + 0.035 * t
                pts.append(np.array([xx, self.height(xx, zz) + 0.022 + 0.03 * t, zz]))
            for a, b in zip(pts[:-1], pts[1:]):
                m.box(np.minimum(a, b) - [0, 0.006, 0.006], np.maximum(a, b) + [0, 0.006, 0.006], blk)
        # The exhaust, the aerial.
        m.new_group()
        zx = c["zr"] - 0.10
        self._cbox((0.44, c["rocker"] - 0.035, zx - 0.12), (0.51, c["rocker"] + 0.03, zx + 0.075), 0.02, self.patch("pipe"))
        if c["look"] == "modern":
            zz = c["roof"][1] - 0.05
            y = c["yroof"] - 0.03
            b = Mesh(); b.new_group()
            b.box((-0.018, 0, -0.07), (0.018, 0.055, 0.07), paint, taper=(0.4, 0.45), crease=0.3)
            m.add(b, lambda p: p + np.array([0, y, zz]))
        elif c["look"] == "minibus":
            # A rack on the roof, for the bags.
            y = c["yroof"] - 0.02
            for x in (-0.52, 0.52):
                m.new_group()
                m.box((x - 0.014, y + 0.10, -0.9), (x + 0.014, y + 0.128, 1.8), blk)
                for z in (-0.9, 0.0, 0.9, 1.78):
                    m.box((x - 0.012, y - 0.04, z - 0.012), (x + 0.012, y + 0.11, z + 0.012), blk)
            for z in np.linspace(-0.9, 1.78, 7):
                m.box((-0.52, y + 0.06, z - 0.011), (0.52, y + 0.082, z + 0.011), blk)
        elif cl:
            m.new_group()
            m.box((W - 0.14, 0.86, -1.02), (W - 0.134, 1.50, -1.014), chrome)
        self._plates()

    def _plates(self):
        c, m = self.c, self.m
        r = (1564 / S, 1084 / S, 1812 / S, 1196 / S)
        yp = {"minibus": (0.40, 0.66), "modern": (0.335, 0.70), "classic": (0.315, 0.655), "pickup": (0.42, 0.565)}[c["look"]]
        for k, (y, sgn) in enumerate(((yp[0], -1), (yp[1], 1))):
            ins = min(lerp(c["nose_in"] if sgn < 0 else c["tail_in"], y + d) for d in (-0.066, -0.03, 0.0, 0.03, 0.066))
            z = (c["zf"] + ins if sgn < 0 else c["zr"] - ins)
            h, w = 0.062, 0.155
            m.new_group()
            zz = z + sgn * 0.012
            q = [np.array([-w * -sgn * 1, y - h, zz]), np.array([w * -sgn, y - h, zz]), np.array([w * -sgn, y + h, zz]), np.array([-w * -sgn, y + h, zz])]
            # (Left to right as one reads it from outside.)
            q = [np.array([-w * sgn, y - h, zz]), np.array([w * sgn, y - h, zz]), np.array([w * sgn, y + h, zz]), np.array([-w * sgn, y + h, zz])]
            m.quad(*q, (r[0], r[3]), (r[2], r[3]), (r[2], r[1]), (r[0], r[1]))
            m.box((-w - 0.006, y - h - 0.006, min(zz - sgn * 0.014, zz - sgn * 0.002)), (w + 0.006, y + h + 0.006, max(zz - sgn * 0.014, zz - sgn * 0.002)), self.patch("plastic"))


# Flat colours of the sheet, 64 px squares: name, colour, roughness, metal, painted.
PATCH_LOOK = [
    ("paint", (250, 250, 250), 0.30, 0.25, 1), ("plastic", (26, 26, 28), 0.72, 0, 0), ("seal", (14, 14, 15), 0.6, 0, 0),
    ("rubber", (30, 29, 28), 0.92, 0, 0), ("well", (15, 14, 13), 0.98, 0, 0), ("under", (20, 19, 18), 0.95, 0, 0),
    ("chrome", (205, 207, 210), 0.18, 1, 0), ("mirror", (120, 140, 155), 0.04, 1, 0), ("lining", (150, 144, 134), 0.95, 0, 0),
    ("carpet", (38, 36, 35), 1.0, 0, 0), ("trim", (42, 41, 41), 0.75, 0, 0), ("hub", (22, 22, 23), 0.8, 0.2, 0),
    ("disc", (120, 116, 112), 0.42, 0.9, 0), ("pipe", (110, 106, 100), 0.45, 0.9, 0), ("bed", (62, 63, 64), 0.7, 0.3, 0),
    ("bedrail", (245, 245, 245), 0.4, 0.2, 1)]
PATCHES = [p[0] for p in PATCH_LOOK]


from car_sheets import draw_sheet  # noqa: E402


def main():
    args = [a for a in sys.argv[1:] if not a.startswith("--")]
    rays = int(sys.argv[sys.argv.index("--rays") + 1]) if "--rays" in sys.argv else 40
    names = [a for a in args if a in STYLES] or list(STYLES)
    for name in names:
        d = os.path.join(OUT, name)
        os.makedirs(d, exist_ok=True)
        near, far = Car(name), Car(name, far=True)
        meshes = {}
        for tag, car in (("near", near), ("far", far)):
            m = car.build()
            N = m.normals()
            A = m.shade(N, rays)
            meshes[tag] = m.surfaces(N, A)
            T = np.array(m.tris)
            print(name, tag, "triangles", {p: m.parts.count(p) for p in dict.fromkeys(m.parts)}, "box", T.min((0, 1)).round(2), T.max((0, 1)).round(2))
        write_glb(os.path.join(d, f"{name}.glb"), meshes)
        if "--no-sheet" not in sys.argv:
            draw_sheet(near, os.path.join(d, name))


if __name__ == "__main__":
    main()
