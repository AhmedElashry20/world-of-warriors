"""Street trees of our own: the clipped ficus of the Mediterranean boulevards and a wide neem. Bark and
sprays of leaves pictured once in Blender (tree.png, alpha where there is no leaf), worn by a trunk with
real limbs and by cards set all over the crown, their normals turned out from its middle so that it is
lit as one round thing.

    python3 tools/assets/blender/own/make_trees.py [--mesh-only]

assets/models/own/trees/trees.glb (ficus_0, ficus_1, neem) and tree_1k.png, tree_512.png."""
import math
import os
import sys
sys.path.insert(0, os.path.dirname(os.path.abspath(__file__)))
import numpy as np
import bpy
from PIL import Image, ImageFilter
import goods as g
from goods import mat, obj, box, R
from meshkit import Mesh, write_glb

OUT = os.path.join(g.ROOT, "assets", "models", "own", "trees")
S = 1024
# Three sprays of leaves and the bark, 512 px each.
TILES = {"spray_0": (0, 0), "spray_1": (512, 0), "spray_2": (0, 512), "bark": (512, 512)}


def shoot(name, build, seed):
    g.reset(seed)
    build()
    sc = bpy.context.scene
    sc.render.engine = "CYCLES"
    sc.cycles.samples, sc.cycles.use_denoising = 24, True
    sc.render.film_transparent = True
    w = bpy.data.worlds.new("w")
    sc.world = w
    w.use_nodes = True
    w.node_tree.nodes["Background"].inputs[0].default_value = (0.95, 1, 1, 1)
    w.node_tree.nodes["Background"].inputs[1].default_value = 0.9
    sun = bpy.data.lights.new("s", "SUN")
    sun.energy, sun.angle = 1.6, 0.6
    o = bpy.data.objects.new("s", sun)
    o.rotation_euler = (0.5, 0.35, 0)
    sc.collection.objects.link(o)
    cam = bpy.data.cameras.new("c")
    cam.type, cam.ortho_scale = "ORTHO", 1.0
    c = bpy.data.objects.new("c", cam)
    c.location = (0, 0, 3)
    sc.collection.objects.link(c)
    sc.camera = c
    sc.render.resolution_x = sc.render.resolution_y = 768
    sc.view_settings.view_transform = "Standard"
    sc.render.image_settings.file_format, sc.render.image_settings.color_mode = "PNG", "RGBA"
    sc.render.filepath = "/tmp/own_trees/%s.png" % name
    bpy.ops.render.render(write_still=True)


def leaf():
    """One leaf along +x, folded along its rib and pointed, a unit long."""
    v, f = [], []
    n = 7
    for i in range(n + 1):
        t = i / n
        w = 0.24 * math.sin(math.pi * min(1, t * 1.02) ** 0.8) * (1 - 0.25 * t)
        z = -0.10 * t * t
        v += [(t, -w, z + 0.05 * (w / 0.24)), (t, 0, z), (t, w, z + 0.05 * (w / 0.24))]
    for i in range(n):
        for k in range(2):
            a = i * 3 + k
            f.append((a, a + 3, a + 4, a + 1))
    return g._new("leaf", v, f, smooth=True)


def spray(kind):
    def build():
        L = leaf()
        greens = [(0.20, 0.33, 0.10), (0.26, 0.40, 0.13), (0.16, 0.28, 0.09), (0.33, 0.46, 0.17), (0.13, 0.23, 0.08)]
        ms = [mat(c, 0.45, bump=0.1, scale=9) for c in greens]
        bark = mat((0.30, 0.23, 0.16), 0.9)
        twigs = {0: 30, 1: 34, 2: 26}[kind]
        for t in range(twigs):
            a = 2 * math.pi * (t + R.uniform(-0.25, 0.25)) / twigs
            ln = R.uniform(0.16, 0.25)
            # (Bunches all over a ragged round, its heart full, its edge open.)
            far = 0.25 * math.sqrt(R.random())
            x, y = far * math.cos(a), far * math.sin(a)
            a += R.uniform(-0.7, 0.7)
            for k in range(9):
                u = (k + 1) / 9
                p = (x + math.cos(a + 0.25 * u) * ln * u, y + math.sin(a + 0.25 * u) * ln * u, 0.06 * math.sin(u * 2) + 0.012 * t)
                box((p[0], p[1], p[2] - 0.01), (ln / 8, 0.006, 0.006), bark, (0, 0, a))
                for s in (-1, 1):
                    b = a + s * R.uniform(0.6, 1.15) * (1 - 0.35 * u)
                    size = R.uniform(0.062, 0.095) * (1.1 - 0.25 * u)
                    obj(L, p, ms[R.randrange(5)], (R.uniform(-0.6, 0.6), R.uniform(-0.45, 0.25), b), (size, size, size))
            obj(L, p, ms[3], (0, 0, a), (0.085, 0.085, 0.085))
    return build


