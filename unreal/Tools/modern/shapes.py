"""Corners and faces for the modern districts, in the rules' axes (metres; x east, y up, z south), written the way
city.bin keeps them (Tools/godot/export_city_raw.gd): what WowCityLibrary::ImportCity reads."""

import math
from array import array

import mapbox_earcut
import numpy
import shapely


def rgb(text, k=1.0):
    """#rrggbb to three bytes (`k`: lighter or darker)."""
    return tuple(max(0, min(255, int(round(int(text[i:i + 2], 16) * k)))) for i in (1, 3, 5))


class Skin:
    """The faces of one material."""

    def __init__(self):
        self.v, self.n, self.u, self.w, self.c, self.i = array("f"), array("f"), array("f"), array("f"), array("B"), array("i")

    def count(self):
        return len(self.v) // 3

    def corner(self, p, n, u, w, c):
        self.v.extend(p)
        self.n.extend(n)
        self.u.extend(u)
        self.w.extend(w)
        self.c.extend(c)

    def quad(self, a, b, c, d, n, uv, w, colour):
        """Four corners round, their normal, a (u, v) for each, the two numbers and the four bytes of the whole."""
        k = self.count()
        for p, u in zip((a, b, c, d), uv):
            self.corner(p, n, u, w, colour)
        self.i.extend((k, k + 1, k + 2, k, k + 2, k + 3))

    def add(self, other, at=(0.0, 0.0, 0.0), turn=0.0, size=(1.0, 1.0, 1.0), colour=None):
        """Another skin's faces, turned about the vertical (degrees) and set down."""
        k = self.count()
        v = numpy.frombuffer(other.v, "f4").reshape(-1, 3) * numpy.array(size, "f4")
        n = numpy.frombuffer(other.n, "f4").reshape(-1, 3)
        c, s = math.cos(math.radians(turn)), math.sin(math.radians(turn))
        m = numpy.array(((c, 0, -s), (0, 1, 0), (s, 0, c)), "f4")
        self.v.frombytes((v @ m + numpy.array(at, "f4")).astype("f4").tobytes())
        self.n.frombytes((n @ m).astype("f4").tobytes())
        self.u.extend(other.u)
        self.w.extend(other.w)
        if colour:
            self.c.extend(list(colour) * other.count())
        else:
            self.c.extend(other.c)
        self.i.frombytes((numpy.frombuffer(other.i, "i4") + k).astype("i4").tobytes())


# What a thing is made of, in WowModern.ush's order (WowModernThing): the first of its two numbers. The second is how
# much it shines by itself (a lamp), or a shade of its own.
PAINT, STEEL, CONCRETE, GLASS, LED, ROAD_PAINT, GRANITE, WOOD, LEAF, RUBBER, ROOF, EARTH, CLOTH, MARBLE, PLASTER, SCREEN, PACK = range(17)
# ... and what lies on the ground (WowModernFloor).
ASPHALT, SLABS, BLOCKS, LAWN, SAND, KERB, BED, DECK, TERRAZZO, TACTILE = range(10)


def box(s, x0, x1, y0, y1, z0, z1, stuff, colour, glow=0.0, faces="xXyYzZ"):
    """A box standing square to the axes; `faces`: which of its six (small: the low side)."""
    w, c = (float(stuff), glow), tuple(colour) + ((255,) if len(colour) == 3 else ())
    dx, dy, dz = x1 - x0, y1 - y0, z1 - z0
    if "x" in faces:
        s.quad((x0, y0, z0), (x0, y0, z1), (x0, y1, z1), (x0, y1, z0), (-1, 0, 0), ((0, 0), (dz, 0), (dz, dy), (0, dy)), w, c)
    if "X" in faces:
        s.quad((x1, y0, z1), (x1, y0, z0), (x1, y1, z0), (x1, y1, z1), (1, 0, 0), ((0, 0), (dz, 0), (dz, dy), (0, dy)), w, c)
    if "z" in faces:
        s.quad((x1, y0, z0), (x0, y0, z0), (x0, y1, z0), (x1, y1, z0), (0, 0, -1), ((0, 0), (dx, 0), (dx, dy), (0, dy)), w, c)
    if "Z" in faces:
        s.quad((x0, y0, z1), (x1, y0, z1), (x1, y1, z1), (x0, y1, z1), (0, 0, 1), ((0, 0), (dx, 0), (dx, dy), (0, dy)), w, c)
    if "Y" in faces:
        s.quad((x0, y1, z1), (x1, y1, z1), (x1, y1, z0), (x0, y1, z0), (0, 1, 0), ((0, 0), (dx, 0), (dx, dz), (0, dz)), w, c)
    if "y" in faces:
        s.quad((x0, y0, z0), (x1, y0, z0), (x1, y0, z1), (x0, y0, z1), (0, -1, 0), ((0, 0), (dx, 0), (dx, dz), (0, dz)), w, c)


