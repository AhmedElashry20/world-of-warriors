"""Things sold in our shops, made in Blender from code: tins, jars, bottles, boxes with labels of names that
do not exist, sacks heaped with spice, crates of fruit, cloth in rolls and folds, bread, brass, books.
Used by make_shops.py (the rooms behind the shops' glass) and make_stalls.py. Blender axes: x right,
y away from the street, z up; metres. Everything here is our own design."""
import math
import os
import random
import bpy
import numpy as np
from PIL import Image, ImageDraw, ImageFont

ROOT = os.path.abspath(os.path.join(os.path.dirname(__file__), "..", "..", "..", ".."))
FONT = os.path.join(ROOT, "assets", "fonts", "IBMPlexSansArabic-Bold.ttf")
_mats, _meshes, _labels = {}, {}, {}
R = random.Random(7)


def reset(seed=7):
    bpy.ops.wm.read_factory_settings(use_empty=True)
    _mats.clear(); _meshes.clear(); _labels.clear()
    R.seed(seed)


def srgb(c):
    return tuple((v / 12.92 if v <= 0.04045 else ((v + 0.055) / 1.055) ** 2.4) for v in c)


def mat(col, rough=0.6, metal=0.0, glow=0.0, clear=0.0, img=None, bump=0.0, scale=40.0):
    key = (tuple(round(c, 3) for c in col), rough, metal, glow, clear, img.name if img else None, bump, scale)
    if key in _mats:
        return _mats[key]
    m = bpy.data.materials.new("m%d" % len(_mats))
    m.use_nodes = True
    nt = m.node_tree
    b = nt.nodes["Principled BSDF"]
    b.inputs["Base Color"].default_value = (*srgb(col), 1)
    b.inputs["Roughness"].default_value = rough
    b.inputs["Metallic"].default_value = metal
    if glow:
        b.inputs["Emission Color"].default_value = (*srgb(col), 1)
        b.inputs["Emission Strength"].default_value = glow
    if clear:
        b.inputs["Transmission Weight"].default_value = clear
        b.inputs["IOR"].default_value = 1.2
    if img:
        t = nt.nodes.new("ShaderNodeTexImage")
        t.image = img
        nt.links.new(t.outputs["Color"], b.inputs["Base Color"])
        if glow:
            nt.links.new(t.outputs["Color"], b.inputs["Emission Color"])
    if bump:
        n = nt.nodes.new("ShaderNodeTexNoise")
        n.inputs["Scale"].default_value = scale
        n.inputs["Detail"].default_value = 4
        co = nt.nodes.new("ShaderNodeTexCoord")
        nt.links.new(co.outputs["Object"], n.inputs["Vector"])
        bp = nt.nodes.new("ShaderNodeBump")
        bp.inputs["Strength"].default_value = bump
        bp.inputs["Distance"].default_value = 0.01
        nt.links.new(n.outputs["Fac"], bp.inputs["Height"])
        nt.links.new(bp.outputs["Normal"], b.inputs["Normal"])
        if not img:
            mx = nt.nodes.new("ShaderNodeMix")
            mx.data_type = "RGBA"
            mx.blend_type = "MULTIPLY"
            mx.inputs["Factor"].default_value = min(1.0, bump)
            mx.inputs["A"].default_value = (*srgb(col), 1)
            rp = nt.nodes.new("ShaderNodeValToRGB")
            rp.color_ramp.elements[0].color = (0.35, 0.35, 0.35, 1)
            rp.color_ramp.elements[1].color = (1.4, 1.4, 1.4, 1)
            nt.links.new(n.outputs["Fac"], rp.inputs["Fac"])
            nt.links.new(rp.outputs["Color"], mx.inputs["B"])
            nt.links.new(mx.outputs["Result"], b.inputs["Base Color"])
    _mats[key] = m
    return m


def obj(mesh, at, m=None, rot=(0, 0, 0), scale=(1, 1, 1)):
    o = bpy.data.objects.new("o", mesh)
    o.location, o.rotation_euler, o.scale = at, rot, scale
    bpy.context.scene.collection.objects.link(o)
    if m is not None:
        if not mesh.materials:
            mesh.materials.append(None)
        o.material_slots[0].link = "OBJECT"
        o.material_slots[0].material = m
    return o