def bark():
    n = 110
    r = np.random.default_rng(4)
    ph = r.random((10, 2)) * 6.28
    v, f = [], []
    for i in range(n + 1):
        for j in range(n + 1):
            x, y = i / n - 0.5, j / n - 0.5
            z = 0
            for k in range(1, 9):
                z += 0.05 / k * abs(math.sin(math.pi * 2 * k * (x + 0.5) * 2 + ph[k][0] + 1.6 * math.sin(math.pi * 2 * (y + 0.5) + ph[k][1])))
            v.append((x * 1.02, y * 1.02, z))
    for i in range(n):
        for j in range(n):
            f.append((i * (n + 1) + j, (i + 1) * (n + 1) + j, (i + 1) * (n + 1) + j + 1, i * (n + 1) + j + 1))
    obj(g._new("bark", v, f, smooth=True), (0, 0, 0), mat((0.50, 0.45, 0.38), 0.95, bump=0.7, scale=14))


def sheet():
    os.makedirs(OUT, exist_ok=True)
    im = Image.new("RGBA", (S, S))
    for name, at in TILES.items():
        a = np.asarray(Image.open("/tmp/own_trees/%s.png" % name).convert("RGBA").resize((512, 512), Image.LANCZOS)).astype(np.float32)
        rgb, al = a[..., :3] * a[..., 3:] / 255, a[..., 3:] / 255
        cur, ca = rgb.copy(), al.copy()
        # (Leaf colour bled out past the leaves' edges: no dark rims in the smaller copies.)
        for rad in (3, 9, 30, 120):
            f = np.asarray(Image.fromarray(np.concatenate([cur, ca * 255], -1).clip(0, 255).astype(np.uint8), "RGBA").filter(ImageFilter.BoxBlur(rad))).astype(np.float32)
            b, ba = f[..., :3], f[..., 3:] / 255
            m = (ca < 0.99) & (ba > 0.012)
            cur = np.where(m, cur + b / np.maximum(ba, 0.012) * (1 - ca), cur)
            ca = np.where(m, 1.0, ca)
        o = np.concatenate([cur, al * 255 if name != "bark" else np.full_like(al, 255)], -1)
        im.paste(Image.fromarray(o.clip(0, 255).astype(np.uint8), "RGBA"), at)
    im.save(os.path.join(OUT, "tree_1k.png"), optimize=True)
    im.resize((512, 512), Image.LANCZOS).save(os.path.join(OUT, "tree_512.png"), optimize=True)


def uv(tile, u, v):
    x, y = TILES[tile]
    return ((x + 4 + u * 504) / S, (y + 4 + v * 504) / S)


def limb(m, pts, rads, seg=7):
    m.new_group()
    P = [np.asarray(p, float) for p in pts]
    rows, us, run = [], [], 0.0
    for i, p in enumerate(P):
        d = P[min(i + 1, len(P) - 1)] - P[max(i - 1, 0)]
        d /= np.linalg.norm(d)
        t = np.cross(d, [0, 0, 1])
        t /= np.linalg.norm(t)
        s = np.cross(d, t)
        run += 0 if i == 0 else np.linalg.norm(p - P[i - 1])
        rows.append([p + (t * math.cos(2 * math.pi * k / seg) + s * math.sin(2 * math.pi * k / seg)) * rads[i] for k in range(seg + 1)])
        us.append([uv("bark", abs((2 * k / seg) % 2 - 1), 0.5 + 0.5 * math.sin(run * 1.2)) for k in range(seg + 1)])
    for i in range(len(P) - 1):
        for k in range(seg):
            a, b, c, d = rows[i][k], rows[i][k + 1], rows[i + 1][k + 1], rows[i + 1][k]
            q, w = [a, b, c, d], [us[i][k], us[i][k + 1], us[i + 1][k + 1], us[i + 1][k]]
            mid = (P[i] + P[i + 1]) / 2
            if np.cross(c - a, d - b) @ ((a + c) / 2 - mid) < 0:
                q.reverse()
                w.reverse()
            m.quad(*q, *w, crease=0.3)


