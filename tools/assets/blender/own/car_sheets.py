"""The cars' picture sheets (make_cars.py): every line, lamp, grille, stitch and dial drawn here. The
numbers on the plates are made up; there is no maker's name or badge anywhere."""
import math
import numpy as np
from paint import Sheet


def draw_sheet(car, base):
    import make_cars as mc
    c = car.c
    s = Sheet(2048, (250, 250, 250), 0.30, 0.25)
    look = c["look"]
    A = car.A
    by = car.by
    bz = lambda z: car.bx(car.arc(c["W"], z))       # noqa: E731
    top = lambda z: car.height(c["W"], z)           # noqa: E731
    PAINT = dict(col=(250, 250, 250), paint=1, rough=0.28, metal=0.25)
    BLACK = dict(col=(24, 24, 26), paint=0, rough=0.7, metal=0)
    GLOSS = dict(col=(12, 12, 13), paint=0, rough=0.2, metal=0)
    CHROME = dict(col=(208, 210, 213), paint=0, rough=0.2, metal=1)
    s.rect(0, 0, 2048, 876, **PAINT)

    def gap(pts, w=1.7):
        s.line(pts, w + 1.6, h=10)
        s.line(pts, w, col=(52, 52, 54), paint=0, rough=0.8, metal=0, h=-85)

    F = lambda a, y: (car.bx(a), by(y))             # noqa: E731  the nose, by arc length from its middle
    R = lambda a, y: (car.bx(A - a), by(y))         # noqa: E731  the tail
    yr = c["rocker"]

    # ---- the sides
    if look in ("modern",):
        s.rect(bz(c["wz"][0] + c["arch"]), by(yr + 0.055), bz(c["wz"][1] - c["arch"]), by(0.1), **BLACK)
    if look == "classic":
        # A black rubbing strip with a bright thread along the doors.
        for x0, x1 in ((bz(c["zf"] + 0.36), bz(c["zr"] - 0.33)),):
            s.rect(x0, by(0.545), x1, by(0.495), **BLACK, h=40)
            s.rect(x0, by(0.526), x1, by(0.514), **CHROME)
    if look == "pickup":
        s.rect(bz(c["wz"][0] + c["arch"]), by(yr + 0.06), bz(c["wz"][1] - c["arch"]), by(0.1), **BLACK)
        for w in c["wz"]:
            # Black arch mouldings.
            p = [(bz(w + (c["arch"] + d) * math.cos(t)), by(c["wr"] + (c["arch"] + d) * math.sin(t))) for d, ts in ((0.055, np.linspace(-0.2, math.pi + 0.2, 40)), (-0.02, np.linspace(math.pi + 0.2, -0.2, 40))) for t in ts]
            s.poly(p, **BLACK, h=35)
    d0, d1, d2 = c["doors"]
    ylow = yr + (0.075 if look != "classic" else 0.06)
    def door(za, zb, back=None):
        l = [(bz(za), by(top(za) + 0.02)), (bz(za), by(ylow + 0.03)), (bz(za + 0.03), by(ylow))]
        if back is None:
            l += [(bz(zb), by(ylow)), (bz(zb), by(top(zb) + 0.02))]
        else:
            # Up in front of the wheel, over it and back to the pillar's foot, in one bend.
            l += [(bz(zb - 0.05), by(ylow)), (bz(zb - 0.005), by(ylow + 0.045))]
            yt = top(zb) + 0.02
            for t in np.linspace(0, 1, 22):
                y = ylow + 0.07 + (yt - ylow - 0.07) * t
                e = min(max((t - 0.18) / 0.62, 0), 1)
                l.append((bz(zb + 0.30 * e * e * (3 - 2 * e)), by(y)))
        gap(l)
    door(d0, d1)
    if look == "minibus":
        # The sliding door behind the driver's, on its rail, and the plain wall after it.
        gap([(bz(d1 + 0.03), by(top(d1) + 0.02)), (bz(d1 + 0.03), by(ylow)), (bz(d2), by(ylow)), (bz(d2), by(top(d2) + 0.02))])
        s.line([(bz(d2), by(0.80)), (bz(2.0), by(0.80))], 5, col=(44, 44, 46), paint=0, h=-60)
        # The line's stripes round it.
        for y, w, cc in ((0.700, 13, (30, 92, 150)), (0.655, 5, (206, 150, 40))):
            s.line([(bz(-1.98), by(y)), (bz(2.15), by(y))], w, col=cc, paint=0)
    elif look != "pickup":
        door(d1 + 0.012, d2, back=True)
    else:
        gap([(bz(c["bed"][0] - 0.055), by(1.12)), (bz(c["bed"][0] - 0.055), by(yr))], 4)
    # The handles' cups and the locks.
    hy = mc.lerp(c["top"], 0) - (0.115 if look != "pickup" else 0.15)
    for ze in ([d1 - 0.12, d2 + 0.03] if look not in ("pickup", "minibus") else [d1 - 0.13]):
        x0, x1 = bz(ze - 0.10), bz(ze + 0.07)
        s.rect(x0 - 1, by(hy + 0.032), x1, by(hy - 0.032), 6, h=-45)
        s.rect(x0 - 1, by(hy + 0.030), x1, by(hy - 0.030), 6, col=(205, 205, 205))
        s.disc(bz(ze + 0.085), by(hy), 1.6, 3, col=(60, 60, 62), metal=0.8)
    # The wing's little lamp.
    zz = c["wz"][0] + c["arch"] + 0.09
    s.rect(bz(zz), by(0.735 if look != "pickup" else 0.92), bz(zz + 0.07), by(0.715 if look != "pickup" else 0.89), 3, col=(224, 120, 26), paint=0, rough=0.15, metal=0)

    if look == "modern":
        # ---- the nose. The lower intake with its slats, the narrow grille over it, lamps swept back
        # round the corners.
        s.rect(*F(0, 0.255), *F(1.0, 0.10), **BLACK)
        s.poly([F(0, 0.42), F(0.60, 0.42), F(0.66, 0.36), F(0.60, 0.245), F(0, 0.245)], **BLACK, h=-70)
        for y in np.arange(0.262, 0.415, 0.026):
            s.line([F(0, y), F(0.60, y)], 3.2, col=(46, 46, 48), h=-10)
        for a in np.arange(0.1, 0.6, 0.1):
            s.line([F(a, 0.25), F(a, 0.415)], 2.5, col=(40, 40, 42), h=-20)
        # Fog lamp pockets.
        s.poly([F(0.70, 0.40), F(0.93, 0.44), F(0.98, 0.33), F(0.76, 0.28)], **BLACK, h=-60)
        x, y = F(0.84, 0.355)
        s.disc(x, y, 19, 16, **CHROME)
        s.disc(x, y, 14, 12, col=(228, 232, 236), paint=0, rough=0.08, metal=0.2, glow=0.35)
        # The bumper's shut line.
        gap([F(0, 0.485), F(0.50, 0.485), F(0.75, 0.495), F(1.18, 0.56)])
        # Grille: a bright frame, dark honeycomb of bars.
        g = [F(0, 0.645), F(0.40, 0.640), F(0.455, 0.585), F(0.40, 0.520), F(0, 0.512)]
        gi = [F(0, 0.634), F(0.390, 0.629), F(0.438, 0.584), F(0.390, 0.531), F(0, 0.523)]
        s.poly(g, **CHROME, h=40)
        s.poly(gi, col=(10, 10, 11), paint=0, rough=0.5, metal=0, h=-90)
        for i, y in enumerate(np.arange(0.538, 0.632, 0.0185)):
            s.line([F(0, y), F(0.40, y)], 3.4, col=(70, 71, 74), rough=0.35, metal=0.6, h=5)
        s.line([F(0.432, 0.584), F(0, 0.584)], 4.6, **CHROME, h=40)
        # The lamp: dark house, two round reflectors, a line of light under them, the clear cover's rim.
        lamp = [F(0.475, 0.600), F(0.62, 0.535), F(0.90, 0.545), F(1.12, 0.60), F(1.30, 0.685), F(1.12, 0.70), F(0.80, 0.672), F(0.50, 0.640)]
        s.line(lamp + [lamp[0]], 5, col=(16, 16, 17), paint=0, rough=0.5, h=-60)
        s.poly(lamp, col=(26, 28, 31), paint=0, rough=0.06, metal=0.25, h=0)
        for a, y, r in ((0.665, 0.593, 23), (0.865, 0.608, 25)):
            x, yy = F(a, y)
            s.disc(x, yy, r + 4, **dict(CHROME, rough=0.06))
            for k in range(5):
                s.disc(x, yy, r - k * 4, col=tuple(v - k * 9 for v in (222, 226, 231)), glow=0.10 * k)
            s.disc(x, yy, r * 0.42, col=(250, 250, 246), glow=1.0)
            s.disc(x - 5, yy - 6, 4, col=(255, 255, 255))
        s.line([F(0.52, 0.602), F(0.63, 0.549), F(0.90, 0.558), F(1.12, 0.615), F(1.25, 0.675)], 5, col=(244, 246, 250), glow=0.75, rough=0.08)
        s.poly([F(1.03, 0.618), F(1.12, 0.63), F(1.24, 0.676), F(1.11, 0.684), F(1.01, 0.668)], col=(226, 120, 30), rough=0.1)
        # ---- the tail: lamps that run from the boot lid round the corner, the number's recess, bumper.
        T = [R(1.10, 0.865), R(0.80, 0.880), R(0.40, 0.865), R(0.38, 0.760), R(0.72, 0.735), R(1.02, 0.765)]
        s.line(T + [T[0]], 5, col=(14, 12, 12), paint=0, rough=0.5, h=-60)
        s.poly(T, col=(92, 8, 8), paint=0, rough=0.07, metal=0.05, h=0)
        s.poly([R(1.06, 0.852), R(0.80, 0.866), R(0.42, 0.852), R(0.42, 0.828), R(0.80, 0.842), R(1.05, 0.830)], col=(214, 22, 16), glow=0.8)
        for k in range(9):
            a = 0.44 + k * 0.066
            s.rect(*R(a, 0.820), *R(a + 0.052, 0.790), 3, col=(150, 12, 10), glow=0.35, h=12)
        s.poly([R(0.42, 0.778), R(0.62, 0.778), R(0.62, 0.755), R(0.42, 0.768)], col=(228, 226, 222), glow=0.1)
        s.poly([R(0.64, 0.778), R(0.95, 0.780), R(0.90, 0.756), R(0.64, 0.753)], col=(222, 116, 30), glow=0.1)
        gap([R(0.54, 0.98), R(0.54, 0.62), R(0.44, 0.585), R(0, 0.585)])
        s.poly([R(0, 0.775), R(0.30, 0.775), R(0.26, 0.628), R(0, 0.628)], h=-50, col=(232, 232, 232))
        s.rect(*R(0.30, 0.800), *R(-0.01, 0.782), 3, **CHROME, h=40)
        gap([R(0, 0.545), R(0.6, 0.545), R(1.05, 0.60)])
        s.poly([R(0, 0.33), R(0.66, 0.33), R(0.76, 0.29), R(0.80, 0.1), R(0, 0.1)], **BLACK, h=-25)
        for a in (0.10, 0.22, 0.34):
            s.line([R(a, 0.32), R(a, 0.12)], 4, col=(44, 44, 46), h=20)
        s.rect(*R(0.86, 0.40), *R(0.64, 0.375), 3, col=(150, 14, 12), paint=0, rough=0.15, metal=0, glow=0.05)
        s.poly([R(0.40, 0.29), R(0.55, 0.29), R(0.54, 0.19), R(0.41, 0.19)], **dict(CHROME, col=(120, 118, 114)), h=20)
    elif look == "minibus":
        # ---- a flat face: round lamps in a dark band, a bumper in black, vents low down
        for P in (F, R):
            s.rect(*P(0, 0.515), *P(1.20, 0.1), **BLACK, h=30)
            s.rect(*P(0, 0.455), *P(1.20, 0.435), col=(44, 44, 46), h=60)
        s.rect(*F(0, 0.36), *F(0.52, 0.29), 4, col=(10, 10, 11), h=-60)
        for y in (0.31, 0.335):
            s.line([F(0, y), F(0.5, y)], 3, col=(50, 50, 52))
        s.rect(*F(0, 0.785), *F(0.955, 0.600), 9, col=(20, 20, 22), paint=0, rough=0.45, metal=0, h=-30)
        for y in (0.640, 0.668, 0.716, 0.744):
            s.line([F(0, y), F(0.44, y)], 4, col=(64, 65, 68), h=10)
        s.line([F(0, 0.692), F(0.46, 0.692)], 6, **CHROME, h=40)
        x, y = F(0.605, 0.692)
        s.disc(x, y, 43, **CHROME, h=30)
        for k in range(6):
            s.disc(x, y, 37 - k * 5, col=tuple(v - k * 7 for v in (222, 227, 232)), rough=0.07, metal=0.3, glow=0.10 * k, h=0)
        s.disc(x, y, 9, col=(255, 252, 240), glow=1.0)
        s.rect(*F(0.735, 0.765), *F(0.935, 0.620), 5, col=(226, 122, 26), paint=0, rough=0.12, metal=0, glow=0.05)
        for k in range(1, 6):
            yy = 0.620 + 0.145 * k / 6
            s.line([F(0.74, yy), F(0.93, yy)], 1.6, col=(196, 96, 16), h=20)
        gap([F(0, 0.86), F(0.80, 0.86)], 2)
        for y0, y1, col, gl in ((0.90, 0.79, (184, 16, 12), 0.7), (0.78, 0.70, (222, 118, 28), 0.05), (0.69, 0.62, (226, 224, 220), 0.08)):
            s.rect(*R(0.92, y0), *R(0.76, y1), 4, col=col, paint=0, rough=0.1, metal=0, glow=gl)
            for yy in np.arange(y1 + 0.012, y0, 0.014):
                s.line([R(0.765, yy), R(0.915, yy)], 1.4, col=tuple(int(v * 0.74) for v in col), h=15)
        gap([R(0.72, 1.12), R(0.72, 0.55), R(0, 0.55)])
        s.rect(*R(0.30, 0.755), *R(0, 0.57), 5, col=(236, 236, 236), h=-26)
        s.rect(*R(0.12, 0.80), *R(0, 0.775), 3, **CHROME, h=30)
    elif look == "classic":
        # ---- square lamps either side of an upright grille, bright bumpers with rubber
        yb0, yb1 = 0.385, 0.51
        for P in (F, R):
            s.rect(*P(0, yb1 + 0.004), *P(1.22, yb0 - 0.004), **CHROME, h=30)
            s.shade_down(P(0, 0)[0] if P is F else P(1.22, 0)[0], by(yb1), P(1.22, 0)[0] if P is F else 2048, by(yb0), 1.06, 0.62)
            s.rect(*P(0, 0.470), *P(1.22, 0.430), **BLACK, h=50)
            s.rect(*P(0, yb0 - 0.006), *P(1.0, 0.1), **BLACK)
            for a in (0.30,):
                s.rect(*P(a, yb1 + 0.01), *P(a + 0.06, yb0 - 0.02), 3, **BLACK, h=70)
        s.rect(*F(0, 0.735), *F(0.985, 0.545), 3, **BLACK, h=-50)
        s.rect(*F(0, 0.742), *F(0.43, 0.538), 4, **CHROME, h=40)
        s.rect(*F(0, 0.728), *F(0.415, 0.552), 2, col=(14, 14, 15), paint=0, rough=0.5, metal=0, h=-80)
        for a in np.arange(0.012, 0.41, 0.031):
            s.rect(*F(a, 0.728), *F(a + 0.012, 0.552), col=(150, 152, 155), rough=0.3, metal=0.9, h=10)
        s.rect(*F(0, 0.647), *F(0.415, 0.633), **CHROME, h=30)
        s.rect(*F(0.455, 0.728), *F(0.725, 0.552), 5, **CHROME, h=30)
        s.rect(*F(0.468, 0.719), *F(0.712, 0.561), 4, col=(214, 219, 224), paint=0, rough=0.07, metal=0.35, glow=0.28)
        x0, y0 = F(0.468, 0.719)
        x1, y1 = F(0.712, 0.561)
        for k in range(1, 12):
            s.line([(x0 + (x1 - x0) * k / 12, y0 + 3), (x0 + (x1 - x0) * k / 12, y1 - 3)], 1.6, col=(170, 178, 186), h=20)
        s.disc((x0 + x1) / 2, (y0 + y1) / 2, 24, col=(236, 238, 240), glow=0.6)
        s.disc((x0 + x1) / 2, (y0 + y1) / 2, 10, col=(255, 252, 240), glow=1.0)
        s.rect(*F(0.745, 0.722), *F(0.965, 0.558), 4, col=(226, 122, 26), paint=0, rough=0.12, metal=0, glow=0.05)
        for k in range(1, 7):
            yy = 0.558 + (0.722 - 0.558) * k / 7
            s.line([F(0.75, yy), F(0.96, yy)], 1.6, col=(196, 96, 16), h=20)
        gap([F(0, 0.765), F(0.90, 0.765)], 2.5)
        # The tail: three-part ribbed lamps, the number between them, the boot's shut line.
        s.rect(*R(0.86, 0.835), *R(0.36, 0.595), 4, **CHROME, h=30)
        for a0, a1, y0, y1, col, gl in ((0.375, 0.845, 0.826, 0.752, (176, 14, 12), 0.65), (0.375, 0.60, 0.742, 0.672, (222, 222, 218), 0.05), (0.61, 0.845, 0.742, 0.672, (176, 14, 12), 0.3), (0.375, 0.845, 0.662, 0.604, (222, 116, 26), 0.05)):
            s.rect(*R(a1, y0), *R(a0, y1), 2, col=col, paint=0, rough=0.12, metal=0, glow=gl, h=0)
            for y in np.arange(y1 + 0.012, y0, 0.013):
                s.line([R(a0 + 0.005, y), R(a1 - 0.005, y)], 1.4, col=tuple(int(v * 0.72) for v in col), h=20)
        s.rect(*R(0.335, 0.765), *R(0, 0.545), 4, **BLACK, h=-40)
        s.rect(*R(0.10, 0.792), *R(0, 0.776), 2, **CHROME, h=30)
        gap([R(0.90, 0.97), R(0.90, 0.572), R(0, 0.572)])
    else:
        # ---- the pickup: a tall blunt grille, stacked lamps, a black bumper with a skid plate.
        s.rect(*F(0, 0.640), *F(1.30, 0.1), **BLACK, h=20)
        s.noise(0, by(0.64), F(1.3, 0)[0], by(0.1), 5, 1.2, 3)
        s.poly([F(0, 0.60), F(0.60, 0.60), F(0.55, 0.48), F(0, 0.48)], col=(10, 10, 11), h=-80)
        for y in (0.51, 0.54, 0.57):
            s.line([F(0, y), F(0.57, y)], 4, col=(44, 44, 46), h=0)
        s.poly([F(0, 0.45), F(0.42, 0.45), F(0.34, 0.34), F(0, 0.34)], col=(150, 152, 154), rough=0.45, metal=0.8, h=30)
        for a in (0.12, 0.24):
            s.line([F(a, 0.44), F(a, 0.35)], 7, col=(40, 40, 42), metal=0, h=-40)
        x, y = F(0.80, 0.545)
        s.disc(x, y, 24, 21, **CHROME)
        s.disc(x, y, 19, 17, col=(226, 230, 234), rough=0.08, metal=0.2, glow=0.35)
        s.rect(*F(0, 0.905), *F(0.52, 0.665), 7, **CHROME, h=50)
        s.rect(*F(0, 0.885), *F(0.50, 0.685), 5, col=(12, 12, 13), paint=0, rough=0.5, metal=0, h=-90)
        for y in np.arange(0.700, 0.885, 0.022):
            s.line([F(0, y), F(0.50, y)], 3.4, col=(52, 52, 54), h=-30)
        s.rect(*F(0, 0.812), *F(0.50, 0.758), **CHROME, h=50)
        s.rect(*F(0, 0.800), *F(0.50, 0.770), col=(150, 152, 155), h=20)
        L = [F(0.545, 0.905), F(1.02, 0.905), F(1.10, 0.86), F(1.06, 0.70), F(0.96, 0.665), F(0.545, 0.665)]
        s.line(L + [L[0]], 5, col=(14, 14, 15), paint=0, rough=0.5, h=-60)
        s.poly(L, col=(30, 32, 35), paint=0, rough=0.06, metal=0.25, h=0)
        for a0, a1 in ((0.565, 0.71), (0.725, 0.87)):
            s.rect(*F(a0, 0.888), *F(a1, 0.768), 6, **dict(CHROME, rough=0.07))
            x, y = F((a0 + a1) / 2, 0.828)
            for k in range(5):
                s.disc(x, y, 27 - k * 5, col=tuple(v - k * 8 for v in (224, 228, 232)), glow=0.12 * k)
            s.disc(x, y, 10, col=(250, 250, 246), glow=1.0)
        s.line([F(0.565, 0.748), F(0.99, 0.748), F(1.05, 0.79), F(1.06, 0.87)], 6, col=(244, 246, 250), glow=0.75)
        s.rect(*F(0.565, 0.733), *F(0.95, 0.682), 4, col=(224, 120, 28), rough=0.1)
        s.poly([F(0.89, 0.888), F(1.01, 0.888), F(1.04, 0.86), F(1.01, 0.77), F(0.89, 0.77)], col=(196, 200, 205), glow=0.1)
        # The tail: upright lamps, the pressed tailgate, a step bumper.
        s.rect(*R(1.0, 0.640), *R(0, 0.1), **BLACK, h=20)
        s.rect(*R(0.90, 0.632), *R(0, 0.50), **CHROME, h=40)
        s.shade_down(R(0.9, 0)[0], by(0.632), 2048, by(0.50), 0.95, 0.60)
        for a in np.arange(0.24, 0.86, 0.028):
            s.line([R(a, 0.628), R(a, 0.612)], 3, col=(40, 40, 42), h=-20)
        s.rect(*R(0.22, 0.63), *R(0, 0.49), **BLACK, h=-30)
        s.rect(*R(1.02, 1.04), *R(0.765, 0.70), 6, col=(14, 12, 12), paint=0, rough=0.5, metal=0, h=-50)
        for y0, y1, col, gl in ((1.028, 0.928, (190, 18, 14), 0.7), (0.918, 0.858, (222, 118, 28), 0.05), (0.848, 0.798, (226, 224, 220), 0.08), (0.788, 0.712, (150, 12, 10), 0.35)):
            s.rect(*R(1.008, y0), *R(0.777, y1), 4, col=col, rough=0.09, glow=gl, h=0)
            for y in np.arange(y1 + 0.014, y0, 0.016):
                s.line([R(0.785, y), R(1.0, y)], 1.5, col=tuple(int(v * 0.75) for v in col), h=15)
        gap([R(0.745, 1.12), R(0.745, 0.655), R(0, 0.655)], 3.2)
        s.rect(*R(0.62, 0.97), *R(0, 0.74), 10, h=-28, col=(240, 240, 240))
        s.rect(*R(0.60, 0.955), *R(0, 0.755), 9, h=0, col=(250, 250, 250))
        s.rect(*R(0.13, 0.985), *R(0, 0.915), 6, **BLACK, h=-40)
        s.rect(*R(0.10, 0.965), *R(0, 0.945), 3, **CHROME, h=30)

    # Road dirt low on the skin all round.
    a = np.asarray(s.im["rough"].crop((0, 0, 4096, 896))).astype(np.float32)
    yy = np.linspace(0, 1, a.shape[0])[:, None]
    rng = np.random.default_rng(5)
    from PIL import Image
    n = np.asarray(Image.fromarray(rng.normal(0, 1, (28, 300)).astype(np.float32)).resize((4096, 896), Image.BICUBIC))
    k = np.clip((yy - 0.62) / 0.38 + n * 0.10, 0, 1) ** 1.5
    s.im["rough"].paste(Image.fromarray(np.clip(a + k * (170 - a) * 0.8 * (a < 170), 0, 255).astype(np.uint8)), (0, 0))

    # ---- from above: bonnet, cowl, roof, boot
    cap = lambda x, z: (car.cx(z), 458 + x * 430)       # noqa: E731
    z0, z1 = c["cabin"]
    xb = c["W"] - c["belt_in"]
    if look == "modern":
        gap([cap(0, c["zf"] + 0.105), cap(0.40, c["zf"] + 0.12), cap(0.62, c["zf"] + 0.24), cap(0.735, c["zf"] + 0.52), cap(0.77, z0 - 0.02)])
        s.line([cap(0.40, c["zf"] + 0.20), cap(0.52, z0 - 0.25)], 9, h=9)
    elif look == "classic":
        gap([cap(0, c["zf"] + 0.10), cap(0.70, c["zf"] + 0.11), cap(0.735, c["zf"] + 0.16), cap(0.735, z0 - 0.02)])
        s.rect(*cap(0.0, c["zf"] + 0.2), *cap(0.20, z0 - 0.2), 8, h=8)
    else:
        gap([cap(0, c["zf"] + 0.10), cap(0.70, c["zf"] + 0.12), cap(0.78, c["zf"] + 0.22), cap(0.79, z0 - 0.02)])
        s.rect(*cap(0.22, c["zf"] + 0.30), *cap(0.60, z0 - 0.14), 18, h=11)
    # The cowl's black grille under the wipers (bowed as the windscreen's foot).
    b0 = c["bow"][0]
    ps = [cap(x, z0 + b0 * (1 - (x / xb) ** 2) - 0.005 - 0.10) for x in np.linspace(0, xb * 0.93, 12)]
    qs = [cap(x, z0 + b0 * (1 - (x / xb) ** 2) + 0.06) for x in np.linspace(xb * 0.93, 0, 12)]
    s.poly(ps + qs, **BLACK, h=-30)
    for k in range(3):
        s.line([(x + 9 + k * 11, y) for x, y in ps], 2.4, col=(8, 8, 8), h=-60)
    r0, r1 = c["roof"]
    if look == "minibus":
        for x in (0.16, 0.38):
            s.line([cap(x, r0 + 0.15), cap(x, r1 - 0.10)], 10, h=12)
    elif look != "pickup":
        b1 = c["bow"][1]
        if look == "modern":
            gap([cap(xb - 0.05, z1 + 0.03), cap(xb - 0.09, c["zr"] - 0.30), cap(0.54, c["zr"] - 0.02)])
            gap([cap(xb - 0.05, z1 + 0.07), cap(0.4, z1 + 0.13), cap(0, z1 + 0.155)])
        else:
            gap([cap(0.72, z1 + 0.05), cap(0.72, c["zr"] - 0.02)])
            gap([cap(0.72, z1 + 0.05), cap(0.4, z1 + 0.09), cap(0, z1 + 0.10)])
    # The roof's two channels.
    xr = c["xroof"]
    s.line([cap(xr - 0.055, r0 + 0.03), cap(xr - 0.055, r1 - 0.03)], 6, col=(28, 28, 29), paint=0, rough=0.7, metal=0, h=-40)
    if look == "pickup":
        for x in (0.10, 0.26, 0.42):
            s.line([cap(x, r0 + 0.12), cap(x, r1 - 0.08)], 12, h=12)
        s.rect(*cap(xb + 0.0, c["bed"][0] - 0.02), *cap(0.95, c["bed"][1]), col=(26, 26, 28), paint=0, rough=0.7, metal=0)

    # ---- pillars, window frames (upright here, leaning with the pillars on the car)
    s.rect(0, 880, 1020, 1076, **PAINT)
    yr_ = c["yroof"]
    belt = mc.lerp(c["top"], 0)
    X = lambda z, t: car.px(z, t)        # noqa: E731
    B0, B1 = c["bpil"]
    xm = (B0 + B1) / 2
    A2, C1 = z0 + c["apil"], z1 - c["cpil"]
    f = 0.014
    s.rect(X(A2 - f, 0)[0], X(0, 0.955)[1], X(C1 + f, 0)[0], 1078, **GLOSS)
    if look == "modern":
        s.rect(0, 880, X(A2, 0)[0], 1078, **GLOSS)
    if look == "minibus":
        s.rect(0, 880, 1020, 1078, **PAINT)
        for a_, b_ in c["panes"]:
            s.rect(X(a_ - 0.03, 0)[0], X(0, 0.95)[1], X(b_ + 0.03, 0)[0], X(0, 0.03)[1], 4, **BLACK)
        gap([X(d1 + 0.02, 0.98), X(d1 + 0.02, 0)], 2)
        gap([X(d2 + 0.02, 0.98), X(d2 + 0.02, 0)], 2)
    elif look != "pickup":
        s.line([X(xm, 0.95), X(xm, 0)], 2, col=(2, 2, 2), h=-60)
    else:
        s.rect(X(B0 - 0.03, 0)[0], 880, X(C1 + f, 0)[0], 1078, **PAINT)
        gap([X(B1 - 0.02, 0.98), X(B1 - 0.02, 0)], 2)
    if look == "classic":
        s.rect(X(A2 - 2 * f, 0)[0], X(0, 0.975)[1], X(C1 + 2 * f, 0)[0], X(0, 0.945)[1], **CHROME, h=30)
        s.rect(0, X(0, 0.05)[1], 1020, X(0, 0.02)[1], **CHROME, h=30)
    s.rect(0, X(0, 0.022)[1], 1020, 1078, **BLACK)

    # ---- flat colours
    for i, (nm, col, ro, me, pa) in enumerate(mc.PATCH_LOOK):
        x, y = 1028 + (i % 16) * 64, 880 + (i // 16) * 64
        s.rect(x, y, x + 64, y + 64, col=col, rough=ro, metal=me, paint=pa, h=0)
        if nm in ("lining", "carpet", "rubber", "well", "bed"):
            s.noise(x, y, x + 64, y + 64, 6, 1, i)
    s.rect(1028, 944, 2048, 1076, **BLACK)

    # ---- wheel face (tyre's side and rim), 250 px to the tyre's edge
    cxw, cyw = 256, 1336
    s.rect(0, 1080, 512, 1592, col=(31, 30, 29), paint=0, rough=0.9, metal=0, h=0)
    rr = 250 * (0.70 if look == "modern" else 0.66)
    for k in range(120):
        t = 2 * math.pi * k / 120
        s.line([(cxw + math.cos(t) * 236, cyw + math.sin(t) * 236), (cxw + math.cos(t) * 252, cyw + math.sin(t) * 252)], 4, col=(20, 19, 19), h=-50)
    for r_ in (228, 206, rr + 10):
        s.d["h"].ellipse([(cxw - r_) * 2, (cyw - r_) * 2, (cxw + r_) * 2, (cyw + r_) * 2], outline=170, width=5)
        s.d["col"].ellipse([(cxw - r_) * 2, (cyw - r_) * 2, (cxw + r_) * 2, (cyw + r_) * 2], outline=(44, 43, 42), width=4)
    alloy = dict(col=(168, 170, 174), rough=0.30, metal=0.85) if look != "pickup" else dict(col=(120, 122, 125), rough=0.38, metal=0.85)
    s.disc(cxw, cyw, rr + 3, **alloy)
    if look not in ("classic", "minibus"):
        # Dark between the spokes, which stand on the sheet where the near wheel's own do: the far
        # wheel, a plain disc, shows the same wheel.
        s.disc(cxw, cyw, rr - 9, col=(20, 20, 21), rough=0.8, metal=0.2)
        px = 250 / c["wr"]
        r0, r1 = 0.03, rr / px - 0.02
        n = 5 if look == "modern" else 6
        for k in range(n):
            a0 = 2 * math.pi * k / n + math.pi / 2
            for sg in ((-1, 1) if look == "modern" else (0,)):
                w0, w1 = (0.027, 0.018) if sg else (0.052, 0.040)
                pts = []
                for r, hw in ((r0, w0), ((r0 + r1) / 2, (w0 + w1) / 2), (r1, w1)):
                    o = a0 + sg * (0.10 + 0.13 * (r - r0) / (r1 - r0))
                    pts.append(((math.cos(o) * r, math.sin(o) * r), (-math.sin(o) * hw, math.cos(o) * hw)))
                l = [(cxw + (p[0] + q[0]) * px, cyw - (p[1] + q[1]) * px) for p, q in pts]
                l += [(cxw + (p[0] - q[0]) * px, cyw - (p[1] - q[1]) * px) for p, q in reversed(pts)]
                s.poly(l, **alloy)
        s.disc(cxw, cyw, 0.05 * px, **alloy)
    if look == "modern":
        for k in range(5):
            t = 2 * math.pi * k / 5 + math.pi / 2
            s.disc(cxw + math.cos(t) * 24, cyw - math.sin(t) * 24, 5, col=(34, 34, 36), h=-60)
        s.disc(cxw, cyw, 14, col=(40, 40, 43), rough=0.3, h=20)
    elif look in ("classic", "minibus"):
        s.disc(cxw, cyw, rr - 3, col=(186, 188, 191), rough=0.28)
        for k in range(16):
            t = 2 * math.pi * k / 16
            p = [(cxw + math.cos(t + d) * q, cyw + math.sin(t + d) * q) for d, q in ((-0.10, rr * 0.70), (0.10, rr * 0.70), (0.085, rr * 0.86), (-0.085, rr * 0.86))]
            s.poly(p, col=(16, 16, 16), rough=0.9, metal=0, h=-70)
        s.disc(cxw, cyw, 30, col=(206, 208, 211), h=20)
        s.disc(cxw, cyw, 17, col=(120, 20, 18), metal=0.2)
    else:
        for k in range(6):
            t = 2 * math.pi * k / 6
            s.disc(cxw + math.cos(t) * 30, cyw + math.sin(t) * 30, 6, col=(30, 30, 32), h=-60)
        s.disc(cxw, cyw, 18, col=(34, 34, 36), rough=0.4, h=20)
    # The tread.
    s.rect(0, 1596, 512, 1668, col=(33, 32, 31), paint=0, rough=0.95, metal=0)
    for k in range(17):
        x = k * 32
        for y0, y1, dx in ((1604, 1620, 8), (1624, 1640, -8), (1644, 1660, 8)):
            s.line([(x, y0), (x + dx, y1)], 5, col=(12, 12, 12), h=-90)
    for y in (1622, 1642):
        s.line([(0, y), (512, y)], 4, col=(12, 12, 12), h=-90)

    # ---- seats: a back over a cushion
    cloth, side = {"minibus": ((58, 78, 108), (40, 42, 46)), "modern": ((116, 104, 88), (60, 56, 52)), "classic": ((96, 62, 44), (74, 47, 34)), "pickup": ((88, 88, 90), (46, 46, 48))}[look]
    s.rect(516, 1080, 1036, 1592, col=side, paint=0, rough=0.88, metal=0, h=0)
    for y0, y1 in ((1084, 1334), (1338, 1588)):
        s.rect(600, y0 + 14, 952, y1 - 10, 22, col=cloth, h=10)
        for k in range(1, 6):
            y = y0 + 14 + (y1 - y0 - 24) * k / 6
            s.line([(612, y), (940, y)], 4, col=tuple(int(v * 0.6) for v in cloth), h=-60)
        for x in (600, 952):
            s.line([(x, y0 + 10), (x, y1 - 6)], 2.5, col=tuple(min(255, int(v * 1.5)) for v in side), h=-50)
    s.noise(516, 1080, 1036, 1592, 5, 1.1, 8)

    # ---- the dashboard, seen from the seats: u left to right, instruments before the left seat
    x0, y0, x1, y1 = 1044, 1084, 1548, 1332
    soft = {"minibus": (46, 46, 47), "modern": (52, 50, 49), "classic": (58, 46, 38), "pickup": (48, 48, 50)}[look]
    s.rect(x0 - 4, y0 - 4, x1 + 4, y1 + 4, col=soft, paint=0, rough=0.82, metal=0, h=0)
    s.noise(x0, y0, x1, y1, 4, 1, 2)
    yt, yb = y0 + (y1 - y0) * 0.35, y0 + (y1 - y0) * 0.78
    if look == "modern":
        s.rect(x0, yt + 58, x1, yt + 66, col=(150, 152, 155), rough=0.3, metal=0.8, h=20)
    s.rect(x0 + 66, yt + 2, x0 + 200, yt + 72, 14, col=(8, 9, 10), rough=0.25, h=-50)
    for xc in (x0 + 102, x0 + 164):
        s.disc(xc, yt + 37, 27, col=(18, 19, 21))
        for k in range(11):
            t = math.radians(215 - k * 25)
            s.line([(xc + math.cos(t) * 20, yt + 37 - math.sin(t) * 20), (xc + math.cos(t) * 26, yt + 37 - math.sin(t) * 26)], 1.8, col=(226, 228, 230), glow=0.25)
        t = math.radians(200)
        s.line([(xc, yt + 37), (xc + math.cos(t) * 19, yt + 37 - math.sin(t) * 19)], 2.4, col=(220, 60, 30), glow=0.4)
    xm_ = (x0 + x1) / 2
    if look == "classic":
        s.rect(xm_ - 44, yt + 12, xm_ + 44, yt + 40, 3, col=(14, 14, 14), rough=0.4)
        for k in (-34, 34):
            s.disc(xm_ + k, yt + 26, 7, col=(150, 150, 150), metal=0.8)
        s.rect(xm_ - 20, yt + 18, xm_ + 20, yt + 28, col=(120, 150, 90), glow=0.15)
    else:
        s.rect(xm_ - 50, yt + 2, xm_ + 50, yt + 52, 5, col=(12, 16, 22), rough=0.1, glow=0.03)
        s.line([(xm_ - 40, yt + 40), (xm_ - 14, yt + 22), (xm_ + 8, yt + 32), (xm_ + 38, yt + 12)], 3, col=(66, 128, 170), glow=0.25)
    for k in range(3):
        s.disc(xm_ - 28 + k * 28, yt + 84, 9, col=(28, 28, 29), h=30)
        s.disc(xm_ - 28 + k * 28, yt + 84, 6, col=(70, 71, 73), metal=0.6)
    for xc in (x0 + 30, xm_ - 74, xm_ + 74, x1 - 30):
        s.rect(xc - 19, yt + 6, xc + 19, yt + 44, 5, col=(14, 14, 15), h=-40)
        for k in range(5):
            s.line([(xc - 16, yt + 12 + k * 7), (xc + 16, yt + 12 + k * 7)], 2, col=(54, 54, 56), h=20)
    s.rect(xm_ + 100, yt + 56, x1 - 8, yb - 6, 6, col=tuple(int(v * 0.9) for v in soft), h=-14)
    s.line([(xm_ + 100, yt + 56), (x1 - 8, yt + 56), (x1 - 8, yb - 6), (xm_ + 100, yb - 6), (xm_ + 100, yt + 56)], 2, col=(14, 14, 14), h=-60)

    # ---- the door's inside
    s.rect(1040, 1344, 1552, 1592, col=soft, paint=0, rough=0.85, metal=0, h=0)
    s.rect(1066, 1396, 1526, 1470, 14, col=cloth, h=-10)
    s.rect(1100, 1462, 1430, 1492, 10, col=tuple(int(v * 0.7) for v in soft), h=60)
    s.rect(1380, 1410, 1440, 1428, 5, **CHROME, h=40)
    s.rect(1070, 1528, 1500, 1580, 10, col=(20, 20, 20), h=-50)
    for k in range(8):
        for j in range(5):
            s.disc(1090 + j * 7, 1500 + k * 7 - 6, 1.6, col=(12, 12, 12), h=-60)

    # ---- the number plate (made up), eastern and western digits
    x0, y0, x1, y1 = 1560, 1080, 1816, 1200
    s.rect(x0, y0, x1, y1, col=(238, 238, 234), paint=0, rough=0.4, metal=0, h=0)
    s.rect(x0 + 5, y0 + 5, x1 - 5, y1 - 5, 5, col=(24, 24, 26), h=20)
    s.rect(x0 + 9, y0 + 9, x1 - 9, y1 - 9, 4, col=(240, 240, 236), h=0)
    num = {"minibus": ("٥١٨٧", "5187"), "modern": ("٤٧٢١", "4721"), "classic": ("٣٨٥٦", "3856"), "pickup": ("٩٢٠٤", "9204")}[look]
    s.text((x0 + x1) / 2, y0 + 38, num[0], 46, mc.FONT, col=(22, 22, 24), h=30)
    s.text((x0 + x1) / 2, y0 + 86, num[1], 38, mc.FONT, col=(22, 22, 24), h=30)

    # ---- the glass: tint, the black baked edge (kept in the metal layer), the heater's wires
    gc = (20, 25, 27)
    s.rect(0, 1672, 2048, 2048, col=gc, paint=0, rough=0.05, metal=0, h=0)
    yb_, yt_ = belt - 0.05, yr_
    gy = lambda y: 1676 + (yt_ - y) / (yt_ - yb_) * 366     # noqa: E731
    edge = dict(col=(7, 7, 8), metal=1, rough=0.2)
    span = yt_ - belt
    y_hi, y_lo = belt + span * 0.92 - 0.035, belt + span * 0.07
    for x0 in (6, 1440):
        # (x by 0.85 m; the glass narrows with the height, its side edge follows.)
        def ex(y):
            t = (y - belt) / span
            return x0 + (xb * (1 - t) + c["xroof"] * t - 0.05) / 0.85 * 490
        s.rect(x0 - 6, gy(yt_), x0 + 520, gy(y_hi - 0.012), **edge)
        s.rect(x0 - 6, gy(y_lo + 0.03), x0 + 520, 2048, **edge)
        s.poly([(ex(yt_), gy(yt_)), (x0 + 560, gy(yt_)), (x0 + 560, 2048), (ex(yb_), 2048)], **edge)
        for k in range(16):
            y = gy(y_hi - 0.012) + 4 + (k % 2) * 5
            s.disc(x0 + k * 22, y, 2.2, **edge)
    s.rect(1434, gy(y_hi - 0.02), 1434 + 480, gy(y_lo + 0.04), h=0)
    for k in range(11):
        y = gy(y_lo + 0.06) + (gy(y_hi - 0.04) - gy(y_lo + 0.06)) * k / 10
        s.line([(1434, y), (1434 + 400, y)], 1.6, col=(58, 34, 20), metal=0.55)
    # The side panes: a thin line all round, the pillar's black where the far car's glass runs under it.
    gx = lambda z: 520 + (z - z0) / (z1 - z0) * 900         # noqa: E731
    s.rect(516, gy(yt_), 1424, gy(y_hi - 0.004), **edge)
    s.rect(516, gy(y_lo + 0.014), 1424, 2048, **edge)
    s.rect(gx(B0 - 0.012), 1672, gx(B1 + 0.012), 2048, **edge)
    for (_, b_), (a_, _) in zip(c.get("panes", [])[:-1], c.get("panes", [])[1:]):
        s.rect(gx(b_ - 0.012), 1672, gx(a_ + 0.012), 2048, **edge)
    s.save(base)