def _new(name, verts, faces, uvs=None, smooth=False):
    me = bpy.data.meshes.new(name)
    me.from_pydata([tuple(v) for v in verts], [], [tuple(f) for f in faces])
    if uvs:
        l = me.uv_layers.new()
        for p in me.polygons:
            for k, li in enumerate(p.loop_indices):
                l.data[li].uv = uvs[p.index][k]
    if smooth:
        me.polygons.foreach_set("use_smooth", [True] * len(me.polygons))
    me.materials.append(None)
    return me


def cube_mesh(bevel=0.0):
    key = ("cube", bevel)
    if key not in _meshes:
        v = [(x, y, z) for z in (-.5, .5) for y in (-.5, .5) for x in (-.5, .5)]
        f = [(0, 1, 5, 4), (3, 2, 6, 7), (1, 3, 7, 5), (2, 0, 4, 6), (4, 5, 7, 6), (2, 3, 1, 0)]
        u = [[(0, 0), (1, 0), (1, 1), (0, 1)]] * 6
        _meshes[key] = _new("cube", v, f, u)
    return _meshes[key]


def box(at, size, m, rot=(0, 0, 0)):
    """A box standing on `at` (its bottom's middle)."""
    o = obj(cube_mesh(), (at[0], at[1], at[2] + size[2] / 2), m, rot, size)
    return o


def lathe(name, prof, seg=20, smooth=True):
    """A turned shape from (radius, height) pairs, its UV round and up."""
    if name in _meshes:
        return _meshes[name]
    v, f, u = [], [], []
    n = len(prof)
    for i in range(seg + 1):
        a = 2 * math.pi * i / seg
        for r, z in prof:
            v.append((r * math.cos(a), r * math.sin(a), z))
    H = prof[-1][1] or 1
    for i in range(seg):
        for j in range(n - 1):
            f.append((i * n + j, (i + 1) * n + j, (i + 1) * n + j + 1, i * n + j + 1))
            u.append([(i / seg * 2, prof[j][1] / H), ((i + 1) / seg * 2, prof[j][1] / H), ((i + 1) / seg * 2, prof[j + 1][1] / H), (i / seg * 2, prof[j + 1][1] / H)])
    _meshes[name] = _new(name, v, f, u, smooth)
    return _meshes[name]


def ball():
    if "ball" not in _meshes:
        import bmesh
        me = bpy.data.meshes.new("ball")
        b = bmesh.new()
        bmesh.ops.create_icosphere(b, subdivisions=2, radius=1)
        b.to_mesh(me); b.free()
        me.polygons.foreach_set("use_smooth", [True] * len(me.polygons))
        me.materials.append(None)
        _meshes["ball"] = me
    return _meshes["ball"]


# --- labels ----------------------------------------------------------------------------------------
WORDS = ["النخلة", "الواحة", "الريف", "السنابل", "الهلال", "الديرة", "الفجر", "الينبوع", "المذاق", "البستان", "الصفوة", "الزهور"]


