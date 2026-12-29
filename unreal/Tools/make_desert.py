"""Makes the desert's shapes for Al-Dirah: the dunes past the last houses and the Tuwaiq escarpment
behind them, heaps of sand and stone, worn mud walls, dry grass; and takes the scanned stones and bushes apart.
    python3 unreal/Tools/make_desert.py          (plain Python, about a minute)
Writes glTF to unreal/Import/Desert; Tools/import_desert.py brings it in. The shapes are our own work;
the stones and the bush are Poly Haven's scans of real desert ones, CC0 (docs/ASSETS.md), already in assets/models."""

import json
import math
import os
import random
import struct
from array import array

REPO = os.path.dirname(os.path.dirname(os.path.dirname(os.path.abspath(__file__))))
OUT = os.path.join(REPO, "unreal", "Import", "Desert")
SCANS = os.path.join(REPO, "assets", "models")


# ---- Noise (Perlin's), summed and ridged

random.seed(1902)     # (the year Al-Masmak was taken)
PERM = list(range(256))
random.shuffle(PERM)
PERM += PERM
TURNS = [(math.cos(k * math.pi / 8), math.sin(k * math.pi / 8)) for k in range(16)]


def noise(x, y):
    """About -0.7 to 0.7."""
    fx, fy = math.floor(x), math.floor(y)
    x, y = x - fx, y - fy
    i, j = int(fx) & 255, int(fy) & 255
    u, v = x * x * x * (x * (x * 6 - 15) + 10), y * y * y * (y * (y * 6 - 15) + 10)
    a, b = PERM[i] + j, PERM[i + 1] + j
    g00, g01, g10, g11 = TURNS[PERM[a] & 15], TURNS[PERM[a + 1] & 15], TURNS[PERM[b] & 15], TURNS[PERM[b + 1] & 15]
    n0 = (g00[0] * x + g00[1] * y) * (1 - u) + (g10[0] * (x - 1) + g10[1] * y) * u
    n1 = (g01[0] * x + g01[1] * (y - 1)) * (1 - u) + (g11[0] * (x - 1) + g11[1] * (y - 1)) * u
    return n0 * (1 - v) + n1 * v


def fbm(x, y, octaves=5, gain=0.5):
    total, high = 0.0, 1.0
    for _ in range(octaves):
        total += noise(x, y) * high
        x, y, high = x * 2.03 + 17.1, y * 2.03 - 9.7, high * gain
    return total


def ridged(x, y, octaves=5):
    """Sharp crests, worn valleys: 0 to about 1."""
    total, high, last = 0.0, 0.5, 1.0
    for _ in range(octaves):
        r = 1.0 - min(1.0, abs(noise(x, y)) * 1.7)
        r *= r * last
        total += r * high
        last = r
        x, y, high = x * 2.07 + 5.3, y * 2.07 + 3.1, high * 0.5
    return total


def smooth(a, b, x):
    t = min(1.0, max(0.0, (x - a) / (b - a)))
    return t * t * (3 - 2 * t)


# ---- glTF

def write(name, v, faces, n=None, uv=None):
    """`v` in the rules' frame (metres; x east, y up, z south), faces anticlockwise from outside.
    Unreal reads glTF's (x, y, z) as (x, z, y), and the rules' (x, y, z) are its (-z, x, y): so (-z, y, x)."""
    if n is None:
        n = [[0.0, 0.0, 0.0] for _ in v]
        for a, b, c in faces:
            p, q, r = v[a], v[b], v[c]
            e, f = (q[0] - p[0], q[1] - p[1], q[2] - p[2]), (r[0] - p[0], r[1] - p[1], r[2] - p[2])
            m = (e[1] * f[2] - e[2] * f[1], e[2] * f[0] - e[0] * f[2], e[0] * f[1] - e[1] * f[0])
            for k in (a, b, c):
                n[k][0] += m[0]; n[k][1] += m[1]; n[k][2] += m[2]
    pos, nor = array("f"), array("f")
    lo, hi = [1e9] * 3, [-1e9] * 3
    for p, q in zip(v, n):
        g = (-p[2], p[1], p[0])
        pos.extend(g)
        for k in range(3):
            lo[k], hi[k] = min(lo[k], g[k]), max(hi[k], g[k])
        s = math.sqrt(q[0] * q[0] + q[1] * q[1] + q[2] * q[2]) or 1.0
        nor.extend((-q[2] / s, q[1] / s, q[0] / s))
    index = array("I", [k for f in faces for k in f])
    parts = [(pos, "VEC3", len(v), 5126, 34962), (nor, "VEC3", len(v), 5126, 34962), (index, "SCALAR", len(index), 5125, 34963)]
    where = {"POSITION": 0, "NORMAL": 1}
    if uv:
        parts.append((array("f", [k for p in uv for k in p]), "VEC2", len(v), 5126, 34962))
        where["TEXCOORD_0"] = 3
    data, views, access = b"", [], []
    for k, (a, kind, count, comp, target) in enumerate(parts):
        raw = a.tobytes()
        views.append({"buffer": 0, "byteOffset": len(data), "byteLength": len(raw), "target": target})
        access.append({"bufferView": k, "componentType": comp, "count": count, "type": kind})
        data += raw
    access[0]["min"], access[0]["max"] = [struct.unpack("f", struct.pack("f", x))[0] for x in lo], [struct.unpack("f", struct.pack("f", x))[0] for x in hi]
    with open(os.path.join(OUT, name + ".bin"), "wb") as f:
        f.write(data)
    with open(os.path.join(OUT, name + ".gltf"), "w") as f:
        json.dump({"asset": {"version": "2.0"}, "scene": 0, "scenes": [{"nodes": [0]}], "nodes": [{"mesh": 0, "name": name}],
                   "meshes": [{"name": name, "primitives": [{"attributes": where, "indices": 2}]}],
                   "buffers": [{"uri": name + ".bin", "byteLength": len(data)}], "bufferViews": views, "accessors": access}, f)
    print("%s: %d triangles, %s" % (name, len(faces), " x ".join("%.2f" % (hi[k] - lo[k]) for k in (2, 1, 0))))