def bar(s, a, b, wide, high, stuff, colour, glow=0.0):
    """A straight bar from a to b, `wide` across and `high` tall in its own cross-cut."""
    d = numpy.subtract(b, a)
    run = float(numpy.linalg.norm(d))
    if run < 1e-4:
        return
    d = d / run
    side = numpy.cross(d, (0, 1, 0)) if abs(d[1]) < 0.99 else numpy.array((1.0, 0, 0))
    side = side / numpy.linalg.norm(side)
    up = numpy.cross(side, d)
    w, c = (float(stuff), glow), tuple(colour) + ((255,) if len(colour) == 3 else ())
    p = [numpy.add(a, side * (i * wide / 2) + up * (j * high / 2)) for i, j in ((-1, -1), (1, -1), (1, 1), (-1, 1))]
    q = [k + d * run for k in p]
    for k, n in zip(range(4), (-up, side, up, -side)):
        m = (k + 1) % 4
        s.quad(p[k], p[m], q[m], q[k], n, ((0, 0), (wide, 0), (wide, run), (0, run)), w, c)
    s.quad(p[0], p[1], p[2], p[3], -d, ((0, 0), (wide, 0), (wide, high), (0, high)), w, c)
    s.quad(q[0], q[1], q[2], q[3], d, ((0, 0), (wide, 0), (wide, high), (0, high)), w, c)


def tube(s, a, b, r0, r1, stuff, colour, sides=10, glow=0.0, ends=True):
    """A round bar, thinner or thicker at its other end."""
    d = numpy.subtract(b, a)
    run = float(numpy.linalg.norm(d))
    d = d / run
    e = numpy.cross(d, (0, 1, 0)) if abs(d[1]) < 0.99 else numpy.array((1.0, 0, 0))
    e = e / numpy.linalg.norm(e)
    f = numpy.cross(d, e)
    w, c = (float(stuff), glow), tuple(colour) + ((255,) if len(colour) == 3 else ())
    k = s.count()
    for i in range(sides + 1):
        t = 2 * math.pi * i / sides
        n = e * math.cos(t) + f * math.sin(t)
        s.corner(numpy.add(a, n * r0), n, (i / sides * 6.28 * r0, 0), w, c)
        s.corner(numpy.add(b, n * r1), n, (i / sides * 6.28 * r0, run), w, c)
    for i in range(sides):
        j = k + 2 * i
        s.i.extend((j, j + 1, j + 3, j, j + 3, j + 2))
    if ends:
        for p, r, n in ((a, r0, -d), (b, r1, d)):
            k = s.count()
            for i in range(sides):
                t = 2 * math.pi * i / sides
                s.corner(numpy.add(p, (e * math.cos(t) + f * math.sin(t)) * r), n, (math.cos(t) * r, math.sin(t) * r), w, c)
            for i in range(1, sides - 1):
                s.i.extend((k, k + i, k + i + 1))


def polygons(shape, least=0.0):
    """The plain polygons in whatever shapely gave back."""
    if shape is None or shape.is_empty:
        return []
    if shape.geom_type == "Polygon":
        return [shape] if shape.area > least else []
    return [q for g in getattr(shape, "geoms", ()) for q in polygons(g, least)]


def triangles(polygon):
    """(its corners [(x, z)], the triangles between them)."""
    rings = [numpy.asarray(r.coords)[:-1, :2] for r in (polygon.exterior, *polygon.interiors)]
    rings = [r for r in rings if len(r) > 2]
    at = numpy.concatenate(rings)
    ends = numpy.cumsum([len(r) for r in rings]).astype("uint32")
    return at, mapbox_earcut.triangulate_float64(at, ends).reshape(-1, 3)


def flat(s, shape, y, stuff, colour, glow=0.0, up=True, least=0.02):
    """A level face: a floor (or, `up` false, a ceiling). Its picture lies by the world's own metres."""
    w, c = (float(stuff), glow), tuple(colour) + ((255,) if len(colour) == 3 else ())
    n = (0.0, 1.0 if up else -1.0, 0.0)
    for p in polygons(shape, least):
        at, tri = triangles(p)
        if not len(tri):
            continue
        k = s.count()
        for x, z in at:
            s.corner((x, y, z), n, (x, z), w, c)
        s.i.extend((tri.reshape(-1) + k).astype("i4").tolist())


def ring_of(coords):
    """A ring's corners, each once, going round so that its outside is on the right hand of who looks along it (x east, z south)."""
    r = [tuple(map(float, p[:2])) for p in coords]
    if r[0] == r[-1]:
        r = r[:-1]
    area = sum(a[0] * b[1] - b[0] * a[1] for a, b in zip(r, r[1:] + r[:1]))
    return r if area < 0 else r[::-1]