def label(kind, k):
    """A made-up pack: bands, a disc, a word. `kind` box, tin, book, case."""
    key = (kind, k)
    if key in _labels:
        return _labels[key]
    r = random.Random(k * 977 + len(kind))
    pal = [(196, 40, 32), (232, 176, 38), (30, 96, 60), (24, 74, 140), (238, 232, 216), (120, 36, 90), (226, 110, 30), (60, 140, 150), (40, 38, 40), (150, 190, 70)]
    a, b, c = r.sample(pal, 3)
    im = Image.new("RGB", (128, 128), a)
    d = ImageDraw.Draw(im)
    if kind == "book":
        d.rectangle([0, 12, 128, 18], fill=(214, 180, 90)); d.rectangle([0, 108, 128, 114], fill=(214, 180, 90))
        d.rectangle([20, 44, 108, 84], fill=b)
    elif kind == "case":
        im = Image.new("RGB", (128, 128), (16, 18, 22))
        d = ImageDraw.Draw(im)
        for y in range(128):
            t = y / 128
            d.line([(0, y), (128, y)], fill=tuple(int(a[i] * (1 - t) + b[i] * t) for i in range(3)))
        d.ellipse([40, 30, 90, 80], fill=c)
    else:
        style = r.randrange(4)
        if style == 0:
            d.rectangle([0, 72, 128, 128], fill=b); d.ellipse([34, 58, 94, 118], fill=c)
        elif style == 1:
            d.polygon([(0, 128), (128, 40), (128, 128)], fill=b); d.rectangle([0, 0, 128, 10], fill=c)
        elif style == 2:
            d.rectangle([12, 12, 116, 116], fill=b); d.ellipse([40, 66, 88, 112], fill=c)
        else:
            for i in range(0, 128, 24):
                d.rectangle([0, i, 128, i + 10], fill=b)
            d.rectangle([10, 34, 118, 94], fill=c)
        f = ImageFont.truetype(FONT, 27)
        w = r.choice(WORDS)
        d.text((64, 42 if style != 3 else 62), w, font=f, fill=(250, 248, 240) if sum(a if style != 3 else c) < 400 else (30, 28, 28), anchor="mm", stroke_width=1, stroke_fill=a if style != 3 else c)
    p = "/tmp/own_labels"
    os.makedirs(p, exist_ok=True)
    fn = f"{p}/{kind}_{k}.png"
    im.save(fn)
    _labels[key] = bpy.data.images.load(fn)
    return _labels[key]


def lab(kind="box", n=24, rough=0.45, glow=0.0):
    return mat((1, 1, 1), rough, img=label(kind, R.randrange(n)), glow=glow)


# --- single things ---------------------------------------------------------------------------------
def tin(at, r=0.04, h=0.11):
    obj(lathe("tin", [(0, 0), (1, 0), (1, 0.03), (0.96, 0.05), (0.96, 0.95), (1, 0.97), (1, 1), (0.9, 1), (0.9, 0.97), (0, 0.97)], 16), at, lab("tin", 14, 0.35), (0, 0, R.uniform(0, 6)), (r, r, h))


BOTTLE = [(0, 0), (0.95, 0), (1, 0.04), (1, 0.55), (0.9, 0.66), (0.42, 0.80), (0.36, 0.92), (0.40, 0.92), (0.40, 1.0), (0, 1.0)]
JAR = [(0, 0), (0.92, 0), (1, 0.05), (1, 0.72), (0.80, 0.82), (0.80, 0.84), (0.86, 0.84), (0.86, 1.0), (0, 1.0)]
POT = [(0, 0), (0.55, 0), (0.60, 0.04), (0.95, 0.30), (1.0, 0.45), (0.80, 0.68), (0.42, 0.80), (0.38, 0.90), (0.50, 1.0), (0.46, 1.0), (0.30, 0.9), (0, 0.88)]
BOWL = [(0, 0.05), (0.45, 0.0), (0.5, 0.05), (0.85, 0.55), (1.0, 1.0), (0.96, 1.0), (0.8, 0.55), (0.45, 0.12), (0, 0.10)]
LANTERN = [(0, 0), (0.7, 0), (0.75, 0.06), (0.55, 0.10), (0.95, 0.24), (1.0, 0.45), (0.80, 0.62), (0.45, 0.70), (0.5, 0.74), (0.25, 0.86), (0.08, 0.92), (0.08, 1.0), (0, 1.0)]


def bottle(at, r=0.036, h=0.27, col=None):
    c = col or R.choice([(0.55, 0.12, 0.05), (0.85, 0.5, 0.05), (0.15, 0.4, 0.15), (0.75, 0.78, 0.8), (0.3, 0.12, 0.05)])
    obj(lathe("bottle", BOTTLE), at, mat(c, 0.12), scale=(r, r, h))
    box((at[0], at[1] - r * 0.86, at[2] + h * 0.18), (r * 1.3, r * 0.4, h * 0.3), lab("box", 16))


def jar(at, r=0.06, h=0.18, col=(0.6, 0.3, 0.1), lid=(0.75, 0.6, 0.25)):
    obj(lathe("jar", JAR), at, mat(col, 0.25, bump=0.5, scale=90), scale=(r, r, h))
    obj(lathe("lid", [(0, 0), (1, 0), (1, 1), (0, 1)]), (at[0], at[1], at[2] + h * 0.84), mat(lid, 0.3, 0.8), scale=(r * 0.9, r * 0.9, h * 0.18))