def grid(rows, cols, closed):
    """Two triangles a cell, facing up for rows going outward and columns turning from x to z."""
    faces = []
    for i in range(rows - 1):
        for j in range(cols if closed else cols - 1):
            a, b = i * cols + j, i * cols + (j + 1) % cols
            c, d = a + cols, b + cols
            faces += [(a, b, d), (a, d, c)]
    return faces


# ---- Past the last houses: dunes, low rocky hills, and Tuwaiq to the west

NEAR, FAR = 2080.0, 7600.0      # metres from the district's middle; its last houses end at about 1,950
WEST = math.pi                  # (x is east)


def turn_from(a, b):
    return abs((a - b + math.pi) % (2 * math.pi) - math.pi)


def dunes(x, z):
    """Crests across the north wind (the shamal), a long climb and a short slip face, in fields."""
    u = z * 0.94 + x * 0.34 + 90 * fbm(x / 420, z / 420, 3)
    w = x * 0.94 - z * 0.34
    total = 0.0
    for length, high, k in ((210.0, 11.0, 0.0), (74.0, 2.6, 40.0)):
        s = (u + k + 26 * noise(w / (length * 0.8), k)) / length
        s -= math.floor(s)
        climb = s / 0.74 if s < 0.74 else (1 - s) / 0.26
        total += high * smooth(0.0, 1.0, climb) * (0.55 + 0.9 * noise(x / 330 + k, z / 330))
    return total * smooth(-0.22, 0.25, fbm(x / 1100 + 3.3, z / 1100, 3))


def height(x, z, d, a):
    south, west = turn_from(a, math.pi / 2), turn_from(a, WEST)
    plain = 5.0 * fbm(x / 600, z / 600, 4)
    y = max(0.0, dunes(x, z)) + plain
    # Low hills of bare rock to the south and the east, worn into ridges.
    hills = smooth(2700, 4300, d) * smooth(2.5, 1.5, south) * smooth(1.0, 1.5, west)
    if hills > 0:
        y += hills * (150 * max(0.0, ridged(x / 1500, z / 1500) - 0.28) + 9 * fbm(x / 130, z / 130, 4))
    # Tuwaiq: a scarp of flat-lying limestone, cut into headlands and bays, two cliffs with a bench
    # between them over a long skirt of fallen stone; and stacks standing out in front of it.
    reach = smooth(1.45, 1.0, west)
    if reach > 0:
        edge = 4150 + 900 * fbm(math.cos(a) * 3.1, math.sin(a) * 3.1 + 8, 3) + 420 * (0.5 - ridged(x / 900, z / 900, 3)) + 60 * noise(x / 70, z / 70)
        inside = d - edge
        stack = 1200 * (ridged(x / 700 + 9, z / 700, 2) - 0.72)
        inside = max(inside, stack if edge - 900 < d < edge else -1e9)
        top = reach * (215 + 70 * fbm(x / 1300, z / 1300, 3))
        if inside > -430:
            skirt = smooth(-430, 0, inside) ** 1.7 * 0.36
            low = smooth(0, 26, inside) * 0.27
            bench = smooth(26, 130, inside) * 0.05
            high = smooth(130, 158, inside) * 0.27
            crown = smooth(158, 900, inside) * 0.05
            y = y * (1 - 0.9 * smooth(-200, 0, inside)) + top * (skirt + low + bench + high + crown)
            y += 7 * fbm(x / 60, z / 60, 4) * skirt / 0.36
    # It meets the plain the houses stand on.
    return -1.2 + (y + 1.2) * smooth(NEAR, NEAR + 420, d)