def tree(seed, tall, crown, y0, flat, trunk, cards, card):
    """`tall` to the crown's middle, `crown` its half width, `flat` its half height over that."""
    r = np.random.default_rng(seed)
    m = Mesh()
    fork = np.array([r.uniform(-0.1, 0.1), y0, r.uniform(-0.1, 0.1)])
    if trunk > 0:
        limb(m, [(0, -0.05, 0), (0.02, 0.25, 0.01), fork * [0.6, 0.5, 0.6] + np.array([0.03, 0, 0]), fork], [trunk * 1.5, trunk * 1.05, trunk * 0.92, trunk * 0.85], 9)
    n = 5
    for i in range(n if trunk > 0 else 0):
        a = 2 * math.pi * (i + r.uniform(-0.2, 0.2)) / n
        out = np.array([math.cos(a), 0, math.sin(a)])
        up = tall - y0
        limb(m, [fork - np.array([0, 0.12, 0]), fork + out * crown * 0.22 + [0, up * 0.45, 0], fork + out * crown * 0.55 + [0, up * r.uniform(0.8, 1.1), 0]], [trunk * 0.62, trunk * 0.40, trunk * 0.16], 6)
    wood = len(m.tris)
    mid = np.array([0, tall, 0])
    N = []
    ga = math.pi * (3 - math.sqrt(5))
    for i in range(cards):
        # Over the crown's skin mostly, some inside; none under its flat foot.
        z = 1 - 1.72 * (i + 0.5) / cards
        q = math.sqrt(max(0, 1 - z * z))
        a = ga * i + r.uniform(-0.2, 0.2)
        d = np.array([q * math.cos(a), z, q * math.sin(a)])
        lump = 0.82 + 0.13 * math.sin(3 * a + seed) + 0.10 * math.sin(5 * a + z * 4)
        k = (r.uniform(0.80, 1.0) if i % 5 else r.uniform(0.35, 0.6)) * lump
        c = mid + d * [crown, crown * flat, crown] * k
        # Facing out, tipped every way a little.
        face = d + r.normal(0, 0.45, 3)
        face /= np.linalg.norm(face)
        t = np.cross(face, [0.1, 1, 0.2])
        t /= np.linalg.norm(t)
        b = np.cross(face, t)
        w = r.uniform(0, 6.28)
        t, b = t * math.cos(w) + b * math.sin(w), b * math.cos(w) - t * math.sin(w)
        s = card * r.uniform(0.85, 1.2) * 0.5
        tile = "spray_%d" % (i % 3)
        m.new_group()
        # (Bent a little along the middle: a card seen edge on is still something.)
        bow = -face * s * 0.35
        g3 = [[c + t * s * x + b * s * y + bow * abs(x) for y in (-1, 1)] for x in (-1, 0, 1)]
        for x in range(2):
            m.quad(g3[x][0], g3[x + 1][0], g3[x + 1][1], g3[x][1], uv(tile, x / 2, 0), uv(tile, (x + 1) / 2, 0), uv(tile, (x + 1) / 2, 1), uv(tile, x / 2, 1), crease=0.0)
    nor = m.normals()
    A = np.ones((len(m.tris), 3))
    for i, t in enumerate(m.tris):
        for k in range(3):
            if i >= wood:
                e = (t[k] - mid) / np.array([crown, crown * flat, crown])
                l = np.linalg.norm(e)
                v = e / max(l, 1e-6) + np.array([0, 0.25, 0])
                nor[i, k] = v / np.linalg.norm(v)
                # Darker in the crown and under it.
                A[i, k] = np.clip(0.30 + 0.60 * l ** 1.5 + 0.22 * e[1], 0.22, 1.0)
            else:
                A[i, k] = np.clip(1.0 - 0.55 * np.clip((t[k][1] - y0 * 0.9) / max(tall - y0, 0.1), 0, 1), 0.4, 1)
    out = m.surfaces(nor, A)
    for part in out.values():
        # (The second shade coordinate: how much a corner sways, none at the trunk's foot.)
        part[3][:, 1] = np.clip((part[0][:, 1] - y0) / max(tall + crown * flat - y0, 0.1), 0, 1)
    print("tree", len(m.tris), "tris,", wood, "of them wood")
    return out


if __name__ == "__main__":
    os.makedirs("/tmp/own_trees", exist_ok=True)
    os.makedirs(OUT, exist_ok=True)
    if "--mesh-only" not in sys.argv:
        for i in range(3):
            shoot("spray_%d" % i, spray(i), 11 + i)
        shoot("bark", bark, 5)
        sheet()
    write_glb(os.path.join(OUT, "trees.glb"), {
        "ficus_0": tree(3, 5.0, 2.5, 2.5, 0.62, 0.17, 120, 1.55), "ficus_1": tree(8, 4.7, 2.2, 2.3, 0.72, 0.15, 110, 1.45),
        # (A clipped shrub a metre from its middle to its edge, for the planters: scaled to them.)
        "shrub": tree(6, 0.32, 0.92, 0.0, 0.62, 0.0, 64, 0.85),
        "neem": tree(5, 7.6, 5.0, 3.2, 0.70, 0.58, 190, 2.5)})