def edges(shape):
    """(a, b, the outward normal (x, z), length) round a polygon and its holes, a to b to the right of one who faces it."""
    for p in polygons(shape):
        for k, r in enumerate((p.exterior, *p.interiors)):
            ring = ring_of(r.coords)
            if k:
                ring = ring[::-1]
            for a, b in zip(ring, ring[1:] + ring[:1]):
                dx, dz = b[0] - a[0], b[1] - a[1]
                run = math.hypot(dx, dz)
                if run > 1e-3:
                    yield a, b, (-dz / run, dx / run), run


def wall(s, a, b, n, y0, y1, uv, w, colour):
    """An upright face from a to b; `uv`: (u0, u1, v0, v1)."""
    u0, u1, v0, v1 = uv
    c = tuple(colour) + ((255,) if len(colour) == 3 else ())
    s.quad((a[0], y0, a[1]), (b[0], y0, b[1]), (b[0], y1, b[1]), (a[0], y1, a[1]), (n[0], 0.0, n[1]), ((u0, v0), (u1, v0), (u1, v1), (u0, v1)), w, c)


def skirt(s, shape, y0, y1, stuff, colour, glow=0.0):
    """The upright faces round a shape, of one stuff."""
    for a, b, n, run in edges(shape):
        wall(s, a, b, n, y0, y1, (0.0, run, 0.0, y1 - y0), (float(stuff), glow), colour)


def slab(s, shape, y0, y1, stuff, colour, glow=0.0, under=True):
    """A plate: its top, its edges and its underside."""
    flat(s, shape, y1, stuff, colour, glow)
    if under:
        flat(s, shape, y0, stuff, colour, glow, up=False)
    skirt(s, shape, y0, y1, stuff, colour, glow)


def band(s, shape, out, y0, y1, stuff, colour, glow=0.0, inward=0.02):
    """A ledge round a shape, standing `out` from it."""
    try:
        ring = shape.buffer(out, join_style="mitre", mitre_limit=2.0).difference(shape.buffer(-inward, join_style="mitre"))
    except shapely.errors.GEOSException:
        return
    slab(s, ring, y0, y1, stuff, colour, glow)


def turned(s, x, y, z, line, stuff, colour, sides=24):
    """What a lathe makes: `line` from foot to top, (how far from the middle, how high)."""
    w, c = (float(stuff), 0.0), tuple(colour) + (255,)
    first = s.count()
    for k, (r, h) in enumerate(line):
        a, b = line[max(0, k - 1)], line[min(len(line) - 1, k + 1)]
        up, out = a[0] - b[0], b[1] - a[1]
        long_ = math.hypot(up, out) or 1.0
        for i in range(sides + 1):
            t = 2 * math.pi * i / sides
            s.corner((x + r * math.cos(t), y + h, z + r * math.sin(t)), (math.cos(t) * out / long_, up / long_, math.sin(t) * out / long_), (t * max(r, 0.1), h), w, c)
    for k in range(len(line) - 1):
        for i in range(sides):
            j = first + k * (sides + 1) + i
            s.i.extend((j, j + 1, j + sides + 2, j, j + sides + 2, j + sides + 1))


class Book:
    """city.bin and what city.json tells of it."""

    def __init__(self):
        self.bytes, self.meshes, self.instances = bytearray(), [], []

    def section(self, s, material):
        at = len(self.bytes)
        for a in (s.v, s.n, s.u, s.w, s.c, s.i):
            self.bytes += a.tobytes()
        return dict(at=at, material=material, vertices=s.count(), indices=len(s.i))

    def mesh(self, name, skins, origin=None, field=0.0):
        """`skins`: {material: Skin}. With an origin it stands where it is made; without, it is a thing set down by `place`.
        `field`: how fine bounced light and far shadows know it, in metres (0: they do not)."""
        kept = [(m, s) for m, s in skins.items() if s.count()]
        if not kept:
            return
        out = dict(name=name, field=field)
        if origin is not None:
            out["origin"] = list(origin)
            for _, s in kept:
                v = numpy.frombuffer(s.v, "f4").reshape(-1, 3) - numpy.array(origin, "f4")
                s.v = array("f", v.astype("f4").tobytes())
        out["sections"] = [self.section(s, m) for m, s in kept]
        self.meshes.append(out)

    def place(self, name, places):
        """`places`: (x, y, z, turn in degrees, (sizes), (r, g, b, a) nought to one)."""
        rows = array("f")
        for x, y, z, turn, size, paint in places:
            rows.extend(basis(turn, size))
            rows.extend((x, y, z))
            rows.extend(paint)
            rows.extend((0.0,) * 4)
        self.instances.append(dict(mesh=name, at=len(self.bytes), count=len(places)))
        self.bytes += rows.tobytes()

    def raw(self, a):
        at = len(self.bytes)
        self.bytes += a.tobytes()
        return at


def basis(turn, size):
    """Three columns of a turn about the vertical and a size. (A thing's own +z looks along (sin, cos) of its turn.)"""
    c, s = math.cos(math.radians(turn)), math.sin(math.radians(turn))
    return (c * size[0], 0.0, -s * size[0], 0.0, size[1], 0.0, s * size[2], 0.0, c * size[2])
