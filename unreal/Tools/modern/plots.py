"""What stands on the empty plots and the wide lawns of a modern district: the heaps, pipes, blocks, barriers and site
cabins of a place that is always being built, desert scrub, boulders and garden shrubs. Cover, where there was none.
Shapes as in things.py (metres, standing on nought). Our own work, drawn from numbers."""

import math

import numpy

from shapes import CONCRETE, EARTH, GLASS, LEAF, PAINT, RUBBER, STEEL, WOOD, bar, box, tube
from things import BLACK, DARK, GREY, PALE, PANE, WHITE, facet, leafy, shape, tapered

SAND, CLAY, STONE = (186, 163, 132), (150, 122, 92), (150, 136, 116)


def mound(s, high_at, half_x, half_z, step, stuff, colour):
    """A heap over an oblong: `high_at(x, z)` its height there, smooth from face to face, nothing drawn where it lies on the ground."""
    nx, nz = int(2 * half_x / step), int(2 * half_z / step)
    first = s.count()
    for j in range(nz + 1):
        for i in range(nx + 1):
            x, z = -half_x + i * step, -half_z + j * step
            dx, dz = high_at(x + 0.05, z) - high_at(x - 0.05, z), high_at(x, z + 0.05) - high_at(x, z - 0.05)
            k = math.sqrt(dx * dx + dz * dz + 0.01)
            y = high_at(x, z)
            g = 0.86 + 0.14 * min(1.0, y / 1.2)
            s.corner((x, y - 0.03, z), (-dx / k, 0.1 / k, -dz / k), (x, z), (float(stuff), 0.0), tuple(int(c * g) for c in colour) + (255,))
    for j in range(nz):
        for i in range(nx):
            a, b, c, d = first + j * (nx + 1) + i, first + j * (nx + 1) + i + 1, first + (j + 1) * (nx + 1) + i + 1, first + (j + 1) * (nx + 1) + i
            if max(s.v[3 * q + 1] for q in (a, b, c, d)) > -0.02:
                s.i.extend((a, d, c, a, c, b))


def heap(peaks, rough):
    """The height of tipped loads run into each other. `peaks`: (x, z, high, how far its foot is)."""
    def at(x, z):
        y = 0.0
        for px, pz, high, foot in peaks:
            d = math.hypot(x - px, z - pz)
            # (Loose stuff lies at its own slope, rounded at the top, run out at the foot.)
            one = high * max(0.0, 1.0 - math.sqrt((d / foot) ** 2 + 0.02) + 0.14) / 1.0
            y = max(y, one) + 0.25 * min(y, one)
        return max(0.0, y * (1.0 + rough * (math.sin(2.1 * x + 1.3 * z) * 0.5 + math.sin(4.7 * x - 3.9 * z + 1.0) * 0.3)) - 0.05)
    return at


