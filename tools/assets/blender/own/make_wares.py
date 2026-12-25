"""The goods set out before our shops, light enough for a phone: crates of fruit, open sacks of spice,
robes on a rail, bolts and folded cloth, brass pots, stacked basins, trays of bread, cartons. Each is
a few dozen to a few hundred triangles wearing a picture taken of the full thing (goods.py), all of
them on one sheet and so one material.

    python3 tools/assets/blender/own/make_wares.py [--samples 32] [--mesh-only]

assets/models/own/wares/wares.glb (a node each) and wares_2k.png + wares_1k.png."""
import math
import os
import sys
sys.path.insert(0, os.path.dirname(os.path.abspath(__file__)))
import numpy as np
import bpy
from PIL import Image, ImageFilter
import goods as g
from goods import mat, obj, box, crate, pile, sack, garment, bolt, folded, loaf, R
from meshkit import Mesh, write_glb
import street

OUT = os.path.join(g.ROOT, "assets", "models", "own", "wares")
S = 2048
FRUITS = ["orange", "tomato", "cucumber", "apple", "lemon", "aubergine", "pomegranate", "pepper", "potato", "onion", "mango", "date"]
SPICES = [(0.72, 0.20, 0.06), (0.86, 0.60, 0.10), (0.48, 0.30, 0.14), (0.40, 0.44, 0.18), (0.30, 0.16, 0.08), (0.80, 0.68, 0.42), (0.60, 0.10, 0.08), (0.90, 0.84, 0.66)]
ROBES = [((0.93, 0.92, 0.89), 1.25), ((0.12, 0.13, 0.16), 1.25), ((0.55, 0.08, 0.10), 0.95), ((0.10, 0.28, 0.42), 0.95), ((0.72, 0.50, 0.14), 0.95), ((0.12, 0.36, 0.28), 1.25), ((0.42, 0.14, 0.36), 0.95), ((0.62, 0.48, 0.34), 1.25)]
# The sheet: name -> (x, y, w, h) px.
T = {}
for i, f in enumerate(FRUITS):
    T["top_" + f] = ((i % 4) * 256, (i // 4) * 192, 256, 192)
for i in range(8):
    T["spice_%d" % i] = (1024 + (i % 4) * 128, (i // 4) * 128, 128, 128)
T["crate_side"] = (1024, 256, 384, 128)
T["crate_end"] = (1408, 256, 128, 128)
T["sack"] = (1024, 384, 512, 224)
T["bread"] = (1536, 0, 256, 192)
T["cloth_a"] = (1792, 0, 256, 256)
T["cloth_b"] = (1792, 256, 256, 256)
T["carton"] = (1536, 192, 256, 256)
T["bolt_end"] = (1536, 448, 128, 128)
for i in range(8):
    T["robe_%d" % i] = (i * 192, 640, 192, 448)
T["awning"] = (1536, 640, 512, 256)
# Flat colours, 64 px each.
FLAT = {"brass": (0.78, 0.57, 0.24), "copper": (0.70, 0.40, 0.22), "steel": (0.56, 0.57, 0.59), "wood": (0.42, 0.28, 0.16), "dark": (0.12, 0.11, 0.10), "white": (0.85, 0.85, 0.83),
        "red": (0.80, 0.14, 0.11), "blue": (0.12, 0.38, 0.70), "yellow": (0.92, 0.72, 0.12), "green": (0.16, 0.55, 0.32), "pink": (0.86, 0.45, 0.62), "iron": (0.26, 0.26, 0.27),
        "wool_a": (0.46, 0.11, 0.12), "wool_b": (0.15, 0.24, 0.38), "wool_c": (0.80, 0.75, 0.64), "wool_d": (0.18, 0.33, 0.27)}
for i, k in enumerate(FLAT):
    T["flat_" + k] = (1536 + (i % 8) * 64, 912 + (i // 8) * 64, 64, 64)


for i, k in enumerate(street.FLATS):
    T["flat_" + k] = (1792 + (i % 4) * 64, 512 + (i // 4) * 64, 64, 64)
FLAT.update(street.FLATS)
T.update(street.TILES)


def uv(name, u, v, pad=3):
    x, y, w, h = T[name]
    return ((x + pad + u * (w - 2 * pad)) / S, (y + pad + v * (h - 2 * pad)) / S)


# --- the pictures ----------------------------------------------------------------------------------

def shoot(name, build, centre, look, wide, tall, samples, light=1.0):
    """`build()`'s things seen flat along `look` ('down', 'front', 'end'), `wide` x `tall` metres."""
    g.reset(sum(map(ord, name)))
    build()
    sc = bpy.context.scene
    sc.render.engine = "CYCLES"
    sc.cycles.samples = samples
    sc.cycles.use_denoising = True
    sc.render.film_transparent = True
    w = bpy.data.worlds.new("w")
    sc.world = w
    w.use_nodes = True
    w.node_tree.nodes["Background"].inputs[0].default_value = (1, 0.98, 0.95, 1)
    w.node_tree.nodes["Background"].inputs[1].default_value = 0.85 * light
    sun = bpy.data.lights.new("s", "SUN")
    sun.energy, sun.angle = 1.1 * light, 0.9
    o = bpy.data.objects.new("s", sun)
    o.rotation_euler = (0.5, 0.35, 0) if look != "down" else (0.45, 0.4, 0)
    sc.collection.objects.link(o)
    cam = bpy.data.cameras.new("c")
    cam.type = "ORTHO"
    cam.sensor_fit = "HORIZONTAL"
    cam.ortho_scale = wide
    c = bpy.data.objects.new("c", cam)
    c.location, c.rotation_euler = {"down": ((centre[0], centre[1], centre[2] + 3), (0, 0, 0)), "front": ((centre[0], centre[1] - 3, centre[2]), (math.pi / 2, 0, 0)),
                                    "end": ((centre[0] + 3, centre[1], centre[2]), (math.pi / 2, 0, math.pi / 2))}[look]
    sc.collection.objects.link(c)
    sc.camera = c
    x, y, pw, ph = T[name]
    sc.render.resolution_x, sc.render.resolution_y = pw * 2, ph * 2
    # (Stretched to the tile when its shape is not the thing's.)
    k = (tall / wide) / (ph / pw)
    sc.render.pixel_aspect_x, sc.render.pixel_aspect_y = (1.0, k) if k >= 1 else (1 / k, 1.0)
    sc.view_settings.view_transform = "Standard"
    sc.render.image_settings.file_format = "PNG"
    sc.render.image_settings.color_mode = "RGBA"
    sc.render.filepath = "/tmp/own_wares/%s.png" % name
    bpy.ops.render.render(write_still=True)


def pictures(samples, only=None):
    global shoot
    whole = shoot
    if only is not None:
        shoot = lambda n, *a, **k: whole(n, *a, **k) if n in only else None
    os.makedirs("/tmp/own_wares", exist_ok=True)
    for f in FRUITS:
        shoot("top_" + f, lambda: crate((0, 0, 0), 0.5, 0.36, 0.16, f, 3), (0, 0, 0), "down", 0.5, 0.36, samples)
    for i in range(8):
        shoot("spice_%d" % i, lambda: sack((0, 0, 0), 0.25, 0.45, (0.66, 0.54, 0.36), SPICES[i]), (0, 0, 0), "down", 0.54, 0.54, samples)
    shoot("crate_side", lambda: crate((0, 0, 0), 0.5, 0.36, 0.16, "potato", 0), (0, 0, 0.08), "front", 0.5, 0.166, samples)
    shoot("crate_end", lambda: crate((0, 0, 0), 0.5, 0.36, 0.16, "potato", 0), (0, 0, 0.08), "end", 0.36, 0.166, samples)

    def cloth_wall():
        # The sack's weave, flat, with folds towards its neck.
        v, f = [], []
        n, m = 120, 40
        for i in range(n + 1):
            for j in range(m + 1):
                a = i / n * 2 * math.pi
                fold = 0.010 * (0.4 + (j / m) ** 2) * (math.sin(a * 9) + 0.6 * math.sin(a * 17 + 1))
                v.append((i / n * 1.6 - 0.8, -fold - 0.03 * math.sin(j / m * math.pi), j / m * 0.45))
        for i in range(n):
            for j in range(m):
                f.append((i * (m + 1) + j, (i + 1) * (m + 1) + j, (i + 1) * (m + 1) + j + 1, i * (m + 1) + j + 1))
        obj(g._new("weave", v, f, smooth=True), (0, 0, 0), mat((0.66, 0.54, 0.36), 0.95, bump=0.9, scale=110))
        box((0, -0.03, 0.40), (1.6, 0.05, 0.05), mat((0.60, 0.48, 0.32), 0.95, bump=0.9, scale=110))
    shoot("sack", cloth_wall, (0, 0, 0.225), "front", 1.6, 0.45, samples)

    def breads():
        box((0, 0, -0.03), (0.6, 0.45, 0.03), mat(g.WOOD, 0.8, bump=0.5, scale=14))
        for i in range(4):
            for j in range(3):
                for k in range(2):
                    loaf((-0.21 + i * 0.14 + R.uniform(-0.01, 0.01), -0.14 + j * 0.14 + R.uniform(-0.01, 0.01), k * 0.025), 0.075, "flat")
    shoot("bread", breads, (0, 0, 0), "down", 0.6, 0.45, samples)
    for q in "ab":
        def stack():
            box((0, 0.2, 0), (0.7, 0.02, 0.7), mat((0.2, 0.16, 0.12)))
            for i in range(2):
                for k in range(13):
                    folded((-0.165 + i * 0.33, 0, k * 0.05), 0.32, 0.3, 0.05)
        shoot("cloth_" + q, stack, (0, 0, 0.325), "front", 0.66, 0.65, samples)

    def carton():
        box((0, 0, 0), (0.5, 0.5, 0.5), mat((0.66, 0.50, 0.32), 0.9, bump=0.25, scale=30))
        box((0, -0.252, 0), (0.06, 0.004, 0.5), mat((0.78, 0.66, 0.46), 0.3))
        box((0.13, -0.2525, 0.10), (0.15, 0.004, 0.10), mat((0.92, 0.91, 0.88), 0.6))
        for k in range(4):
            box((0.13, -0.255, 0.115 + k * 0.02), (0.12, 0.004, 0.008), mat((0.2, 0.2, 0.2), 0.6))
        box((-0.13, -0.2525, 0.30), (0.16, 0.004, 0.10), mat((0.20, 0.34, 0.50), 0.7))
    shoot("carton", carton, (0, 0, 0.25), "front", 0.5, 0.5, samples)

    def end():
        for k in range(9):
            r = 0.1 * (1 - k / 10)
            obj(g.lathe("ring", [(0, 0), (1, 0), (1, 0.02), (0, 0.02)], 32), (0, 0, k * 0.004), mat((0.9, 0.88, 0.84) if k % 2 else (0.62, 0.60, 0.56), 0.9), scale=(r, r, 0.2))
    shoot("bolt_end", end, (0, 0, 0), "down", 0.2, 0.2, samples)
    for i, (c, h) in enumerate(ROBES):
        def robe():
            garment((0, 0, 0), 0.50, h, c)
            if i in (2, 3, 4, 6):
                # Stitching down the front and round the neck.
                for k in range(22):
                    box((0, -0.13 - 0.022 * k * h * 0.034, -0.16 - k * h * 0.034), (0.05 + 0.03 * (k % 2), 0.01, 0.018), mat((0.88, 0.72, 0.36), 0.5))
                for k in range(9):
                    a = math.pi * k / 8
                    box((0.09 * math.cos(a), -0.10, -0.10 - 0.05 * math.sin(a)), (0.02, 0.01, 0.02), mat((0.88, 0.72, 0.36), 0.5))
        shoot("robe_%d" % i, robe, (0, 0, -(h + 0.09) / 2), "front", 0.62, h + 0.09, samples)

    def awning():
        for i in range(10):
            box((-0.9 + i * 0.2, 0, 0), (0.2, 1.0, 0.004), mat((0.93, 0.91, 0.85) if i % 2 else (0.62, 0.14, 0.12), 0.9, bump=0.3, scale=140))
    shoot("awning", awning, (0, 0, 0), "down", 2.0, 1.0, samples)
    shoot = whole


def sheet():
    os.makedirs(OUT, exist_ok=True)
    im = Image.new("RGBA", (S, S), (90, 78, 62, 255))
    for name, (x, y, w, h) in T.items():
        if name.startswith("flat_"):
            c = tuple(int(v * 255) for v in FLAT[name[5:]])
            im.paste(Image.new("RGBA", (w, h), (*c, 255)), (x, y))
            continue
        t = Image.open("/tmp/own_wares/%s.png" % name).convert("RGBA")
        # Edges bled outwards, so a mipmap at a cut edge does not draw the empty ground in.
        a = np.asarray(t).astype(np.float32)
        rgb, al = a[..., :3] * (a[..., 3:] / 255), a[..., 3:] / 255
        cur, ca = rgb.copy(), al.copy()
        for r in (3, 8, 24, 80):
            f = Image.fromarray(np.concatenate([cur, ca * 255], -1).clip(0, 255).astype(np.uint8), "RGBA").filter(ImageFilter.BoxBlur(r))
            f = np.asarray(f).astype(np.float32)
            b, ba = f[..., :3], f[..., 3:] / 255
            m = (ca < 0.99) & (ba > 0.012)
            cur = np.where(m, cur + b / np.maximum(ba, 0.012) * (1 - ca), cur)
            ca = np.where(m, 1.0, ca)
        o = Image.fromarray(np.clip(cur, 0, 255).astype(np.uint8)).resize((w, h), Image.LANCZOS)
        im.paste(o.convert("RGBA"), (x, y))
    im = im.convert("RGB")
    im.save("/tmp/wares_view.png")
    im.save(os.path.join(OUT, "wares_2k.jpg"), quality=93)
    im.resize((S // 2, S // 2), Image.LANCZOS).save(os.path.join(OUT, "wares_1k.jpg"), quality=93)


# --- the light shapes (game axes: x right, y up, out to the street -z) ------------------------------

def m_crate(f, w=0.5, d=0.36, h=0.16):
    m = Mesh()
    m.new_group()
    for s in (-1, 1):
        z = s * d / 2
        q = [(-w / 2 * s, 0, z), (w / 2 * s, 0, z), (w / 2 * s, h, z), (-w / 2 * s, h, z)]
        n = [uv("crate_side", *p) for p in ((0, 1), (1, 1), (1, 0), (0, 0))]
        m.quad(*q, *n, crease=0.9)
        x = s * w / 2
        q = [(x, 0, d / 2 * s), (x, 0, -d / 2 * s), (x, h, -d / 2 * s), (x, h, d / 2 * s)]
        m.quad(*q, *[uv("crate_end", *p) for p in ((0, 1), (1, 1), (1, 0), (0, 0))], crease=0.9)
    m.new_group()
    nx, nz = 6, 4
    tall = 0.075
    pts = [[(x * w - w / 2, h * 0.86 + (tall * (1 - (2 * x - 1) ** 2) * (1 - (2 * z - 1) ** 2) ** 0.6 + (0.012 * math.sin(i * 2.4 + j * 1.7) if 0 < i < nx and 0 < j < nz else 0)), z * d - d / 2)
            for j, z in enumerate(np.linspace(0, 1, nz + 1))] for i, x in enumerate(np.linspace(0, 1, nx + 1))]
    uvs = [[uv("top_" + f, x, z) for z in np.linspace(0, 1, nz + 1)] for x in np.linspace(0, 1, nx + 1)]
    m.grid(pts, uvs, ("dir", (0, 1, 0)), mirror=False, crease=0.5)
    return m


def m_lathe(prof, uvf, seg=14, crease=0.5):
    m = Mesh()
    m.new_group()
    pts, us = [], []
    for i in range(seg + 1):
        a = 2 * math.pi * i / seg
        pts.append([(r * math.cos(a), y, r * math.sin(a)) for r, y in prof])
        us.append([uvf(i / seg, k, a, r, y) for k, (r, y) in enumerate(prof)])
    for i in range(seg):
        for j in range(len(prof) - 1):
            # (Up the profile, round against the clock seen from above: faces out.)
            m.quad(pts[i][j], pts[i][j + 1], pts[i + 1][j + 1], pts[i + 1][j], us[i][j], us[i][j + 1], us[i + 1][j + 1], us[i + 1][j], crease=crease)
    return m


def m_sack(i):
    h, r = 0.45, 0.25
    side = [(0.21, 0), (0.25, 0.05), (0.262, 0.20), (0.245, 0.36), (0.228, 0.415), (0.262, 0.45)]
    m = m_lathe(side, lambda t, k, a, r_, y: uv("sack", (t * 2) % 1.0001, 1 - y / h), 14)
    top = [(0.262, 0.45), (0.215, 0.44), (0.12, 0.505), (0.0005, 0.55)]
    m.add(m_lathe(top, lambda t, k, a, r_, y: uv("spice_%d" % i, 0.5 + math.cos(a) * r_ / 0.54, 0.5 + math.sin(a) * r_ / 0.54, 0), 14))
    return m


def m_robe(i):
    c, h = ROBES[i]
    m = Mesh()
    w, tall = 0.62, h + 0.09
    k = 0.50
    # The outline, neck to hem with the sleeves, both faces, bellied a little.
    half = [(0.03, 0.075), (0.10 * k * 2, 0.085), (0.50 * k, 0.12), (0.62 * k, 0.17), (0.66 * k, 0.60 / 1.0 * 1.0 if h > 1 else 0.60), (0.46 * k, 0.62), (0.40 * k, 0.32), (0.40 * k, 0.50), (0.46 * k, 0.09 + h * 0.72), (0.52 * k, 0.08 + h)]
    ys = np.linspace(0.075, tall - 0.005, 8)
    def edge(y):
        if y < 0.10:
            return 0.12
        if y < 0.62:
            return 0.31 if y > 0.16 else 0.27
        return 0.20 + 0.055 * (y - 0.62) / max(tall - 0.62, 0.1)
    for s in (1, -1):
        m.new_group()
        pts, us = [], []
        for y in ys:
            e = edge(y)
            row, ur = [], []
            for t in np.linspace(-1, 1, 7):
                row.append((t * e, -y, s * -0.075 * math.sqrt(max(0, 1 - t * t)) * (0.7 + 0.5 * y)))
                ur.append(uv("robe_%d" % i, 0.5 + t * e / w, y / tall))
            pts.append(row)
            us.append(ur)
        m.grid(pts, us, ("dir", (0, 0, -s)), mirror=False, crease=0.2)
    return m


street.UV = uv


def flat(n):
    return uv("flat_" + n, 0.5, 0.5)


def m_pots(kind):
    prof = [(0.10, 0), (0.105, 0.012), (0.165, 0.09), (0.172, 0.14), (0.135, 0.22), (0.072, 0.262), (0.064, 0.30), (0.088, 0.335), (0.06, 0.31)]
    return m_lathe(prof, lambda t, k, a, r, y: flat(kind), 14, 0.4)


def m_basins(kind):
    m = Mesh()
    for k in range(4):
        b = m_lathe(([(0.10, 0.0), (0.21, 0.13), (0.225, 0.137), (0.205, 0.14)] if k == 0 else [(0.18, 0.09), (0.21, 0.13), (0.225, 0.137), (0.205, 0.14)]) + ([(0.10, 0.02), (0.0005, 0.02)] if k == 3 else []), lambda t, q, a, r, y: flat(kind), 12, 0.5)
        m.add(b, lambda p, k=k: np.asarray(p) + np.array([0.004 * k, k * 0.035, 0]))
    return m


def m_cloth(q):
    m = Mesh()
    m.new_group()
    t = "cloth_" + q
    m.box((-0.33, 0, -0.14), (0.33, 0.65, 0.14), (*uv(t, 0, 0), *uv(t, 1, 1)), crease=0.9)
    return m


def m_bolts():
    m = Mesh()
    cols = ["wool_a", "wool_c", "wool_b", "copper", "wool_d", "wool_b"]
    for k, c in enumerate(cols):
        h = 1.05 + 0.13 * ((k * 5) % 3)
        b = m_lathe([(0.075, 0.0), (0.078, 0.01), (0.078, h - 0.01), (0.074, h)], lambda t, q, a, r, y, c=c: flat(c), 9, 0.5)
        b.add(m_lathe([(0.074, h), (0.0005, h)], lambda t, q, a, r, y: uv("bolt_end", 0.5 + math.cos(a) * r / 0.17, 0.5 + math.sin(a) * r / 0.17), 9))
        x, z = -0.36 + 0.145 * k, 0.02 * (k % 2)
        m.add(b, lambda p, x=x, z=z: np.array([p[0] + x + p[1] * 0.03 * (1 if k % 2 else -1), p[1] * 0.985, p[2] + z + p[1] * 0.10]))
    return m


def m_bread():
    m = Mesh()
    m.new_group()
    n = [uv("bread", *p) for p in ((0, 1), (1, 1), (1, 0), (0, 0))]
    m.box((-0.3, 0.0, -0.225), (0.3, 0.05, 0.225), flat("wood"), skip=("+y",), crease=0.9)
    pts = [[(x * 0.6 - 0.3, 0.05 + 0.035 * (1 if 0 < i < 4 and 0 < j < 3 else 0), z * 0.45 - 0.225) for j, z in enumerate((0, 0.08, 0.92, 1))] for i, x in enumerate((0, 0.06, 0.5, 0.94, 1))]
    m.new_group()
    m.grid(pts, [[uv("bread", x, z) for z in (0, 0.08, 0.92, 1)] for x in (0, 0.06, 0.5, 0.94, 1)], ("dir", (0, 1, 0)), mirror=False, crease=0.5)
    return m


def m_cartons():
    m = Mesh()
    r = (*uv("carton", 0, 0), *uv("carton", 1, 1))
    for lo, hi, a in (((-0.30, 0, -0.18), (0.05, 0.32, 0.17), 0.0), ((0.09, 0, -0.14), (0.38, 0.26, 0.15), 0.12), ((-0.24, 0.32, -0.15), (0.03, 0.56, 0.12), -0.15)):
        b = Mesh()
        b.new_group()
        b.box(lo, hi, r, crease=0.9)
        c = (np.array(lo) + np.array(hi)) / 2
        m.add(b, lambda p, a=a, c=c: np.array([c[0] + (p[0] - c[0]) * math.cos(a) - (p[2] - c[2]) * math.sin(a), p[1], c[2] + (p[2] - c[2]) * math.cos(a) + (p[0] - c[0]) * math.sin(a)]))
    return m


def bake(out, path, rays=24):
    metal = [uv("flat_" + k, 0.5, 0.5) for k in ("brass", "copper")]
    ready = {}
    for k, m in out.items():
        N = m.normals()
        A = m.shade(N, rays, 0.7)
        if k.startswith("promenade"):
            # (Its lighter levels keep only its walls' corners, and a wall with four black ones is black.)
            A = np.maximum(A, 0.6)
        ready[k] = m.surfaces(N, A)
        for part in ready[k].values():
            for c in metal:
                part[3][(abs(part[2] - np.array(c)) < 1e-4).all(1), 1] = 1.0
            part[3][(abs(part[2] - np.array(uv("flat_steel", 0.5, 0.5))) < 1e-4).all(1), 1] = 0.45
        t = np.array(m.tris)
        print("street", k, len(m.tris), "tris", t.min((0, 1)).round(2), t.max((0, 1)).round(2))
    write_glb(path, ready)


def meshes():
    out = {}
    for f in FRUITS:
        out["crate_" + f] = m_crate(f)
    for i in range(8):
        out["sack_%d" % i] = m_sack(i)
        out["robe_%d" % i] = m_robe(i)
    for k in ("brass", "copper"):
        out["pot_" + k] = m_pots(k)
    for k in ("red", "blue", "green", "pink"):
        out["basins_" + k] = m_basins(k)
    out["cloth_a"], out["cloth_b"], out["bolts"], out["bread"], out["cartons"] = m_cloth("a"), m_cloth("b"), m_bolts(), m_bread(), m_cartons()
    ready = {}
    for k, m in out.items():
        N = m.normals()
        A = m.shade(N, 24, 0.5) if not k.startswith("robe") else np.ones((len(m.tris), 3))
        ready[k] = m.surfaces(N, A)
        if k.startswith("pot_"):
            # (Metal: told by the second shade coordinate.)
            for part in ready[k].values():
                part[3][:, 1] = 1.0
        print("ware", k, len(m.tris))
    os.makedirs(OUT, exist_ok=True)
    write_glb(os.path.join(OUT, "wares.glb"), ready)


if __name__ == "__main__":
    # (street.py asks this module for its shapes: the one that runs is that one.)
    sys.modules["make_wares"] = sys.modules["__main__"]
    n = int(sys.argv[sys.argv.index("--samples") + 1]) if "--samples" in sys.argv else 32
    only = sys.argv[sys.argv.index("--only") + 1].split(",") if "--only" in sys.argv else None
    if "--mesh-only" not in sys.argv:
        if "--sheet-only" not in sys.argv:
            os.makedirs("/tmp/own_wares", exist_ok=True)
            if "--street" not in sys.argv:
                pictures(n, only)
            street.pictures(shoot, n, only)
        sheet()
    if "--sheet-only" not in sys.argv:
        if "--street" not in sys.argv:
            meshes()
        bake(street.meshes(), os.path.join(OUT, "street.glb"))