def land():
    cols, rings, r = 1536, [], NEAR
    while r < FAR:
        rings.append(r)
        r += 13 + 9 * smooth(NEAR, 3400, r) - 9 * smooth(3300, 3700, r) * smooth(5600, 5000, r) + 40 * smooth(5600, 7000, r)
    v = []
    for r in rings:
        for j in range(cols):
            a = 2 * math.pi * j / cols
            x, z = math.cos(a) * r, math.sin(a) * r
            v.append((x, height(x, z, r, a), z))
    # (Columns turn from x to z, which seen from above in this frame is clockwise: the faces are wound for up.)
    write("Tuwaiq", v, [(a, c, b) for a, b, c in grid(len(rings), cols, True)] if up(v, grid(2, cols, True)[0]) < 0 else grid(len(rings), cols, True))


def up(v, face):
    p, q, r = (v[k] for k in face)
    return (q[2] - p[2]) * (r[0] - p[0]) - (q[0] - p[0]) * (r[2] - p[2])


# ---- What lies about the streets, to the measures of the cover it stands in for

def heap(name, seed):
    """A tipped load of sand and stone that has slid to rest, 3.1 x 2.0 m and 0.96 high (the old
    cover's outline, so it hides what that hid), its foot run out thin over the ground."""
    outline = ((0.0, 0.95), (0.2, 0.93), (0.36, 0.85), (0.55, 0.68), (0.72, 0.49), (0.88, 0.21), (1.0, 0.07), (1.14, 0.015), (1.3, -0.04))
    cols, rows, v = 180, 70, []
    for i in range(rows):
        t = 1.3 * i / (rows - 1)
        for (a, p), (b, q) in zip(outline, outline[1:]):
            if t <= b:
                base = p + (q - p) * smooth(0, 1, (t - a) / (b - a)) * 0.35 + (q - p) * (t - a) / (b - a) * 0.65
                break
        for j in range(cols):
            a = 2 * math.pi * j / cols
            c, s = math.cos(a), math.sin(a)
            slump = 1 + 0.13 * fbm(c * 1.3 + seed, s * 1.3, 3)
            x, z = c * 1.55 * t * slump, s * 1.05 * t * slump
            body = smooth(0.0, 0.3, base)
            y = base + body * (0.11 * fbm(x * 1.7 + seed, z * 1.7, 3) + 0.05 * fbm(x * 7 + seed, z * 7, 3) - 0.05 * ridged(a * 2.2 + seed, t * 0.8, 2) * smooth(0.2, 0.7, t))
            v.append((x, y + 0.012 * noise(x * 22, z * 22 + seed) * smooth(-0.02, 0.05, base), z))
    f = grid(rows, cols, True)
    write(name, v, f if up(v, f[cols * 2 * 20]) > 0 else [(a, c, b) for a, b, c in f])