def boulder(s, r, middle, wide, high, sides, colour):
    """A stone: a round body cut by planes that lie anyhow, its edges worn, its faces pitted. `sides`: how finely it is drawn."""
    cuts = []
    for _ in range(15):
        a, y = r.uniform(0, 2 * math.pi), r.uniform(-0.5, 1.0)
        k = math.sqrt(max(0.0, 1.0 - y * y))
        cuts.append((k * math.cos(a), y, k * math.sin(a), r.uniform(0.66, 0.98)))
    o = [r.uniform(0, 9) for _ in range(6)]
    rows = max(3, sides // 2)

    def at(j, i):
        a, b = math.pi * (j / rows - 0.5), 2 * math.pi * (i % sides) / sides
        d = (math.cos(a) * math.cos(b), math.sin(a), math.cos(a) * math.sin(b))
        # (The nearest planes together, not the nearest alone: an edge weather has rounded.)
        near = sum(math.exp(-26.0 * h / max(0.05, d[0] * x + d[1] * y + d[2] * z)) for x, y, z, h in cuts) + math.exp(-26.0 * 1.06)
        k = -math.log(near) / 26.0
        rough = 0.030 * math.sin(7.1 * d[0] + 5.3 * d[1] + o[0]) * math.sin(6.3 * d[2] - 4.1 * d[1] + o[1]) + 0.016 * math.sin(17.0 * d[0] + o[2]) * math.sin(15.0 * d[1] + o[3]) + 0.011 * math.sin(29.0 * d[2] + 23.0 * d[1] + o[4]) * math.sin(27.0 * d[0] + o[5])
        k *= 1.0 + rough
        return (middle[0] + d[0] * k * wide, middle[1] + d[1] * k * high, middle[2] + d[2] * k * wide), rough

    first = s.count()
    for j in range(rows + 1):
        for i in range(sides + 1):
            p, rough = at(j, i)
            e, f = (numpy.subtract(at(j, i + 1)[0], at(j, i - 1)[0]), numpy.subtract(at(min(rows, j + 1), i)[0], at(max(0, j - 1), i)[0]))
            n = numpy.cross(f, e)
            k = float(numpy.linalg.norm(n))
            n = tuple(n / k) if k > 1e-9 else (0.0, 1.0 if j else -1.0, 0.0)
            # Hollows hold dust's shade; its foot is stained by the ground.
            g = (1.0 + 4.5 * rough) * (0.80 + 0.20 * min(1.0, max(0.0, p[1]) / (0.35 * high + 0.01)))
            s.corner(p, n, (i / sides * 6.28 * wide, j / rows * 3.14 * high), (float(CONCRETE), 0.0), tuple(max(0, min(255, int(c * g))) for c in colour) + (255,))
    for j in range(rows):
        for i in range(sides):
            a = first + j * (sides + 1) + i
            b, c, d = a + 1, a + sides + 2, a + sides + 1
            s.i.extend((a, d, c, a, c, b))


def ring(s, x, y, z, out, inn, side, stuff, colour, n=22):
    for k in range(n):
        a, b = 2 * math.pi * k / n, 2 * math.pi * (k + 1) / n
        p = lambda q, t: (x, y + q * math.cos(t), z + q * math.sin(t))      # noqa: E731
        facet(s, p(inn, a), p(out, a), p(out, b), p(inn, b), stuff, colour, 0, (x - side, y, z))


def tunnel(s, x, y, z, wide, side, stuff, colour, deep=1.25, n=14):
    """A pipe's inside from its end to its middle."""
    for k in range(n):
        a, b = 2 * math.pi * k / n, 2 * math.pi * (k + 1) / n
        p = lambda u, t: (u, y + wide * math.cos(t), z + wide * math.sin(t))      # noqa: E731
        q = (p(x, a), p(x - side * deep, a), p(x - side * deep, b), p(x, b))
        n_ = (0.0, -math.cos((a + b) / 2), -math.sin((a + b) / 2))
        # (Seen from within: turned to the pipe's own middle.)
        u = [q[1][i] - q[0][i] for i in range(3)]
        v = [q[3][i] - q[0][i] for i in range(3)]
        c = (u[1] * v[2] - u[2] * v[1], u[2] * v[0] - u[0] * v[2], u[0] * v[1] - u[1] * v[0])
        if sum(c[i] * n_[i] for i in range(3)) < 0:
            q = q[::-1]
        s.quad(*q, n_, ((0, 0), (1, 0), (1, 1), (0, 1)), (float(stuff), 0.0), tuple(colour) + (255,))


@shape((0, 0.42, 0, 4.6, 0.84, 3.4), (0.1, 1.05, 0, 2.3, 0.5, 1.7))
def sand_heap(s, r):
    mound(s, heap(((-0.9, 0.1, 1.45, 2.5), (1.1, -0.3, 1.25, 2.3)), 0.07), 3.8, 2.9, 0.24, EARTH, SAND)


@shape((0, 0.5, 0, 6.6, 1.0, 3.6), (-1.0, 1.3, 0, 3.0, 0.7, 1.8))
def spoil_heap(s, r):
    at = heap(((-1.9, 0.0, 1.9, 2.9), (0.9, 0.5, 1.5, 2.6), (2.7, -0.4, 1.05, 2.0)), 0.13)
    mound(s, at, 5.2, 3.3, 0.26, EARTH, CLAY)
    for _ in range(18):      # lumps in it
        x, z, w = r.uniform(-4.0, 4.0), r.uniform(-2.6, 2.6), r.uniform(0.05, 0.14)
        boulder(s, r, (x, at(x, z) + w * 0.35, z), w, w * 0.7, 10, (188, 166, 136))


@shape((0.1, 0.55, 0, 1.9, 1.1, 1.5), (-1.5, 0.3, 0.5, 1.0, 0.6, 0.9))
def boulders(s, r):
    boulder(s, r, (0.1, 0.45, 0.0), 1.25, 0.95, 44, STONE)
    boulder(s, r, (-1.5, 0.22, 0.5), 0.70, 0.56, 32, (160, 146, 124))
    boulder(s, r, (1.45, 0.14, 0.75), 0.48, 0.36, 24, (140, 126, 106))
    for _ in range(9):
        w = r.uniform(0.06, 0.17)
        boulder(s, r, (r.uniform(-2.3, 2.1), w * 0.3, r.uniform(-1.2, 1.5)), w, w * 0.7, 10, STONE)


@shape((0, 0.2, 0, 3.0, 0.4, 0.58), (0, 0.6, 0, 3.0, 0.44, 0.26))
def jersey(s, r):
    """A concrete road barrier, three metres of it, its ends knocked and its feet hollowed for the fork."""
    for x0, x1 in ((-1.5, -0.75), (-0.45, 0.45), (0.75, 1.5)):
        tapered(s, (x0, x1, 0.29, 0.29), (x0, x1, 0.29, 0.29), 0.0, 0.10, CONCRETE, STONE, 0, False)
    for y0, y1, w0, w1, top in ((0.10, 0.20, 0.29, 0.29, False), (0.20, 0.36, 0.29, 0.15, False), (0.36, 0.84, 0.15, 0.10, True)):
        tapered(s, (-1.5, 1.5, w0, w0), (-1.5, 1.5, w1, w1), y0, y1, CONCRETE, (184, 180, 170), 0, top)
    for x in (-1.1, 1.1):
        for side in (1, -1):
            box(s, x - 0.16, x + 0.16, 0.56, 0.68, side * 0.135 - 0.004, side * 0.135 + 0.004, PAINT, (206, 96, 30), 0, "Z" if side > 0 else "z")


@shape((0, 0.62, 0, 2.5, 1.2, 2.9))
def pipes(s, r):
    """Drain pipes of concrete, three and two over them, on timbers."""
    for z, y in ((-0.98, 0.56), (0.0, 0.56), (0.98, 0.56)):
        tube(s, (-1.25, y, z), (1.25, y, z), 0.47, 0.47, CONCRETE, (172, 168, 160), 22, ends=False)
        for side in (1, -1):
            ring(s, side * 1.25, y, z, 0.47, 0.37, side, CONCRETE, (160, 156, 148))
            tunnel(s, side * 1.25, y, z, 0.37, side, CONCRETE, (92, 88, 82))
    for z in (-0.49, 0.49):
        tube(s, (-1.18, 1.37, z), (1.32, 1.37, z), 0.47, 0.47, CONCRETE, (178, 174, 166), 22, ends=False)
        for side in (1, -1):
            ring(s, side * 1.25 + 0.07, 1.37, z, 0.47, 0.37, side, CONCRETE, (160, 156, 148))
            tunnel(s, side * 1.25 + 0.07, 1.37, z, 0.37, side, CONCRETE, (92, 88, 82))
    for x in (-0.8, 0.8):
        box(s, x - 0.06, x + 0.06, 0.0, 0.10, -1.5, 1.5, WOOD, (150, 118, 82))


@shape((0, 0.62, 0, 1.25, 1.25, 1.05))
def block_pallet(s, r):
    """Cement blocks on a pallet, some taken already."""
    for z in (-0.42, 0.0, 0.42):
        box(s, -0.6, 0.6, 0.0, 0.10, z - 0.05, z + 0.05, WOOD, (148, 116, 80))
    for k in range(6):
        box(s, -0.6 + k * 0.205, -0.6 + k * 0.205 + 0.15, 0.10, 0.125, -0.5, 0.5, WOOD, (162, 128, 90))
    for j in range(5):
        for i in range(3):
            for k in range(5):
                if j == 4 and r.random() < 0.45:
                    continue
                x, z = -0.6 + i * 0.402 + r.uniform(-0.006, 0.006), -0.5 + k * 0.2 + r.uniform(-0.004, 0.004)
                g = r.randint(150, 178)
                box(s, x, x + 0.392, 0.13 + j * 0.205, 0.13 + j * 0.205 + 0.198, z, z + 0.19, CONCRETE, (g, g - 2, g - 8), 0, "xXYzZ")


@shape((0, 1.3, 0, 6.06, 2.6, 2.44))
def container(s, r):
    """A shipping container: ribbed steel, its doors at +x. What colour it is its place says."""
    L, W, H, c = 3.03, 1.22, 2.59, (226, 226, 226)
    n = 27
    for side in (1, -1):     # long walls: a rib every 22 cm
        for k in range(n):
            x = -L + 0.12 + k * (2 * L - 0.24) / n
            w = (2 * L - 0.24) / n
            z0, z1 = side * (W - 0.045), side * (W - 0.01)
            pts = ((x, z0), (x + 0.22 * w, z1), (x + 0.5 * w, z1), (x + 0.72 * w, z0), (x + w, z0))
            for a, b in zip(pts, pts[1:]):
                facet(s, (a[0], 0.16, a[1]), (b[0], 0.16, b[1]), (b[0], H - 0.10, b[1]), (a[0], H - 0.10, a[1]), PAINT, c, 0, (x, 1.0, 0))
        box(s, -L, L, 0.0, 0.16, side * W - 0.06, side * W + 0.0, PAINT, (196, 196, 196))
        box(s, -L, L, H - 0.10, H, side * W - 0.06, side * W + 0.0, PAINT, (206, 206, 206))
    for x in (-L, L):
        for z in (-W, W):
            box(s, min(x, x - math.copysign(0.14, x)), max(x, x - math.copysign(0.14, x)), 0, H, min(z, z - math.copysign(0.12, z)), max(z, z - math.copysign(0.12, z)), PAINT, (204, 204, 204))
    for k in range(10):      # the blind end
        z = -W + 0.12 + k * (2 * W - 0.24) / 10
        w = (2 * W - 0.24) / 10
        pts = ((z, -L + 0.06), (z + 0.25 * w, -L + 0.025), (z + 0.5 * w, -L + 0.025), (z + 0.75 * w, -L + 0.06), (z + w, -L + 0.06))
        for a, b in zip(pts, pts[1:]):
            facet(s, (a[1], 0.14, a[0]), (b[1], 0.14, b[0]), (b[1], H - 0.10, b[0]), (a[1], H - 0.10, a[0]), PAINT, c, 0, (0, 1.0, 0))
    for y0, y1 in ((0.0, 0.16), (H - 0.12, H)):
        box(s, -L, -L + 0.08, y0, y1, -W, W, PAINT, (206, 206, 206))
        box(s, L - 0.08, L, y0, y1, -W, W, PAINT, (206, 206, 206))
    box(s, L - 0.10, L - 0.08, 0.14, H - 0.12, -W + 0.06, W - 0.06, RUBBER, BLACK, 0, "X")      # (the seal: nothing is seen between them)
    for side in (1, -1):     # the doors, their bars and handles
        z0, z1 = sorted((side * 0.02, side * (W - 0.12)))
        box(s, L - 0.07, L - 0.03, 0.14, H - 0.12, z0, z1, PAINT, c, 0, "XyYzZ")
        for z in (side * 0.30, side * 0.82):
            tube(s, (L + 0.01, 0.10, z), (L + 0.01, H - 0.08, z), 0.018, 0.018, STEEL, GREY, 8)
            for y in (0.4, 1.3, 2.2):
                box(s, L - 0.03, L + 0.035, y - 0.03, y + 0.03, z - 0.05, z + 0.05, STEEL, GREY)
            bar(s, (L + 0.045, 1.05, z), (L + 0.045, 1.02, z - side * 0.30), 0.03, 0.02, STEEL, GREY)
    box(s, -L + 0.02, L - 0.03, H - 0.06, H - 0.02, -W + 0.03, W - 0.03, PAINT, (188, 186, 182), 0, "Y")
    for side in (1, -1):     # its number, as a pale plate
        box(s, 1.75, 2.75, 2.16, 2.30, side * (W - 0.004) - 0.003, side * (W - 0.004) + 0.003, RUBBER, WHITE, 0, "Z" if side > 0 else "z")


@shape((0, 1.45, 0, 6.06, 2.9, 2.5), (1.2, 0.12, 1.65, 1.2, 0.24, 0.8))
def site_cabin(s, r):
    """A site's office: a white cabin on blocks, a step, two windows, a cooler on its wall."""
    for x in (-2.7, 0.0, 2.7):
        for z in (-0.95, 0.95):
            box(s, x - 0.2, x + 0.2, 0, 0.22, z - 0.2, z + 0.2, CONCRETE, (160, 158, 150))
    box(s, -3.03, 3.03, 0.22, 2.82, -1.22, 1.22, PAINT, (226, 226, 220))
    box(s, -3.08, 3.08, 2.78, 2.9, -1.27, 1.27, PAINT, (70, 92, 116))
    box(s, -3.05, 3.05, 0.2, 0.34, -1.24, 1.24, PAINT, (70, 92, 116), 0, "xXzZ")
    for k in range(1, 6):
        x = -3.03 + k * 1.01
        for side in (1, -1):
            box(s, x - 0.008, x + 0.008, 0.34, 2.78, side * 1.222 - 0.002, side * 1.222 + 0.002, PAINT, (176, 176, 172), 0, "Z" if side > 0 else "z")
    for x0, x1, side in ((-2.3, -1.2, 1), (-0.6, 0.35, 1), (-2.0, -0.6, -1), (0.8, 2.2, -1)):
        z = side * 1.225
        box(s, x0 - 0.05, x1 + 0.05, 1.23, 2.27, min(z, z + side * 0.02), max(z, z + side * 0.02), PAINT, DARK, 0, "xXyYzZ")
        box(s, x0, x1, 1.28, 2.22, min(z, z + side * 0.026), max(z, z + side * 0.026), GLASS, PANE, 0, "Z" if side > 0 else "z")
    box(s, 0.78, 1.66, 0.34, 2.40, 1.22, 1.245, PAINT, (88, 108, 128), 0, "xXyYZ")
    box(s, 1.52, 1.58, 1.28, 1.42, 1.245, 1.30, STEEL, PALE)
    box(s, 0.6, 1.8, 0.0, 0.14, 1.25, 2.05, STEEL, GREY)
    box(s, 0.6, 1.8, 0.14, 0.27, 1.25, 1.65, STEEL, GREY)
    box(s, 2.1, 2.9, 1.75, 2.35, 1.22, 1.52, PAINT, WHITE)
    for k in range(7):
        box(s, 2.16, 2.66, 1.81 + k * 0.07, 1.84 + k * 0.07, 1.52, 1.526, RUBBER, BLACK, 0, "Z")


@shape()
def scrub(s, r):
    """Desert scrub: a low dry bush, more twig than leaf."""
    for _ in range(26):
        a, lean, long_ = r.uniform(0, 6.283), r.uniform(0.25, 1.1), r.uniform(0.28, 0.62)
        b = (math.cos(a) * math.sin(lean) * long_, math.cos(lean) * long_, math.sin(a) * math.sin(lean) * long_)
        tube(s, (b[0] * 0.05, 0, b[2] * 0.05), b, 0.007, 0.003, WOOD, (122, 102, 76), 3, ends=False)
    leafy(s, r, (0, 0.24, 0), 0.50, 0.30, 420, 0.045, ((120, 118, 74), (136, 128, 86), (104, 108, 66), (150, 136, 96)), 0.0)


@shape((0, 0.5, 0, 1.3, 1.0, 1.3))
def shrub(s, r):
    """A garden's round bush, high enough to crouch behind."""
    for k in range(5):
        a = k * 1.257
        tube(s, (0.08 * math.cos(a), 0, 0.08 * math.sin(a)), (0.42 * math.cos(a), 0.55, 0.42 * math.sin(a)), 0.022, 0.01, WOOD, (96, 80, 60), 5, ends=False)
    leafy(s, r, (0.0, 0.58, 0.0), 0.86, 0.62, 3000, 0.066, ((56, 84, 36), (66, 96, 42), (48, 72, 32), (82, 110, 52)), -0.75)


@shape()
def tuft(s, r):
    """A clump of ornamental grass: long blades bowing out."""
    for _ in range(120):
        a, lean, high = r.uniform(0, 6.283), r.uniform(0.12, 0.85), r.uniform(0.45, 0.95)
        c, e = math.cos(a), math.sin(a)
        w, root = r.uniform(0.005, 0.009), r.uniform(0, 0.10)
        g = r.uniform(0.75, 1.15)
        col = tuple(int(v * g) for v in r.choice(((124, 132, 72), (104, 120, 60), (156, 148, 94)))) + (255,)
        last = None
        for k in range(4):
            t = k / 3
            out, y, half = root + math.sin(lean) * high * t * t * 0.9, high * t * (1 - 0.28 * lean * t), w * (1 - 0.85 * t)
            row = ((c * out - e * half, y, e * out + c * half), (c * out + e * half, y, e * out - c * half))
            if last:
                n = (-c * 0.5, 0.75, -e * 0.5)
                for way in (1, -1):
                    q = (last[0], last[1], row[1], row[0])
                    s.quad(*(q if way > 0 else q[::-1]), tuple(v * way for v in n), ((0, 0), (1, 0), (1, 1), (0, 1)), (float(LEAF), 0.0), col)
            last = row