def heap(at, r, h, col, grain=70):
    """A cone of something loose."""
    prof = [(1, 0), (0.86, 0.16), (0.6, 0.46), (0.32, 0.80), (0.12, 0.97), (0, 1.0)]
    obj(lathe("heap", prof, 24), at, mat(col, 0.95, bump=0.9, scale=grain), scale=(r, r, h))


def sack(at, r=0.25, h=0.5, col=(0.62, 0.50, 0.34), fill=(0.7, 0.3, 0.08)):
    prof = [(0, 0), (0.85, 0), (1.0, 0.12), (1.04, 0.45), (0.98, 0.80), (0.90, 0.92), (1.02, 0.97), (1.06, 1.0), (1.0, 1.04), (0.90, 0.98), (0.86, 0.92), (0, 0.92)]
    obj(lathe("sack", prof, 26), at, mat(col, 0.95, bump=0.8, scale=120), (0, 0, R.uniform(0, 6)), (r * R.uniform(0.95, 1.05), r, h))
    heap((at[0], at[1], at[2] + h * 0.90), r * 0.88, r * 0.55, fill)


FRUIT = {"orange": ((0.93, 0.48, 0.06), 0.040, 1.0), "apple": ((0.72, 0.09, 0.07), 0.038, 0.92), "lemon": ((0.94, 0.82, 0.14), 0.030, 1.3),
         "tomato": ((0.82, 0.14, 0.06), 0.036, 0.85), "cucumber": ((0.20, 0.42, 0.13), 0.022, 3.4), "aubergine": ((0.17, 0.06, 0.16), 0.040, 2.2),
         "pomegranate": ((0.68, 0.16, 0.14), 0.050, 0.95), "pepper": ((0.32, 0.55, 0.12), 0.034, 1.4), "potato": ((0.66, 0.50, 0.28), 0.036, 1.4),
         "onion": ((0.60, 0.24, 0.30), 0.037, 0.95), "date": ((0.30, 0.12, 0.05), 0.016, 1.8), "melon": ((0.30, 0.45, 0.16), 0.12, 1.15),
         "mango": ((0.90, 0.60, 0.12), 0.045, 1.35), "guava": ((0.72, 0.78, 0.32), 0.036, 1.0)}


def pile(at, w, d, kind, layers=2, tilt=0.0, sheen=0.35):
    """Fruit laid in a tray w x d, heaped a little to the middle."""
    col, r, lon = FRUIT[kind]
    ct, st = math.cos(tilt), math.sin(tilt)
    for k in range(layers):
        nx, ny = max(1, int(w / (2 * r * (lon if lon > 1.6 else 1.02)))), max(1, int(d / (2 * r * 1.02)))
        for i in range(nx):
            for j in range(ny):
                x = (i + 0.5 + 0.5 * (k % 2) * (1 if nx > 1 else 0)) / nx * w - w / 2 + R.uniform(-0.12, 0.12) * r
                y = (j + 0.5 + 0.5 * (k % 2) * (1 if ny > 1 else 0)) / ny * d - d / 2 + R.uniform(-0.12, 0.12) * r
                if abs(x) > w / 2 - r * 0.5 or abs(y) > d / 2 - r * 0.5 or (k and R.random() < 0.18 * k):
                    continue
                z = r * (0.9 + 1.55 * k) + 0.25 * r * (1 - (2 * x / w) ** 2)
                c = tuple(min(1, max(0, v * R.uniform(0.82, 1.15))) for v in col)
                c = tuple(round(v * 12) / 12 for v in c)
                rot = (R.uniform(0, 6), R.uniform(0, 6), R.uniform(0, 6)) if lon < 1.6 else (R.uniform(-0.15, 0.15), 0, R.uniform(-0.2, 0.2))
                obj(ball(), (at[0] + x, at[1] + y * ct - z * st, at[2] + z * ct + y * st), mat(c, sheen, bump=0.15, scale=60), rot, (r * lon, r, r))


WOOD = (0.55, 0.38, 0.22)