def worn(name, seed, half, tall, foot, notch):
    """What is left of a mud wall: thick at the foot, rounded by rain, its top eaten away."""
    # The outline across the wall, from one foot over the top to the other; run along its length.
    along, over = int(half[0] * 2 / 0.022), 74
    v = []
    for i in range(along + 1):
        u = 2.0 * i / along - 1
        end = math.sqrt(max(0.0, 1 - max(0.0, (abs(u) - 0.86) / 0.14) ** 2))      # the ends round off
        x = u * half[0]
        top = tall * (1 - notch * (0.5 + 0.9 * fbm(x * 1.1 + seed, seed, 3)) - notch * 1.1 * smooth(0.45, 1.0, u)) * (0.35 + 0.65 * end)
        for j in range(over + 1):
            w = 2.0 * j / over - 1
            side = 1 if w > 0 else -1
            k = abs(w)
            # up the face (k 1 to 0.3), then over the rounded top
            if k > 0.3:
                h = (1 - k) / 0.7
                y, z = top * (0.96 * h), half[1] * (1 + foot * (1 - h) ** 3)
                z -= half[1] * 0.12 * h
            else:
                q = k / 0.3 * math.pi / 2
                y, z = top * (0.96 + 0.07 * math.cos(q)), half[1] * 0.88 * math.sin(q)
            z *= 0.25 + 0.75 * end
            rough = 0.05 * fbm(x * 2.3 + seed + side * 7, y * 2.3, 4) + 0.012 * noise(x * 16, y * 16 + side * 5 + seed)
            z += rough * min(1.0, k * 3)
            v.append((x, y - 0.03 * (k > 0.985), side * z))
    f = grid(along + 1, over + 1, False)
    p, q, r = (v[k] for k in f[(over * 2) * (along // 2) + over])       # a face by the top's middle
    write(name, v, f if up(v, f[(over * 2) * (along // 2) + over]) > 0 else [(a, c, b) for a, b, c in f])


def tussock(name, seed, blades, tall, spread):
    """A clump of dry desert grass (thumam): thin blades from one foot, leaning out and bending over.
    The picture's place says how far up the blade (y) and which blade (x)."""
    pick = random.Random(seed)
    v, n, uv, faces = [], [], [], []
    for b in range(blades):
        a = pick.uniform(0, 2 * math.pi)
        out = pick.random() ** 0.7
        long, wide = tall * pick.uniform(0.55, 1.1) * (1 - 0.25 * out), pick.uniform(0.0022, 0.0045)
        lean, bend = spread * out * pick.uniform(0.5, 1.2), pick.uniform(0.2, 1.3) * (0.4 + out)
        c, s = math.cos(a), math.sin(a)
        x, y, z, face = c * 0.05 * out, -0.02, s * 0.05 * out, pick.uniform(-0.8, 0.8)
        across = (-math.sin(a + face), 0.0, math.cos(a + face))
        tone, steps = pick.random(), 6
        for k in range(steps + 1):
            t = k / steps
            w = wide * (1 - t ** 1.6) + 0.0004
            tilt = lean + bend * t * t
            for side in (-1, 1):
                v.append((x + across[0] * w * side, y, z + across[2] * w * side))
                n.append((c * 0.6 + across[0] * side * 0.3, 0.75, s * 0.6 + across[2] * side * 0.3))
                uv.append((tone, t))
            x, y, z = x + c * math.sin(tilt) * long / steps, y + math.cos(tilt) * long / steps, z + s * math.sin(tilt) * long / steps
        first = len(v) - 2 * (steps + 1)
        for k in range(steps):
            i = first + 2 * k
            faces += [(i, i + 1, i + 3), (i, i + 3, i + 2)]
    write(name, v, faces, n, uv)


def scan(folder, mesh, name):
    """One stone of a scan by itself, standing on the ground at the middle."""
    home = os.path.join(SCANS, folder)
    with open(os.path.join(home, folder + ".gltf")) as f:
        g = json.load(f)
    with open(os.path.join(home, g["buffers"][0]["uri"]), "rb") as f:
        raw = f.read()

    def read(k):
        a = g["accessors"][k]
        b = g["bufferViews"][a["bufferView"]]
        size = {"SCALAR": 1, "VEC2": 2, "VEC3": 3}[a["type"]]
        kind, wide = {5126: ("f", 4), 5125: ("I", 4), 5123: ("H", 2)}[a["componentType"]]
        at, step = b.get("byteOffset", 0) + a.get("byteOffset", 0), b.get("byteStride", size * wide)
        return [struct.unpack_from("<%d%s" % (size, kind), raw, at + step * i) for i in range(a["count"])]

    v, n, uv, faces = [], [], [], []
    for part in g["meshes"][mesh]["primitives"]:      # (a bush's twigs, leaves and stems share one picture)
        first = len(v)
        for into, k in ((v, "POSITION"), (n, "NORMAL"), (uv, "TEXCOORD_0")):
            into += read(part["attributes"][k])
        index = [i[0] + first for i in read(part["indices"])]
        faces += [tuple(index[i:i + 3]) for i in range(0, len(index), 3)]
    mid = [(min(p[k] for p in v) + max(p[k] for p in v)) / 2 for k in (0, 2)]
    write(name, [(p[0] - mid[0], p[1], p[2] - mid[1]) for p in v], faces, n, uv)


if __name__ == "__main__":
    os.makedirs(OUT, exist_ok=True)
    for k in range(3):
        heap("Heap_%d" % k, 3.7 + 11.3 * k)
    worn("MudWall", 2.9, (1.48, 0.25), 1.08, 0.25, 0.16)
    worn("MudLump", 8.1, (0.32, 0.22), 0.34, 0.35, 0.12)
    for k, folder in enumerate(("namaqualand_boulder_02", "namaqualand_boulder_04", "namaqualand_boulder_05")):
        scan(folder, 0, "Boulder_%d" % k)
    for k in range(5):
        scan("namaqualand_stones_01", k, "Stone_%d" % k)
    for k in range(3):
        scan("wild_rooibos_bush", k, "Bush_%d" % k)
    for k, (blades, tall, spread) in enumerate(((330, 0.5, 0.75), (240, 0.36, 1.0), (170, 0.62, 0.5))):
        tussock("Grass_%d" % k, 40 + k, blades, tall, spread)
    land()