def crate(at, w=0.5, d=0.36, h=0.16, kind="orange", layers=2, tilt=0.0, col=WOOD):
    """A slatted crate full of fruit, tilted towards the street by `tilt`."""
    ct, st = math.cos(tilt), math.sin(tilt)
    m = mat(col, 0.85, bump=0.6, scale=25)
    def put(p, size):
        x, y, z = p
        o = obj(cube_mesh(), (at[0] + x, at[1] + y * ct - z * st, at[2] + z * ct + y * st), m, (tilt, 0, 0), size)
    for s in (-1, 1):
        for k in range(3):
            put((0, s * d / 2, h * (0.2 + 0.32 * k)), (w, 0.012, h * 0.24))
            put((s * w / 2, 0, h * (0.2 + 0.32 * k)), (0.012, d, h * 0.24))
        for q in (-1, 1):
            put((s * (w / 2 - 0.012), q * (d / 2 - 0.012), h * 0.5), (0.03, 0.03, h))
    put((0, 0, 0.01), (w, d, 0.012))
    z0 = h * (0.45 if FRUIT[kind][1] < 0.05 else 0.1)
    pile((at[0], at[1] - z0 * st, at[2] + z0 * ct), w - 0.03, d - 0.03, kind, layers, tilt)


CLOTH = [(0.55, 0.08, 0.10), (0.10, 0.22, 0.42), (0.86, 0.80, 0.68), (0.12, 0.35, 0.28), (0.72, 0.48, 0.12), (0.36, 0.12, 0.34), (0.20, 0.20, 0.22), (0.80, 0.45, 0.42), (0.30, 0.50, 0.58), (0.93, 0.92, 0.90)]


def bolt(at, l=1.0, r=0.06, col=None, upright=True, lean=0.0):
    col = col or R.choice(CLOTH)
    m = mat(col, 0.8, bump=0.35, scale=150)
    prof = [(0.25, 0), (0.5, 0.0), (0.55, 0.004), (1.0, 0.0), (1.0, 1.0), (0.55, 0.996), (0.5, 1.0), (0.25, 1.0)]
    obj(lathe("bolt", prof, 18), at, m, (lean, 0, 0) if upright else (0, math.pi / 2, 0), (r, r, l))


def folded(at, w=0.32, d=0.26, h=0.05, col=None):
    col = col or R.choice(CLOTH)
    m = mat(col, 0.85, bump=0.3, scale=150)
    if "fold" not in _meshes:
        # A stack's rounded front edge.
        v, f = [], []
        prof = [(-0.5, 0.5), (0.35, 0.5), (0.46, 0.34), (0.5, 0.0), (0.46, -0.34), (0.35, -0.5), (-0.5, -0.5)]
        for x in (-0.5, 0.5):
            for y, z in prof:
                v.append((x, -y, z))
        n = len(prof)
        for j in range(n - 1):
            f.append((j, j + 1, n + j + 1, n + j))
        f.append(tuple(range(n))[::-1]); f.append(tuple(range(n, 2 * n)))
        _meshes["fold"] = _new("fold", v, f)
    obj(_meshes["fold"], (at[0], at[1], at[2] + h / 2), m, (0, 0, R.uniform(-0.03, 0.03)), (w, d, h * 0.94))


def garment(at, w=0.46, h=0.95, col=None, sleeves=True, turn=0.0):
    """A dress or shirt on a hanger, `at` its hook."""
    col = col or R.choice(CLOTH)
    key = "garment%d%d" % (sleeves, int(h * 10))
    if key not in _meshes:
        n = 14
        v, f = [], []
        half = [(0.10, 0.0), (0.46, -0.05), (0.40, -0.22), (0.36, -0.42), (0.42, -0.70), (0.50, -1.0)]
        for y_s in (-1, 1):
            for x_, z in half:
                for i in range(n + 1):
                    t = i / n * 2 - 1
                    v.append((x_ * t, y_s * (0.08 + 0.05 * abs(z)) * math.sqrt(max(0, 1 - t * t)) * 1.0 + 0.018 * math.sin(t * 16) * (-z), z))
        m_ = n + 1
        for s in range(2):
            b = s * len(half) * m_
            for j in range(len(half) - 1):
                for i in range(n):
                    q = (b + j * m_ + i, b + j * m_ + i + 1, b + (j + 1) * m_ + i + 1, b + (j + 1) * m_ + i)
                    f.append(q if s == 0 else q[::-1])
        _meshes[key] = _new(key, v, f, smooth=True)
    m = mat(col, 0.85, bump=0.25, scale=140)
    obj(_meshes[key], (at[0], at[1], at[2] - 0.08), m, (0, 0, turn), (w, 1.0, h))
    if sleeves:
        for s in (-1, 1):
            c, sn = math.cos(turn), math.sin(turn)
            obj(lathe("sleeve", [(0.8, 0), (0.7, 0.5), (1, 1)], 10), (at[0] + s * w * 0.50 * c, at[1] + s * w * 0.50 * sn, at[2] - 0.62), m, (0, s * 0.10, 0), (0.055, 0.045, 0.50))
    box((at[0], at[1], at[2] - 0.075), (w * 0.8, 0.012, 0.012), mat((0.3, 0.2, 0.12)), (0, 0, turn))


def loaf(at, r=0.10, kind="flat"):
    if kind == "flat":
        obj(ball(), (at[0], at[1], at[2] + 0.012), mat((0.80, 0.58, 0.32), 0.85, bump=0.7, scale=22), (R.uniform(-0.05, 0.05), 0, R.uniform(0, 6)), (r, r, 0.014))
    elif kind == "long":
        obj(ball(), (at[0], at[1], at[2] + 0.03), mat((0.72, 0.42, 0.16), 0.7, bump=0.4, scale=18), (0, 0, R.uniform(-0.1, 0.1)), (0.035, r * 1.7, 0.032))
    else:
        obj(ball(), (at[0], at[1], at[2] + 0.03), mat((0.70, 0.38, 0.13), 0.5, bump=0.25, scale=18), (0, 0, 0), (r * 0.55, r * 0.55, 0.038))


def lamp(at, r=0.10, h=0.34, col=(0.72, 0.50, 0.18), light=(1.0, 0.72, 0.36), glow=2.5, chain=0.0):
    """A pierced brass lantern, lit from inside."""
    obj(lathe("lantern", LANTERN, 8, False), at, mat(col, 0.3, 0.95), scale=(r, r, h))
    for k in range(8):
        a = (k + 0.5) / 8 * 2 * math.pi
        obj(cube_mesh(), (at[0] + math.cos(a) * r * 0.90, at[1] + math.sin(a) * r * 0.90, at[2] + h * 0.36), mat(light, 0.4, glow=glow), (0, 0, a), (0.008, r * 0.34, h * 0.17))
    if chain:
        box((at[0], at[1], at[2] + h), (0.008, 0.008, chain), mat((0.25, 0.2, 0.12), 0.4, 0.9))


def shelf(x0, x1, y, z0, z1, rows, depth=0.32, col=WOOD, back=None, metal=0.0, thick=0.024, sides=True):
    """Boards along a wall at `y` (their back edge), standing out towards the street; returns each
    board's top (z) and the clear height over it."""
    m = mat(col, 0.55, metal, bump=0.3 if not metal else 0.0, scale=14)
    gap = (z1 - z0) / rows
    out = []
    for k in range(rows + 1):
        box(((x0 + x1) / 2, y - depth / 2, z0 + gap * k), (x1 - x0, depth, thick), m)
        if k < rows:
            out.append((z0 + gap * k + thick, gap - thick))
    if sides:
        n = max(1, round((x1 - x0) / 1.1))
        for k in range(n + 1):
            box((x0 + (x1 - x0) * k / n, y - depth / 2, z0), (thick, depth, z1 - z0 + thick), m)
    if back:
        box(((x0 + x1) / 2, y - 0.006, z0), (x1 - x0, 0.01, z1 - z0), mat(back, 0.8))
    return out


def fill(x0, x1, y, z, room, what, depth=0.30):
    """One board filled from x0 to x1 with `what` (a function placing one thing: at, room -> its width)."""
    x = x0 + 0.02
    while x < x1 - 0.05:
        w = what((x, y - depth * 0.55, z), room)
        x += w
