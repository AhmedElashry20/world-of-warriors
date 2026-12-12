"""Builds World of Warriors' own props in Blender and exports them as glTF for Godot, with a preview
render of each.

    blender -b --python tools/assets/blender/make_props.py -- [--no-render] [--samples 48] [--only id,id]

Every prop is made here from code, so it is ours (no third-party mesh) and can be rebuilt; its
materials use the CC0 photo-scanned texture sets already in assets/textures (credited in
CREDITS.md). Each goes to assets/models/<id>/<id>.gltf (+ .bin and its textures), and a preview
to docs/renders/<id>.png. Units are metres, Y up after export (Blender's Z up is converted).

Props:
  sandbag_wall_01   a curved fighting position of three courses of hessian sandbags (war mode cover)
  najdi_gate_01     a Najdi mud-wall section with a timber double door and stepped crenellations
  souq_stall_01     a souq stall: palm-wood frame, striped cloth awning with a valance, plank counter,
                    crates of fruit, open sacks of spice, a basket of dates
  souq_stall_02     the same in other colours and goods (blue stripes, pomegranates, cumin)
  najdi_bench_01    a plastered mud bench for the square with a Sadu rug and cushions
  najdi_bench_02    the same with an indigo rug
  sadu_hanging_01   a Sadu rug hung on a wall from a rod, with tassels (red; _02 indigo)
  rolled_rugs_01    four rolled and tied Sadu rugs for sale, three on the ground and one on top
  spice_sacks_01    three open sacks of spice with heaped cones, for the fronts of shops
  grain_sacks_01    three closed sacks of grain tied at the neck
  najdi_well_01     the square's well: stone curb, palm posts and beam, pulley, rope and bucket
  coffee_table_01   a coffee seller's low table: brass coffee pots, a tray of cups, an incense burner
  najdi_door_01..03 a Najdi house door leaf painted in bands of triangles, iron studs and ring
  najdi_window_s01/s02, l01/l02  closed windows, small and large: frame, shutters, vents above
  najdi_spout_01    a palm-trunk rain spout
  date_palm_01..03  date palms: tall, leaning with dates, and young (alpha-cut frond cards)
"""
import math
import json
import os
import random
import sys
from pathlib import Path

import bpy
import bmesh
from mathutils import Vector

ROOT = os.path.abspath(os.path.join(os.path.dirname(__file__), "..", "..", ".."))
TEX = os.path.join(ROOT, "assets", "textures")
OUT = os.path.join(ROOT, "assets", "models")
RENDERS = os.path.join(ROOT, "docs", "renders")
HDRI = os.path.join(ROOT, "assets", "hdri", "qwantani_noon_puresky_2k.hdr")

argv = sys.argv[sys.argv.index("--") + 1:] if "--" in sys.argv else []
RENDER = "--no-render" not in argv
SAMPLES = int(argv[argv.index("--samples") + 1]) if "--samples" in argv else 128


# --- Scene helpers ------------------------------------------------------------------------------

def clear():
    bpy.ops.wm.read_factory_settings(use_empty=True)


# Each tinted material's tint, by name: Blender's glTF exporter drops the Multiply node between the
# picture and the shader, so export() writes the tint into the file as its baseColorFactor.
TINTS = {}


def pbr(name, tex_set, scale=1.0, tint=None, res="1k"):
    """A Principled material from a texture set (diff, nor_gl, rough, ao), its UVs scaled."""
    if tint:
        TINTS[name] = tint
    m = bpy.data.materials.new(name)
    m.use_nodes = True
    nt = m.node_tree
    bsdf = nt.nodes["Principled BSDF"]
    uv = nt.nodes.new("ShaderNodeTexCoord")
    mp = nt.nodes.new("ShaderNodeMapping")
    mp.inputs["Scale"].default_value = (scale, scale, scale)
    nt.links.new(uv.outputs["UV"], mp.inputs["Vector"])

    def img(kind, colour):
        path = os.path.join(TEX, tex_set, f"{tex_set}_{kind}_{res}.jpg")
        if not os.path.exists(path):
            return None
        n = nt.nodes.new("ShaderNodeTexImage")
        n.image = bpy.data.images.load(path, check_existing=True)
        n.image.colorspace_settings.name = "sRGB" if colour else "Non-Color"
        nt.links.new(mp.outputs["Vector"], n.inputs["Vector"])
        return n

    d = img("diff", True)
    if d:
        if tint:
            mix = nt.nodes.new("ShaderNodeMixRGB")
            mix.blend_type = "MULTIPLY"
            mix.inputs["Fac"].default_value = 1.0
            mix.inputs["Color2"].default_value = (*tint, 1.0)
            nt.links.new(d.outputs["Color"], mix.inputs["Color1"])
            nt.links.new(mix.outputs["Color"], bsdf.inputs["Base Color"])
        else:
            nt.links.new(d.outputs["Color"], bsdf.inputs["Base Color"])
    r = img("rough", False)
    if r:
        nt.links.new(r.outputs["Color"], bsdf.inputs["Roughness"])
    n = img("nor_gl", False)
    if n:
        nm = nt.nodes.new("ShaderNodeNormalMap")
        nt.links.new(n.outputs["Color"], nm.inputs["Color"])
        nt.links.new(nm.outputs["Normal"], bsdf.inputs["Normal"])
    return m


def plain(name, colour, rough=0.8, metal=0.0):
    m = bpy.data.materials.new(name)
    m.use_nodes = True
    b = m.node_tree.nodes["Principled BSDF"]
    b.inputs["Base Color"].default_value = (*colour, 1.0)
    b.inputs["Roughness"].default_value = rough
    b.inputs["Metallic"].default_value = metal
    return m


def box(name, size, loc, mat, bevel=0.0, rot_z=0.0):
    bpy.ops.mesh.primitive_cube_add(size=1, location=loc)
    o = bpy.context.active_object
    o.name = name
    o.scale = size
    o.rotation_euler[2] = rot_z
    bpy.ops.object.transform_apply(location=False, rotation=True, scale=True)
    if bevel > 0:
        mod = o.modifiers.new("bevel", "BEVEL")
        mod.width = bevel
        mod.segments = 2
        bpy.ops.object.modifier_apply(modifier="bevel")
    cube_uv(o)
    o.data.materials.append(mat)
    return o


def cube_uv(o, size=1.0):
    """Box-projected UVs in metres (a texture set covers `size` m), so tiling is even on any part."""
    bm = bmesh.new()
    bm.from_mesh(o.data)
    uv = bm.loops.layers.uv.verify()
    for f in bm.faces:
        n = f.normal
        ax = max(range(3), key=lambda i: abs(n[i]))
        for loop in f.loops:
            co = o.matrix_world @ loop.vert.co
            u, v = [(co.y, co.z), (co.x, co.z), (co.x, co.y)][ax]
            loop[uv].uv = (u / size, v / size)
    bm.to_mesh(o.data)
    bm.free()


def hand_made(o, depth):
    """Hand-laid mud is never flat: subdivide and push it in and out a little, then re-project UVs."""
    sub = o.modifiers.new("sub", "SUBSURF")
    sub.subdivision_type = "SIMPLE"
    sub.levels = 3
    tex = bpy.data.textures.new("lumps", "CLOUDS")
    tex.noise_scale = 0.6
    disp = o.modifiers.new("disp", "DISPLACE")
    disp.texture = tex
    disp.texture_coords = "GLOBAL"
    disp.strength = depth
    disp.mid_level = 0.5
    bpy.context.view_layer.objects.active = o
    bpy.ops.object.modifier_apply(modifier="sub")
    bpy.ops.object.modifier_apply(modifier="disp")
    bpy.ops.object.select_all(action="DESELECT")
    o.select_set(True)
    bpy.ops.object.shade_smooth()
    cube_uv(o, 2.0)


def thin(o, ratio):
    """Collapse-decimate to keep a game-ready triangle budget."""
    dec = o.modifiers.new("dec", "DECIMATE")
    dec.ratio = ratio
    bpy.context.view_layer.objects.active = o
    bpy.ops.object.modifier_apply(modifier="dec")


def join(objs, name):
    bpy.ops.object.select_all(action="DESELECT")
    for o in objs:
        o.select_set(True)
    bpy.context.view_layer.objects.active = objs[0]
    bpy.ops.object.join()
    o = bpy.context.active_object
    o.name = name
    bpy.ops.object.shade_smooth(keep_sharp_edges=True) if bpy.app.version >= (4, 1, 0) else None
    return o


def palette(name, colours):
    """One material for many small plain-coloured parts: a strip of colour cells (16 px each) in a
    picture, each part's UVs set to its cell's middle (palette_uv), so they draw in one call."""
    n = len(colours)
    img = bpy.data.images.new(name, width=16 * n, height=16)
    px = []
    for y in range(16):
        for i in range(n):
            px += [*(c ** (1 / 2.2) for c in colours[i]), 1.0] * 16
    img.pixels = px
    img.filepath_raw = os.path.join(bpy.app.tempdir, f"{name}.png")
    img.file_format = "PNG"
    img.save()
    m = bpy.data.materials.new(name)
    m.use_nodes = True
    nt = m.node_tree
    t = nt.nodes.new("ShaderNodeTexImage")
    t.image = img
    t.interpolation = "Closest"
    nt.links.new(t.outputs["Color"], nt.nodes["Principled BSDF"].inputs["Base Color"])
    nt.nodes["Principled BSDF"].inputs["Roughness"].default_value = 0.75
    m["cells"] = n
    return m


def palette_uv(o, mat, cell):
    """Every UV of `o` at the middle of `mat`'s colour cell `cell`, and `mat` its only material."""
    n = mat["cells"]
    if not o.data.uv_layers:
        o.data.uv_layers.new()
    for d in o.data.uv_layers.active.data:
        d.uv = ((cell + 0.5) / n, 0.5)
    o.data.materials.clear()
    o.data.materials.append(mat)


# --- Props --------------------------------------------------------------------------------------

def sandbag(loc, yaw, mat, rng):
    """One sandbag: a rounded box, slumped and squashed, its seams pinched."""
    bpy.ops.mesh.primitive_cube_add(size=1, location=(0, 0, 0))
    o = bpy.context.active_object
    sub = o.modifiers.new("sub", "SUBSURF")
    sub.levels = 2
    bpy.ops.object.modifier_apply(modifier="sub")
    # Subdivision rounds the cube inwards, so size the bag after it: 62 x 36 x 17 cm.
    L, W, H = 0.62, 0.36, 0.17
    ext = [max(abs(v.co[i]) for v in o.data.vertices) for i in range(3)]
    for v in o.data.vertices:
        x = v.co.x / ext[0] * L / 2
        y = v.co.y / ext[1] * W / 2
        z = v.co.z / ext[2] * H / 2
        # Fuller in the middle, pinched at the tied ends, flatter where it sits on the bag below.
        bulge = 1.0 + 0.15 * (1.0 - (abs(x) / (L / 2)) ** 2)
        y *= bulge
        z = z * bulge * (0.8 if z < 0 else 1.0) + 0.008 * math.sin(x * 23.0 + y * 7.0)
        x *= 1.0 - 0.1 * (abs(z) / (H / 2))
        v.co = (x, y, z)
    o.rotation_euler = (rng.uniform(-0.03, 0.03), rng.uniform(-0.04, 0.04), yaw + rng.uniform(-0.06, 0.06))
    o.location = loc
    bpy.ops.object.transform_apply(location=True, rotation=True, scale=True)
    cube_uv(o, 0.6)
    o.data.materials.append(mat)
    return o


def make_sandbag_wall():
    """A curved fighting position about 1 m high: six courses, two bags thick below and one on top,
    each course offset by half a bag like brickwork, bags pressed into each other."""
    rng = random.Random(7)
    mat = pbr("hessian", "hessian_230", tint=(0.86, 0.78, 0.62))
    bags = []
    for course in range(6):
        rows = (2.4, 2.75) if course < 4 else (2.55,)
        for r in rows:
            span = math.radians(100)
            step = 0.56 / r  # a little under a bag's length, so they press together
            n = int(span / step)
            off = 0.5 if (course + int(r * 10)) % 2 else 0.0
            for i in range(n):
                a = -span / 2 + (i + off) * step
                x, y = math.sin(a) * r, math.cos(a) * r - 2.6
                bags.append(sandbag((x, y, 0.08 + course * 0.15), -a, mat, rng))
    wall = join(bags, "sandbag_wall_01")
    bpy.ops.object.shade_smooth()
    thin(wall, 0.5)
    return wall


def make_najdi_gate():
    mud = pbr("najdi_mud", "najdi_mud_plaster", scale=0.5)
    door = pbr("najdi_door", "najdi_door_planks")
    wood = pbr("palm_beam", "palm_trunk_bark", tint=(0.7, 0.62, 0.52))
    iron = plain("iron", (0.08, 0.07, 0.06), 0.55)
    parts = []
    w, h, t = 6.0, 3.6, 0.5
    gap = 1.9
    side = (w - gap) / 2
    parts.append(box("left", (side, t, h), (-(gap + side) / 2, 0, h / 2), mud, 0.04))
    parts.append(box("right", (side, t, h), ((gap + side) / 2, 0, h / 2), mud, 0.04))
    parts.append(box("lintel", (gap, t, 0.9), (0, 0, h - 0.45), mud))
    # Stepped crenellations (shurfat) along the top, and palm beams (marzam) jutting under them.
    for i in range(9):
        x = -w / 2 + 0.33 + i * (w - 0.66) / 8
        parts.append(box(f"step{i}a", (0.42, t, 0.22), (x, 0, h + 0.11), mud))
        parts.append(box(f"step{i}b", (0.24, t, 0.22), (x, 0, h + 0.33), mud))
    mudpart = join(parts, "gate_mud")
    hand_made(mudpart, 0.025)
    thin(mudpart, 0.35)
    beams = [box(f"beam{i}", (0.11, 0.7, 0.11), (-w / 2 + 0.6 + i * 1.2, -0.15, h - 0.15), wood, 0.01) for i in range(5)]
    beam = join(beams, "gate_beams")
    leaves = [box("leaf_l", (gap / 2 - 0.02, 0.07, h - 0.95), (-gap / 4, 0.05, (h - 0.9) / 2), door, 0.01),
              box("leaf_r", (gap / 2 - 0.02, 0.07, h - 0.95), (gap / 4, 0.05, (h - 0.9) / 2), door, 0.01)]
    doors = join(leaves, "gate_doors")
    studs = []
    for side_x in (-1, 1):
        for r in range(4):
            for c in range(3):
                studs.append(box(f"stud{side_x}{r}{c}", (0.045, 0.03, 0.045),
                                 (side_x * (0.2 + c * 0.25), 0.0, 0.5 + r * 0.6), iron))
    stud = join(studs, "gate_studs")
    return join([mudpart, beam, doors, stud], "najdi_gate_01")


def make_souq_stall(variant=0):
    """A souq stall (Dec 12 rebuild): four palm-wood posts cut to the awning's slope and tied by top
    rails, a striped cloth awning sagging between them with a scalloped valance hanging at the front,
    a plank counter (boards with gaps, a shelf under it, side panels) and its goods tilted towards the
    buyer: crates of fruit, open sacks of spice heaped in cones, a basket. `variant` 1: other cloth
    colours and goods, so neighbouring stalls differ."""
    rng = random.Random(3 + variant * 11)
    wood = pbr("stall_wood", "weathered_brown_planks", scale=0.45, tint=(0.72, 0.6, 0.48))
    palm = pbr("stall_palm", "palm_trunk_bark", scale=0.7, tint=(0.66, 0.56, 0.44))
    stripes = [((0.72, 0.30, 0.20), (0.86, 0.78, 0.62)), ((0.22, 0.36, 0.52), (0.84, 0.80, 0.70))][variant]
    cloth_a = pbr(f"awning_a{variant}", "hessian_230", tint=stripes[0])
    cloth_b = pbr(f"awning_b{variant}", "hessian_230", tint=stripes[1])
    fruit_cols = [[(0.85, 0.38, 0.05), (0.85, 0.75, 0.15)], [(0.55, 0.08, 0.06), (0.45, 0.62, 0.15)]][variant]
    spice_cols = [[(0.78, 0.36, 0.05), (0.85, 0.6, 0.08), (0.6, 0.1, 0.05)],
                  [(0.45, 0.3, 0.14), (0.45, 0.08, 0.1), (0.42, 0.5, 0.22)]][variant]
    # Rope, basket, dates, two fruits, three spices: one material (palette cells 0..7).
    pal = palette(f"stall_produce{variant}", [(0.55, 0.47, 0.34), (0.55, 0.42, 0.24), (0.25, 0.1, 0.04), *fruit_cols, *spice_cols])
    W, D = 2.6, 1.6
    H_FRONT, H_BACK = 2.25, 2.75  # the awning's height over the front and back posts

    def awning_z(y):
        # Front (y = -D/2) low, back high.
        return H_FRONT + (y + D / 2) / D * (H_BACK - H_FRONT)

    parts = []
    for x in (-W / 2, W / 2):
        for y in (-D / 2, D / 2):
            h = awning_z(y)
            post = box("post", (0.1, 0.1, h), (x, y, h / 2), palm, 0.015)
            post.rotation_euler[2] = rng.uniform(-0.2, 0.2)
            parts.append(post)
    # Top rails: across the front and back, and along each side on the slope.
    for y in (-D / 2, D / 2):
        parts.append(box("rail", (W + 0.16, 0.07, 0.07), (0, y, awning_z(y) - 0.04), palm, 0.01))
    for x in (-W / 2, W / 2):
        L = math.hypot(D, H_BACK - H_FRONT)
        r = box("side_rail", (0.07, L + 0.1, 0.07), (x, 0, (H_FRONT + H_BACK) / 2 - 0.04), palm, 0.01)
        r.rotation_euler[0] = math.atan2(H_BACK - H_FRONT, D)
        parts.append(r)
    # Rope lashings where the rails meet the posts.
    for x in (-W / 2, W / 2):
        for y in (-D / 2, D / 2):
            bpy.ops.mesh.primitive_torus_add(major_radius=0.07, minor_radius=0.012, location=(x, y, awning_z(y) - 0.1))
            t = bpy.context.active_object
            palette_uv(t, pal, 0)
            parts.append(t)
    # The counter: a top of three boards, a front of six upright boards with gaps, side panels,
    # a shelf under it.
    cy = -D / 2 + 0.38
    for i in range(3):
        parts.append(box("top", (W - 0.06, 0.225, 0.045), (0, cy - 0.235 + i * 0.235, 0.92), wood, 0.008))
    nb = 9
    bw = (W - 0.1) / nb
    for i in range(nb):
        b = box("front", (bw - 0.018, 0.035, 0.88), (-W / 2 + 0.05 + bw * (i + 0.5), -D / 2 - 0.02, 0.46), wood, 0.006)
        b.rotation_euler[1] = rng.uniform(-0.01, 0.01)
        parts.append(b)
    parts.append(box("front_rail", (W, 0.05, 0.07), (0, -D / 2 - 0.05, 0.82), wood, 0.008))
    parts.append(box("front_rail2", (W, 0.05, 0.07), (0, -D / 2 - 0.05, 0.14), wood, 0.008))
    for x in (-W / 2 + 0.06, W / 2 - 0.06):
        parts.append(box("side", (0.035, 0.74, 0.86), (x, cy, 0.46), wood, 0.006))
    parts.append(box("shelf", (W - 0.12, 0.66, 0.035), (0, cy, 0.3), wood, 0.006))
    frame = join(parts, "stall_frame")

    # The awning in stripes: a sheet over the rails, sagging between them, and a valance at the
    # front hanging 0.28 m in scallops.
    def sheet(name, x0, x1, mat):
        nx, ny = 4, 14
        bpy.ops.mesh.primitive_grid_add(x_subdivisions=nx, y_subdivisions=ny, size=1, location=(0, 0, 0))
        g = bpy.context.active_object
        g.name = name
        for v in g.data.vertices:
            u, w = v.co.x + 0.5, v.co.y + 0.5
            x = x0 + (x1 - x0) * u
            y = -D / 2 - 0.15 + (D + 0.3) * w
            sag = 0.09 * math.sin(math.pi * min(max((y + D / 2) / D, 0), 1)) * (0.7 + 0.3 * math.cos(x / W * math.pi))
            v.co = (x, y, awning_z(y) + 0.04 - sag + 0.012 * math.sin(x * 9 + y * 5))
        sol = g.modifiers.new("thick", "SOLIDIFY")
        sol.thickness = 0.008
        bpy.ops.object.modifier_apply(modifier="thick")
        cube_uv(g, 0.8)
        g.data.materials.append(mat)
        return g

    def valance(name, x0, x1, mat):
        nx, nz = 6, 3
        bpy.ops.mesh.primitive_grid_add(x_subdivisions=nx, y_subdivisions=nz, size=1, location=(0, 0, 0))
        g = bpy.context.active_object
        g.name = name
        top = awning_z(-D / 2 - 0.15) + 0.03
        for v in g.data.vertices:
            u, w = v.co.x + 0.5, v.co.y + 0.5  # w 1 at the top
            x = x0 + (x1 - x0) * u
            # Scallops: each stripe's lower edge curves down in the middle.
            drop = 0.2 + 0.08 * math.sin(math.pi * u)
            v.co = (x, -D / 2 - 0.16 - 0.01 * math.sin(u * math.pi), top - (1 - w) * drop)
        sol = g.modifiers.new("thick", "SOLIDIFY")
        sol.thickness = 0.008
        bpy.ops.object.modifier_apply(modifier="thick")
        cube_uv(g, 0.8)
        g.data.materials.append(mat)
        return g

    cloths = []
    n_str = 8
    sw = (W + 0.4) / n_str
    for i in range(n_str):
        x0 = -(W + 0.4) / 2 + i * sw
        mat = cloth_a if i % 2 == 0 else cloth_b
        cloths.append(sheet(f"awn{i}", x0, x0 + sw, mat))
        cloths.append(valance(f"val{i}", x0, x0 + sw, mat))
    aw = join(cloths, "stall_awning")

    # Goods on the counter, tilted a little towards the buyer.
    crate_wood = pbr("crate_wood", "old_planks_02", scale=0.6, tint=(0.78, 0.68, 0.55))
    sack = pbr("sack", "hessian_230", scale=0.6, tint=(0.88, 0.8, 0.64))
    fruits = [3, 4]
    spices = [5, 6, 7]
    goods = []
    tilt = math.radians(9)

    def crate(x, fruit_mat, rad, n):
        c = box("crate", (0.56, 0.4, 0.16), (0, 0, 0.08), crate_wood, 0.005)
        items = [c]
        for k in range(n):
            dx, dy = rng.uniform(-0.25, 0.25), rng.uniform(-0.17, 0.17)
            mound = 0.08 * max(0.0, 1.0 - (dx / 0.28) ** 2 - (dy / 0.2) ** 2)
            bpy.ops.mesh.primitive_ico_sphere_add(subdivisions=2, radius=rad,
                                                  location=(dx, dy, 0.16 + rad * 0.6 + mound * rng.uniform(0.5, 1.0)))
            sph = bpy.context.active_object
            palette_uv(sph, pal, fruit_mat)
            items.append(sph)
        o = join(items, "crate_set")
        o.rotation_euler[0] = -tilt
        o.location = (x, cy - 0.08, 0.945)
        return o

    def spice_sack(x, y, mat, z=0.945):
        # An open sack, its rim rolled down, its spice heaped in a cone above it.
        bpy.ops.mesh.primitive_cylinder_add(vertices=14, radius=0.12, depth=0.2, location=(0, 0, 0.1))
        b = bpy.context.active_object
        for v in b.data.vertices:
            v.co.x *= 1.0 + 0.08 * math.sin(v.co.z * 20 + v.co.y * 9)
            v.co.y *= 1.0 + 0.08 * math.cos(v.co.z * 17 + v.co.x * 7)
        cube_uv(b, 0.6)
        b.data.materials.append(sack)
        bpy.ops.mesh.primitive_torus_add(major_radius=0.125, minor_radius=0.022, major_segments=14, minor_segments=6, location=(0, 0, 0.195))
        rim = bpy.context.active_object
        cube_uv(rim, 0.6)
        rim.data.materials.append(sack)
        bpy.ops.mesh.primitive_cone_add(vertices=14, radius1=0.115, depth=0.11, location=(0, 0, 0.255))
        cone = bpy.context.active_object
        palette_uv(cone, pal, mat)
        o = join([b, rim, cone], "spice")
        o.location = (x, y, z)
        return o

    def round_basket(x, y, z, fill):
        bpy.ops.mesh.primitive_cylinder_add(vertices=16, radius=0.17, depth=0.12, location=(0, 0, 0.06))
        b = bpy.context.active_object
        palette_uv(b, pal, 1)
        bpy.ops.mesh.primitive_torus_add(major_radius=0.17, minor_radius=0.015, major_segments=16, minor_segments=5, location=(0, 0, 0.12))
        rim = bpy.context.active_object
        palette_uv(rim, pal, 1)
        items = [b, rim]
        for k in range(26):
            a, r = rng.uniform(0, math.tau), 0.14 * math.sqrt(rng.random())
            bpy.ops.mesh.primitive_ico_sphere_add(subdivisions=1, radius=0.018, location=(math.cos(a) * r, math.sin(a) * r, 0.13 + 0.03 * (1 - r / 0.14)))
            d = bpy.context.active_object
            d.scale = (1.0, 1.0, 1.7)
            d.rotation_euler = (rng.uniform(0, 3), rng.uniform(0, 3), 0)
            bpy.ops.object.transform_apply(rotation=True, scale=True)
            palette_uv(d, pal, fill)
            items.append(d)
        o = join(items, "basket")
        o.location = (x, y, z)
        return o

    goods.append(crate(-0.9, fruits[0], 0.042, 46))
    goods.append(crate(0.9, fruits[1], 0.04, 50))
    for i, x in enumerate((-0.3, 0.0, 0.3)):
        goods.append(spice_sack(x, cy - 0.12, spices[i]))
    goods.append(round_basket(0.0, cy + 0.22, 0.945, 2))
    # Under the counter on the shelf: two closed sacks.
    for x in (-0.7, 0.6):
        bpy.ops.mesh.primitive_cube_add(size=1, location=(x, cy, 0.53))
        sk = bpy.context.active_object
        sk.scale = (0.32, 0.26, 0.42)
        bpy.ops.object.transform_apply(scale=True)
        sub = sk.modifiers.new("sub", "SUBSURF")
        sub.levels = 2
        bpy.ops.object.modifier_apply(modifier="sub")
        for v in sk.data.vertices:
            v.co.z += 0.03 * math.sin(v.co.x * 15)
        cube_uv(sk, 0.6)
        sk.data.materials.append(sack)
        goods.append(sk)
    g = join(goods, "stall_goods")
    thin(g, 0.45)
    return join([frame, aw, g], f"souq_stall_0{variant + 1}")


def sadu(name, ways):
    """A Sadu weave (the Bedouin rug of Najd) as a picture: chequered borders, a field with white
    diamonds outlined, black bands of small diamonds across it every 64 px. One 64 px wide strip
    for each (field, accent) colour way in `ways`, side by side, so several rugs share a material."""
    W_, H_ = 64, 256
    img = bpy.data.images.new(name, width=W_ * len(ways), height=H_)
    black, white = (0.05, 0.04, 0.035), (0.86, 0.82, 0.74)
    px = []
    for y in range(H_):
        ym = y % 64
        for field, accent in ways:
            for x in range(W_):
                if x < 5 or x > 58:
                    c = black if (y // 4 + (x > 58)) % 2 else white
                elif x < 8 or x > 55:
                    c = accent
                elif ym < 14:
                    c = white if abs((x % 12) - 6) + abs(ym - 7) <= 3 else black
                else:
                    d = abs(x - 32) + abs(ym - 38)
                    c = white if 12 <= d <= 14 else accent if d < 6 or 20 <= d <= 21 else field
                px += [*(v ** (1 / 2.2) for v in c), 1.0]
    img.pixels = px
    img.filepath_raw = os.path.join(bpy.app.tempdir, f"{name}.png")
    img.file_format = "PNG"
    img.save()
    m = bpy.data.materials.new(name)
    m.use_nodes = True
    nt = m.node_tree
    t = nt.nodes.new("ShaderNodeTexImage")
    t.image = img
    nt.links.new(t.outputs["Color"], nt.nodes["Principled BSDF"].inputs["Base Color"])
    nt.nodes["Principled BSDF"].inputs["Roughness"].default_value = 0.9
    m["ways"] = len(ways)
    return m


# Sadu colour ways: (field, accent), linear.
SADU_RED = ((0.3, 0.025, 0.018), (0.55, 0.3, 0.05))
SADU_INDIGO = ((0.035, 0.035, 0.09), (0.35, 0.03, 0.02))
SADU_OCHRE = ((0.42, 0.22, 0.04), (0.06, 0.05, 0.04))
SADU_BLACK = ((0.04, 0.035, 0.03), (0.4, 0.04, 0.03))


def make_sadu_hanging(variant=0):
    """A Sadu rug hung on a wall in the covered souq's rug shop: 1.2 x 1.6 m of cloth hanging from
    a palm-wood rod on three cords, sagging a little between them, with a fringe of tassels at the
    bottom. Faces -Y (Godot's +Z); its origin is under the middle of the fringe."""
    rug = sadu(f"souq_sadu{variant}", [(SADU_RED, SADU_INDIGO)[variant]])
    wood = pbr("rod_palm", "palm_trunk_bark", scale=0.7, tint=(0.62, 0.5, 0.38))
    pal = palette("rug_cord", [(0.6, 0.5, 0.36), (0.05, 0.04, 0.035)])
    RW, RH, BOT = 1.2, 1.6, 0.1
    bm = bmesh.new()
    uvl = bm.loops.layers.uv.new("UVMap")
    nx, nz = 8, 10
    rows = []
    for i in range(nz + 1):
        z = BOT + RH * i / nz
        row = []
        for j in range(nx + 1):
            x = -RW / 2 + RW * j / nx
            # Hung from three points along the top: the cloth bellies out and sags between them.
            hang = abs(math.sin(x / RW * 2 * math.pi)) * (i / nz) ** 3
            row.append(bm.verts.new((x, -0.015 - 0.02 * hang - 0.01 * math.sin(i * 0.9 + j), z - 0.03 * hang)))
        rows.append(row)
    for i in range(nz):
        for j in range(nx):
            f = bm.faces.new((rows[i][j], rows[i][j + 1], rows[i + 1][j + 1], rows[i + 1][j]))
            for k, (a, b) in zip(f.loops, ((j, i), (j + 1, i), (j + 1, i + 1), (j, i + 1))):
                k[uvl].uv = (a / nx, b / nz * RH / 1.3)
    me = bpy.data.meshes.new("cloth")
    bm.to_mesh(me)
    bm.free()
    cloth = bpy.data.objects.new("cloth", me)
    bpy.context.collection.objects.link(cloth)
    me.materials.append(rug)
    sol = cloth.modifiers.new("sol", "SOLIDIFY")
    sol.thickness = 0.01
    bpy.context.view_layer.objects.active = cloth
    bpy.ops.object.modifier_apply(modifier="sol")
    bpy.ops.mesh.primitive_cylinder_add(vertices=10, radius=0.025, depth=RW + 0.3, location=(0, -0.03, BOT + RH + 0.04), rotation=(0, math.radians(90), 0))
    rod = bpy.context.active_object
    cube_uv(rod, 0.5)
    rod.data.materials.append(wood)
    bits = []
    # Cords from the rod to the wall pegs, and the tassels along the bottom edge.
    for x in (-RW / 2 + 0.05, 0.0, RW / 2 - 0.05):
        c = box("cord", (0.012, 0.012, 0.16), (x, -0.015, BOT + RH + 0.1), wood)
        c.rotation_euler[0] = math.radians(-12)
        palette_uv(c, pal, 0)
        bits.append(c)
    n = 24
    for j in range(n):
        x = -RW / 2 + 0.03 + (RW - 0.06) * j / (n - 1)
        t = box("tassel", (0.014, 0.008, 0.09), (x, -0.016, BOT - 0.04), wood)
        t.rotation_euler[1] = math.radians(4 * math.sin(j * 1.3))
        palette_uv(t, pal, 1 if j % 3 == 0 else 0)
        bits.append(t)
    return join([cloth, rod, join(bits, "tassels")], f"sadu_hanging_0{variant + 1}")


def make_rolled_rugs():
    """Rugs for sale rolled up and tied, three side by side on the ground and one on top of them,
    each roll a different Sadu colour way, their rolled ends darker. Rolls lie along Y (Godot's Z);
    the bundle is 1.1 m wide."""
    ways = [SADU_RED, SADU_INDIGO, SADU_OCHRE, SADU_BLACK]
    rug = sadu("souq_rolls", ways)
    pal = palette("roll_cord", [(0.6, 0.5, 0.36), (0.12, 0.05, 0.03)])
    rolls = []
    spots = [(-0.37, 0.13, 0.13, 0), (0.0, 0.14, 0.14, 1), (0.37, 0.125, 0.125, 2), (-0.18, 0.36, 0.12, 3)]
    for k, (x, z, r, way) in enumerate(spots):
        L = 0.8 - 0.06 * (k == 3)
        bpy.ops.mesh.primitive_cylinder_add(vertices=16, radius=r, depth=L, location=(x + 0.02 * (k == 3), 0.02 * k, z), rotation=(math.radians(90), 0, math.radians(4 * (k - 1.5))))
        o = bpy.context.active_object
        # Round the side to the colour way's strip (u across the rug's width, v round the roll),
        # and the two ends to the dark cell of the cord palette.
        uv = o.data.uv_layers.active.data
        bm = bmesh.new()
        bm.from_mesh(o.data)
        ul = bm.loops.layers.uv.verify()
        for f in bm.faces:
            side = len(f.verts) == 4
            for lp in f.loops:
                co = lp.vert.co
                if side:
                    a = (math.atan2(co.x, co.z) / (2 * math.pi)) % 1.0
                    lp[ul].uv = ((way + 0.05 + 0.9 * (co.y / L + 0.5)) / len(ways), a * 2 * math.pi * r / 1.3)
                else:
                    lp[ul].uv = (-1.0, -1.0)
            f.material_index = 0 if side else 1
        bm.to_mesh(o.data)
        bm.free()
        o.data.materials.append(rug)
        o.data.materials.append(pal)
        rolls.append(o)
        for ty in (-L * 0.3, L * 0.3):
            bpy.ops.mesh.primitive_torus_add(major_radius=r + 0.004, minor_radius=0.008, major_segments=16, minor_segments=4,
                                             location=(x + 0.02 * (k == 3), 0.02 * k + ty, z), rotation=(math.radians(90), 0, 0))
            t = bpy.context.active_object
            palette_uv(t, pal, 0)
            rolls.append(t)
    o = join(rolls, "rolled_rugs_01")
    # The ends: every cap face to the dark cord cell.
    for p_ in o.data.polygons:
        if o.data.materials[p_.material_index].name.startswith("roll_cord"):
            for li in p_.loop_indices:
                if o.data.uv_layers.active.data[li].uv[0] < 0:
                    o.data.uv_layers.active.data[li].uv = (0.75, 0.5)
    return o


def make_najdi_bench(variant=0):
    """A Najdi bench (dakka) for the square, in place of a painted park bench: a plastered mud seat
    with a low back and arm ends, three small stepped crenellations on the back, a Sadu rug laid on
    the seat and over its front edge, two leaning back cushions and a round arm pillow. The seat
    (with the rug) is 0.45 m up and faces -Y (Godot's +Z), as the bench it replaces, so the
    townsfolk sit on it the same way."""
    mud = pbr("bench_mud", "najdi_mud_plaster", scale=0.5, tint=(0.92, 0.86, 0.8))
    rug = sadu(f"bench_sadu{variant}", [(SADU_RED, SADU_INDIGO)[variant]])
    pal = palette(f"bench_cloth{variant}", [(0.2, 0.02, 0.02), (0.04, 0.05, 0.13), (0.5, 0.3, 0.06), (0.25, 0.17, 0.08)])
    L, D, SEAT = 1.7, 0.5, 0.43
    parts = [box("seat", (L, D, SEAT), (0, 0, SEAT / 2), mud, 0.035),
             box("back", (L + 0.28, 0.13, 0.72), (0, D / 2 + 0.065, 0.36), mud, 0.03)]
    for sx in (-1, 1):
        parts.append(box("arm", (0.14, D + 0.13, 0.56), (sx * (L / 2 + 0.07), 0.065, 0.28), mud, 0.05))
    # Stepped crenellations on the back, as on the walls round the square.
    for x in (-0.6, 0.0, 0.6):
        parts.append(box("step_a", (0.26, 0.13, 0.08), (x, D / 2 + 0.065, 0.76), mud, 0.01))
        parts.append(box("step_b", (0.14, 0.13, 0.08), (x, D / 2 + 0.065, 0.84), mud, 0.01))
    body = join(parts, "bench_mud")
    hand_made(body, 0.012)
    thin(body, 0.07)
    # The rug: along the seat from the back, round the front edge and down the front.
    bm = bmesh.new()
    uvl = bm.loops.layers.uv.new("UVMap")
    RW, top, R = 1.25, SEAT + 0.012, 0.035
    flat, drop = D - 0.06, 0.2
    arc = math.pi / 2 * R
    total = flat + arc + drop
    ns, nx = 16, 6
    rows = []
    for i in range(ns + 1):
        s = total * i / ns
        if s <= flat:
            y, z = D / 2 - 0.04 - s, top
        elif s <= flat + arc:
            a = (s - flat) / R
            y = D / 2 - 0.04 - flat - math.sin(a) * R
            z = top - R + math.cos(a) * R
        else:
            y, z = D / 2 - 0.04 - flat - R, top - R - (s - flat - arc)
        rows.append([bm.verts.new((-RW / 2 + RW * j / nx + 0.004 * math.sin(i * 1.7 + j), y - 0.004, z + 0.003 * math.sin(i + j * 2.1))) for j in range(nx + 1)])
    for i in range(ns):
        for j in range(nx):
            f = bm.faces.new((rows[i][j], rows[i][j + 1], rows[i + 1][j + 1], rows[i + 1][j]))
            for k, (a, b) in zip(f.loops, ((j, i), (j + 1, i), (j + 1, i + 1), (j, i + 1))):
                k[uvl].uv = (a / nx, b / ns * total / 1.3)
    me = bpy.data.meshes.new("rug")
    bm.to_mesh(me)
    bm.free()
    r = bpy.data.objects.new("rug", me)
    bpy.context.collection.objects.link(r)
    me.materials.append(rug)
    sol = r.modifiers.new("sol", "SOLIDIFY")
    sol.thickness = 0.008
    bpy.context.view_layer.objects.active = r
    bpy.ops.object.modifier_apply(modifier="sol")
    # Cushions: two leaning on the back, a round pillow against the left arm.
    soft = []
    for k, x in enumerate((-0.4, 0.4)):
        bpy.ops.mesh.primitive_cube_add(size=1, location=(0, 0, 0))
        c = bpy.context.active_object
        c.scale = (0.66, 0.12, 0.36)
        bpy.ops.object.transform_apply(scale=True)
        bev = c.modifiers.new("bev", "BEVEL")
        bev.width = 0.05
        bev.segments = 3
        bpy.ops.object.modifier_apply(modifier="bev")
        sub = c.modifiers.new("sub", "SUBSURF")
        sub.subdivision_type = "SIMPLE"
        sub.levels = 1
        bpy.ops.object.modifier_apply(modifier="sub")
        # Stuffed fuller in the middle, the seams pinched at the edges.
        for v in c.data.vertices:
            v.co.y *= 1.0 + 0.45 * (1.0 - min(1.0, abs(v.co.x) / 0.33) ** 2) * (1.0 - min(1.0, abs(v.co.z) / 0.18) ** 2)
        c.rotation_euler = (math.radians(-14), 0, math.radians(3 if k else -2))
        c.location = (x, D / 2 - 0.1, top + 0.19)
        bpy.ops.object.transform_apply(location=True, rotation=True)
        palette_uv(c, pal, k)
        soft.append(c)
    bpy.ops.mesh.primitive_cylinder_add(vertices=14, radius=0.09, depth=0.42, location=(-L / 2 + 0.11, 0.0, top + 0.09), rotation=(math.radians(90), 0, 0))
    p = bpy.context.active_object
    bev = p.modifiers.new("bev", "BEVEL")
    bev.width = 0.03
    bev.segments = 3
    bpy.ops.object.modifier_apply(modifier="bev")
    palette_uv(p, pal, 2)
    soft.append(p)
    cushions = join(soft, "bench_cushions")
    bpy.ops.object.shade_smooth()
    return join([body, r, cushions], f"najdi_bench_0{variant + 1}")


def open_sack(x, y, r, h, sack, pal, cell, rng):
    """A sack on the ground, open, its rim rolled down and its spice or grain heaped in a cone."""
    bpy.ops.mesh.primitive_cylinder_add(vertices=16, radius=r, depth=h, location=(0, 0, h / 2))
    b = bpy.context.active_object
    for v in b.data.vertices:
        # Fuller low down where the load presses out, lumpy all round.
        k = 1.0 + 0.1 * (1.0 - v.co.z / h) + 0.06 * math.sin(v.co.z * 23 + v.co.y * 11) * math.cos(v.co.x * 9)
        v.co.x *= k
        v.co.y *= k
    cube_uv(b, 0.3)
    b.data.materials.append(sack)
    bpy.ops.mesh.primitive_torus_add(major_radius=r * 1.04, minor_radius=r * 0.18, major_segments=16, minor_segments=6, location=(0, 0, h - 0.01))
    rim = bpy.context.active_object
    cube_uv(rim, 0.3)
    rim.data.materials.append(sack)
    bpy.ops.mesh.primitive_cone_add(vertices=16, radius1=r * 0.96, depth=r * 0.7, location=(0, 0, h + r * 0.3))
    cone = bpy.context.active_object
    cone.data.vertices[-1].co.z -= r * 0.12  # a heap, not a point (the apex vertex is last)
    palette_uv(cone, pal, cell)
    o = join([b, rim, cone], "open_sack")
    o.rotation_euler[2] = rng.uniform(0, math.tau)
    o.location = (x, y, 0)
    return o


def make_spice_sacks():
    """Three open sacks of spice on the ground in front of a shop: turmeric, paprika and cumin heaped
    above their rolled-down rims, and a scoop. Replaces the printed cement and compost bags that
    stood in for spice sacks in the souqs."""
    rng = random.Random(21)
    sack = pbr("sack", "hessian_230", scale=0.6, tint=(0.88, 0.8, 0.64))
    pal = palette("spice_heaps", [(0.75, 0.42, 0.02), (0.5, 0.06, 0.03), (0.35, 0.2, 0.08), (0.55, 0.5, 0.42)])
    parts = [open_sack(-0.42, 0.02, 0.17, 0.42, sack, pal, 0, rng), open_sack(0.0, -0.04, 0.18, 0.46, sack, pal, 1, rng),
             open_sack(0.41, 0.03, 0.16, 0.4, sack, pal, 2, rng)]
    return join(parts, "spice_sacks_01")


def make_grain_sacks():
    """Closed sacks of grain or rice tied at the neck: two standing against each other and one
    lying in front of them."""
    rng = random.Random(5)
    sack = pbr("sack", "hessian_230", scale=0.6, tint=(0.86, 0.78, 0.62))
    rope = palette("sack_rope", [(0.5, 0.42, 0.3)])
    parts = []

    def closed(loc, rot, H):
        bpy.ops.mesh.primitive_cube_add(size=1, location=(0, 0, 0))
        o = bpy.context.active_object
        o.scale = (0.4, 0.3, H)
        bpy.ops.object.transform_apply(scale=True)
        sub = o.modifiers.new("sub", "SUBSURF")
        sub.levels = 3
        bpy.ops.object.modifier_apply(modifier="sub")
        # Subdivision rounds the box to an egg: square it back out at the sides and flatten the base
        # where the load sits.
        ext = [max(abs(v.co[i]) for v in o.data.vertices) for i in range(3)]
        for v in o.data.vertices:
            for i in range(2):
                f = abs(v.co[i]) / ext[i]
                v.co[i] = math.copysign(ext[i] * f ** 0.7, v.co[i]) * (0.2 / ext[0] if i == 0 else 0.15 / ext[1])
            v.co.z = max(v.co.z / ext[2] * H / 2, -H / 2 * 0.86)
        for v in o.data.vertices:
            t = (v.co.z / H + 0.5)  # 0 at the bottom, 1 at the top
            neck = 1.0 - 0.75 * max(0.0, t - 0.72) / 0.28  # gathered to a neck at the top
            v.co.x *= neck * (1.0 + 0.08 * (1.0 - t))
            v.co.y *= neck * (1.0 + 0.12 * (1.0 - t))
            v.co.z += 0.012 * math.sin(v.co.x * 25 + v.co.y * 13)
        cube_uv(o, 0.3)
        o.data.materials.append(sack)
        # The gathered cloth above the tie.
        bpy.ops.mesh.primitive_cone_add(vertices=10, radius1=0.035, radius2=0.055, depth=0.06, location=(0, 0, H * 0.5 + 0.01))
        tuft = bpy.context.active_object
        cube_uv(tuft, 0.3)
        tuft.data.materials.append(sack)
        bpy.ops.mesh.primitive_torus_add(major_radius=0.055, minor_radius=0.012, major_segments=10, minor_segments=4, location=(0, 0, H * 0.32))
        tie = bpy.context.active_object
        palette_uv(tie, rope, 0)
        s_ = join([o, tuft, tie], "sack")
        s_.rotation_euler = rot
        s_.location = loc
        return s_

    parts.append(closed((-0.24, 0.05, 0.31), (0, math.radians(6), math.radians(10)), 0.62))
    parts.append(closed((0.2, 0.1, 0.3), (0, math.radians(-8), math.radians(-25)), 0.6))
    parts.append(closed((0.0, -0.33, 0.15), (math.radians(90), 0, math.radians(80)), 0.6))
    o = join(parts, "grain_sacks_01")
    bpy.ops.object.shade_smooth()
    thin(o, 0.35)
    return o


def ring_of(name, profile, mats, seg=32, uv_size=1.0):
    """A ring made by sweeping a 2D profile [(radius, z, material index), ...] round the Z axis:
    each pair of profile points is a band of quads in the first point's material. UVs run round
    the ring in metres (at that radius) and along the profile in metres."""
    bm = bmesh.new()
    uvl = bm.loops.layers.uv.new("UVMap")
    rows = []
    for i in range(seg + 1):
        a = math.tau * i / seg
        rows.append([bm.verts.new((math.cos(a) * r, math.sin(a) * r, z)) if i < seg else None for r, z, _ in profile])
    rows[seg] = rows[0]
    along = [0.0]
    for k in range(1, len(profile)):
        along.append(along[-1] + math.hypot(profile[k][0] - profile[k - 1][0], profile[k][1] - profile[k - 1][1]))
    for i in range(seg):
        for k in range(len(profile) - 1):
            f = bm.faces.new((rows[i][k], rows[i + 1][k], rows[i + 1][k + 1], rows[i][k + 1]))
            f.material_index = profile[k][2]
            for lp, (ii, kk) in zip(f.loops, ((i, k), (i + 1, k), (i + 1, k + 1), (i, k + 1))):
                lp[uvl].uv = (math.tau * ii / seg * max(profile[kk][0], 0.3) / uv_size, along[kk] / uv_size)
    bm.normal_update()
    me = bpy.data.meshes.new(name)
    bm.to_mesh(me)
    bm.free()
    o = bpy.data.objects.new(name, me)
    bpy.context.collection.objects.link(o)
    for m in mats:
        me.materials.append(m)
    return o


def make_najdi_well():
    """The well at the centre of the square: a round curb of mud-plastered stone with a coping of
    cut stone, the shaft going down dark to the water, two palm-trunk posts with a beam across, a
    wooden pulley wheel in a fork under it and a rope down to a leather bucket. The curb is 0.92 m
    high and 1.42 m in radius (the map's collision cylinder: 1.35 x 0.95). Its origin is the
    ground at the well's middle."""
    plaster = pbr("well_plaster", "najdi_mud_plaster", scale=0.5, tint=(0.95, 0.9, 0.84))
    stone = pbr("well_stone", "large_sandstone_blocks_01", scale=0.7, tint=(0.95, 0.85, 0.72))
    shaft = pbr("well_shaft", "rock_face_03", scale=0.6, tint=(0.3, 0.27, 0.24))
    palm = pbr("well_palm", "palm_trunk_bark", scale=0.7, tint=(0.66, 0.56, 0.44))
    wood = pbr("well_wood", "weathered_brown_planks", scale=0.45, tint=(0.62, 0.5, 0.4))
    water = plain("well_water", (0.01, 0.02, 0.025), 0.05)
    pal = palette("well_rope", [(0.55, 0.46, 0.32), (0.22, 0.12, 0.06)])
    # Profile from the bottom of the shaft, up the inside, over the coping and down the outside.
    # The square's ground is level at 0 and would cover a deeper shaft, so the dark water stands
    # just above it, under 0.8 m of shaft wall.
    prof = [(1.02, 0.08, 2), (1.02, 0.84, 1), (1.0, 0.9, 1), (1.06, 0.95, 1), (1.4, 0.95, 1), (1.47, 0.9, 1),
            (1.45, 0.84, 0), (1.42, 0.06, 0), (1.46, 0.0, 0)]
    curb = ring_of("curb", prof, [stone, plaster, shaft], seg=36, uv_size=1.0)
    bpy.ops.mesh.primitive_circle_add(vertices=36, radius=1.03, fill_type="NGON", location=(0, 0, 0.12))
    w = bpy.context.active_object
    w.data.materials.append(water)
    parts = [curb, w]
    for x in (-1.24, 1.24):
        bpy.ops.mesh.primitive_cylinder_add(vertices=10, radius=0.1, depth=2.75, location=(x, 0, 0.95 + 2.75 / 2 - 0.05))
        post = bpy.context.active_object
        for v in post.data.vertices:
            v.co.x += 0.015 * math.sin(v.co.z * 3.1)
        cube_uv(post, 0.7)
        post.data.materials.append(palm)
        parts.append(post)
    BEAM = 3.55
    bpy.ops.mesh.primitive_cylinder_add(vertices=10, radius=0.085, depth=2.95, location=(0, 0, BEAM), rotation=(0, math.radians(90), 0))
    beam = bpy.context.active_object
    cube_uv(beam, 0.7)
    beam.data.materials.append(palm)
    parts.append(beam)
    # Rope lashings where the beam sits on the posts.
    for x in (-1.24, 1.24):
        bpy.ops.mesh.primitive_torus_add(major_radius=0.11, minor_radius=0.014, major_segments=12, minor_segments=4, location=(x, 0, BEAM - 0.05))
        t = bpy.context.active_object
        palette_uv(t, pal, 0)
        parts.append(t)
    # The pulley: a fork of two boards hung from the beam, an axle and a grooved wheel.
    WZ = BEAM - 0.42
    for y in (-0.07, 0.07):
        parts.append(box("fork", (0.1, 0.03, 0.5), (0, y, BEAM - 0.2), wood, 0.005))
    bpy.ops.mesh.primitive_cylinder_add(vertices=8, radius=0.018, depth=0.2, location=(0, 0, WZ), rotation=(math.radians(90), 0, 0))
    ax = bpy.context.active_object
    palette_uv(ax, pal, 1)
    parts.append(ax)
    bpy.ops.mesh.primitive_cylinder_add(vertices=20, radius=0.2, depth=0.08, location=(0, 0, WZ), rotation=(math.radians(90), 0, 0))
    wheel = bpy.context.active_object
    cube_uv(wheel, 0.4)
    wheel.data.materials.append(wood)
    parts.append(wheel)
    bpy.ops.mesh.primitive_torus_add(major_radius=0.2, minor_radius=0.02, major_segments=20, minor_segments=4, location=(0, 0, WZ), rotation=(math.radians(90), 0, 0))
    groove = bpy.context.active_object
    palette_uv(groove, pal, 0)
    parts.append(groove)
    # The rope: over the wheel, one end down to the bucket hanging over the shaft, the other end
    # down to a peg on the left post.
    BZ = 1.55

    def rope(a, b):
        a, b = Vector(a), Vector(b)
        d = b - a
        bpy.ops.mesh.primitive_cylinder_add(vertices=6, radius=0.01, depth=d.length, location=(a + b) / 2)
        r = bpy.context.active_object
        r.rotation_euler = d.to_track_quat("Z", "Y").to_euler()
        palette_uv(r, pal, 0)
        return r

    parts.append(rope((0.2, 0, WZ), (0.2, 0, BZ + 0.36)))
    parts.append(rope((-0.2, 0, WZ), (-1.16, 0, 1.6)))
    # The bucket: leather on a wooden hoop, its bail ropes meeting over it.
    bpy.ops.mesh.primitive_cone_add(vertices=14, radius1=0.12, radius2=0.17, depth=0.26, location=(0.2, 0, BZ))
    bk = bpy.context.active_object
    for v in bk.data.vertices:
        v.co.x *= 1.0 + 0.05 * math.sin(v.co.z * 30 + v.co.y * 20)
    palette_uv(bk, pal, 1)
    parts.append(bk)
    bpy.ops.mesh.primitive_torus_add(major_radius=0.17, minor_radius=0.014, major_segments=14, minor_segments=4, location=(0.2, 0, BZ + 0.13))
    hoop = bpy.context.active_object
    cube_uv(hoop, 0.4)
    hoop.data.materials.append(wood)
    parts.append(hoop)
    for a in (0, math.pi):
        parts.append(rope((0.2 + math.cos(a) * 0.17, 0, BZ + 0.13), (0.2, 0, BZ + 0.36)))
    o = join(parts, "najdi_well_01")
    o["keep_origin"] = True
    return o


def dallah(x, y, scale, brass, rot):
    """An Arabic coffee pot (dallah): a lathe-turned brass body with a waist, a domed lid with a
    finial, a long beaked spout and a handle."""
    s_ = scale
    prof = [(0.0, 0.0, 0), (0.068, 0.0, 0), (0.085, 0.05, 0), (0.07, 0.1, 0), (0.042, 0.14, 0), (0.06, 0.165, 0),
            (0.05, 0.19, 0), (0.034, 0.215, 0), (0.044, 0.225, 0), (0.03, 0.26, 0), (0.008, 0.3, 0), (0.014, 0.315, 0), (0.0, 0.33, 0)]
    body = ring_of("dallah", [(r * s_, z * s_, k) for r, z, k in prof], [brass], seg=16, uv_size=0.2)
    # The spout rises from the belly in a long beak.
    bpy.ops.mesh.primitive_cone_add(vertices=8, radius1=0.022 * s_, radius2=0.008 * s_, depth=0.2 * s_,
                                    location=(0.1 * s_, 0, 0.17 * s_), rotation=(0, math.radians(38), 0))
    sp = bpy.context.active_object
    sp.data.materials.append(brass)
    bpy.ops.mesh.primitive_torus_add(major_radius=0.06 * s_, minor_radius=0.007 * s_, major_segments=12, minor_segments=4,
                                     location=(-0.07 * s_, 0, 0.16 * s_), rotation=(math.radians(90), 0, 0))
    h = bpy.context.active_object
    h.data.materials.append(brass)
    o = join([body, sp, h], "dallah")
    o.rotation_euler[2] = rot
    o.location = (x, y, 0)
    bpy.ops.object.transform_apply(location=True, rotation=True)
    return o


def make_coffee_table():
    """A coffee seller's low table in the souq: a palm-wood top on four turned legs with a low
    stretcher, three brass coffee pots of different sizes, a round brass tray of small cups and a
    clay incense burner. Replaces a table of bare boxes."""
    rng = random.Random(9)
    wood = pbr("ctable_wood", "weathered_brown_planks", scale=0.45, tint=(0.6, 0.45, 0.32))
    brass = plain("brass", (0.62, 0.42, 0.14), 0.32, 1.0)
    pal = palette("coffee_bits", [(0.88, 0.85, 0.78), (0.45, 0.2, 0.1), (0.08, 0.06, 0.05)])
    W, D, H = 1.25, 0.75, 0.45
    parts = [box("top", (W, D, 0.05), (0, 0, H - 0.025), wood, 0.01)]
    for x in (-W / 2 + 0.07, W / 2 - 0.07):
        for y in (-D / 2 + 0.07, D / 2 - 0.07):
            leg = ring_of("leg", [(0.0, 0.0, 0), (0.03, 0.0, 0), (0.035, 0.03, 0), (0.025, 0.08, 0), (0.038, 0.2, 0),
                                  (0.025, 0.32, 0), (0.035, 0.38, 0), (0.035, H - 0.05, 0), (0.0, H - 0.05, 0)], [wood], seg=8, uv_size=0.5)
            leg.location = (x, y, 0)
            parts.append(leg)
    for y in (-D / 2 + 0.07, D / 2 - 0.07):
        parts.append(box("stretcher", (W - 0.14, 0.03, 0.04), (0, y, 0.12), wood, 0.004))
    table = join(parts, "table")
    goods = [dallah(-0.38, 0.12, 1.25, brass, 0.4), dallah(-0.1, 0.18, 1.0, brass, -0.3), dallah(0.36, -0.15, 0.85, brass, 2.6)]
    # The tray, raised a little on its foot, and the cups on it.
    tray = ring_of("tray", [(0.0, 0.0, 0), (0.18, 0.0, 0), (0.19, 0.02, 0), (0.2, 0.025, 0), (0.18, 0.012, 0), (0.0, 0.012, 0)], [brass], seg=20, uv_size=0.3)
    tray.location = (0.12, 0.1, 0)
    goods.append(tray)
    for k in range(7):
        a = k / 7 * math.tau + rng.uniform(-0.15, 0.15)
        r = 0.11 if k else 0.0
        cup = ring_of("cup", [(0.0, 0.0, 0), (0.017, 0.0, 0), (0.022, 0.035, 0), (0.026, 0.045, 0), (0.02, 0.045, 0), (0.0, 0.03, 0)], [pal], seg=10)
        palette_uv(cup, pal, 0)
        cup.location = (0.12 + math.cos(a) * r, 0.1 + math.sin(a) * r, 0.013)
        goods.append(cup)
    # A clay incense burner (mabkhara): a stepped foot, a square body flaring to a bowl.
    mb = ring_of("mabkhara", [(0.0, 0.0, 0), (0.05, 0.0, 0), (0.05, 0.02, 0), (0.03, 0.03, 0), (0.035, 0.1, 0), (0.06, 0.14, 0),
                              (0.055, 0.15, 0), (0.0, 0.13, 0)], [pal], seg=4, uv_size=0.3)
    palette_uv(mb, pal, 1)
    mb.rotation_euler[2] = math.radians(45)
    mb.location = (0.42, 0.18, 0)
    goods.append(mb)
    g = join(goods, "goods")
    bpy.ops.object.shade_smooth()
    g.location.z = H
    bpy.ops.object.select_all(action="DESELECT")
    g.select_set(True)
    bpy.context.view_layer.objects.active = g
    bpy.ops.object.transform_apply(location=True)
    return join([table, g], "coffee_table_01")


def door_paint(name, colours, seed, wear):
    """The painted face of a Najdi door as a picture (256 x 512, the leaf's proportions): five
    planks of dark wood, painted in bands of saw-tooth triangles between white lines, with a
    panel of diamonds above the middle and one of chevrons below it; the paint worn through in patches and along the
    bottom where feet kick it. `colours` are the paints (linear), `wear` 0..1."""
    W_, H_ = 256, 512
    rng = random.Random(seed)
    base = (0.15, 0.085, 0.045)
    white = (0.45, 0.42, 0.36)
    # Coarse value noise (8 px cells, smoothly blended) decides where the paint has flaked off.
    cells = {(i, j): rng.random() for i in range(W_ // 8 + 2) for j in range(H_ // 8 + 2)}

    def noise(x, y):
        i, j, fx, fy = x // 8, y // 8, (x % 8) / 8.0, (y % 8) / 8.0
        fx, fy = fx * fx * (3 - 2 * fx), fy * fy * (3 - 2 * fy)
        a = cells[(i, j)] * (1 - fx) + cells[(i + 1, j)] * fx
        b = cells[(i, j + 1)] * (1 - fx) + cells[(i + 1, j + 1)] * fx
        return a * (1 - fy) + b * fy

    teeth = ((24, 54), (236, 264), (452, 486))
    upper, lower = (300, 420), (84, 204)
    img = bpy.data.images.new(name, width=W_, height=H_)
    px = []
    for y in range(H_):
        for x in range(W_):
            plank = min(x * 5 // W_, 4)
            grain = 0.86 + 0.1 * math.sin(x * 0.7 + plank * 2.3 + math.sin(y * 0.031 + plank) * 2.0) + 0.06 * ((plank * 37) % 5) / 5
            c = tuple(v * grain for v in base)
            paint = None
            for y0, y1 in teeth:
                if y0 - 4 <= y < y0 or y1 <= y < y1 + 4:
                    paint = white
                elif y0 <= y < y1:
                    t = (x % 32) / 32.0
                    up = abs(t - 0.5) * 2.0 < (y - y0) / (y1 - y0)
                    k = (x // 32) % len(colours)
                    paint = colours[k] if up else colours[(k + 1) % len(colours)]
            inside = 14 <= x < W_ - 14
            for y0, y1 in (upper, lower):
                if (y0 - 5 <= y < y0 or y1 <= y < y1 + 5) and inside:
                    paint = white
            if upper[0] <= y < upper[1] and inside:
                cx, cy = (x - 14) % 38 - 19, (y - upper[0]) % 40 - 20
                dd = abs(cx) / 19 + abs(cy) / 20
                k = ((x - 14) // 38 + (y - upper[0]) // 40) % len(colours)
                paint = white if 0.78 < dd < 0.9 else colours[k] if dd <= 0.78 else colours[(k + 2) % len(colours)]
            elif lower[0] <= y < lower[1] and inside:
                # Chevrons stacked up the lower panel.
                v = y - lower[0] + abs((x - 14) % 40 - 20)
                paint = white if v % 15 < 2 else colours[(v // 15) % len(colours)]
            if 14 <= x < 18 or W_ - 18 <= x < W_ - 14:
                if 58 <= y < 80 or 208 <= y < 232 or 268 <= y < 296 or 424 <= y < 448:
                    paint = white
            if x % (W_ // 5) < 2 and x > 2:
                c = tuple(v * 0.35 for v in c)
                paint = None
            if paint:
                # Flaked where the noise is high (more with wear), and scuffed near the bottom.
                n = noise(x, y) + 0.15 * noise(x * 3 % W_, y * 3 % H_) + max(0.0, 0.3 - y / 200.0)
                if n < 1.0 - 0.4 * wear:
                    fade = 0.15 + 0.3 * wear
                    c = tuple((pv * (1 - fade) + cv * fade) * (0.8 + 0.2 * grain) for pv, cv in zip(paint, c))
            px += [*(max(v, 0.0) ** (1 / 2.2) for v in c), 1.0]
    img.pixels = px
    img.filepath_raw = os.path.join(bpy.app.tempdir, f"{name}.png")
    img.file_format = "PNG"
    img.save()
    m = bpy.data.materials.new(name)
    m.use_nodes = True
    nt = m.node_tree
    t = nt.nodes.new("ShaderNodeTexImage")
    t.image = img
    nt.links.new(t.outputs["Color"], nt.nodes["Principled BSDF"].inputs["Base Color"])
    nt.nodes["Principled BSDF"].inputs["Roughness"].default_value = 0.85
    return m


# Door paints (linear): red, green, ochre; indigo, red, white; and a sun-faded set.
DOOR_PAINTS = (
    ((0.22, 0.025, 0.016), (0.025, 0.085, 0.04), (0.3, 0.19, 0.025)),
    ((0.018, 0.04, 0.14), (0.22, 0.025, 0.016), (0.34, 0.31, 0.26)),
    ((0.22, 0.09, 0.05), (0.09, 0.15, 0.13), (0.33, 0.24, 0.09)),
)


def make_najdi_door(variant=0):
    """The leaf of a Najdi house door, 1.07 x 2.24 m: planks painted outside in bands of triangles
    and a panel of diamonds, three rows of iron studs, an iron ring knocker on the latch side; three
    battens and a second ring inside. Its origin is the middle of the leaf (the house places it
    there, closed or swung open on its hinge at -X); the painted face looks -Y (Godot's +Z)."""
    W, T, H = 1.07, 0.06, 2.24
    paint = door_paint(f"najdi_door_paint{variant}", DOOR_PAINTS[variant], 30 + variant, (0.3, 0.45, 1.0)[variant])
    wood = pbr(f"door_wood{variant}", "weathered_brown_planks", scale=0.6, tint=(0.5, 0.36, 0.26))
    iron = plain("door_iron", (0.05, 0.045, 0.04), 0.45, 0.85)
    leaf = box("leaf", (W, T, H), (0, 0, 0), paint, 0.006)
    leaf.data.materials.append(wood)
    bm = bmesh.new()
    bm.from_mesh(leaf.data)
    uv = bm.loops.layers.uv.verify()
    for f in bm.faces:
        if f.normal.y < -0.9:
            for loop in f.loops:
                loop[uv].uv = (loop.vert.co.x / W + 0.5, loop.vert.co.z / H + 0.5)
        else:
            f.material_index = 1
    bm.to_mesh(leaf.data)
    bm.free()
    parts = [leaf]
    for z in (-0.82, 0.0, 0.82):
        parts.append(box("batten", (W - 0.08, 0.03, 0.12), (0, T / 2 + 0.015, z), wood, 0.004))
        for k in range(6):
            bpy.ops.mesh.primitive_uv_sphere_add(segments=6, ring_count=3, radius=0.017,
                                                 location=((k + 0.5) / 6 * (W - 0.12) - (W - 0.12) / 2, -T / 2, z))
            st = bpy.context.active_object
            st.scale = (1, 0.55, 1)
            st.data.materials.append(iron)
            parts.append(st)
    for side in (-1, 1):
        bpy.ops.mesh.primitive_torus_add(major_radius=0.05, minor_radius=0.008, major_segments=12, minor_segments=4,
                                         location=(W / 2 - 0.15, side * (T / 2 + (0.012 if side < 0 else 0.045)), -0.07),
                                         rotation=(math.radians(90), 0, 0))
        ring = bpy.context.active_object
        ring.data.materials.append(iron)
        bpy.ops.mesh.primitive_cylinder_add(vertices=8, radius=0.03, depth=0.012,
                                            location=(W / 2 - 0.15, side * (T / 2 + (0.004 if side < 0 else 0.034)), -0.02),
                                            rotation=(math.radians(90), 0, 0))
        plate = bpy.context.active_object
        plate.data.materials.append(iron)
        parts += [ring, plate]
    o = join(parts, f"najdi_door_0{variant + 1}")
    o["keep_origin"] = True
    return o


def make_najdi_window(large, variant=0):
    """A closed window of a Najdi house, its origin the middle of the opening on the wall's face,
    looking -Y (Godot's +Z): a timber frame standing 10 cm out with a sill, shutters of planks
    (two leaves on a large window, one on a small) washed teal or left bare, and above the frame a
    row of small triangular vents cut into the plaster. Plain boxes, about 100 triangles: a town
    has hundreds of these."""
    w, h = (0.75, 1.05) if large else (0.55, 0.55)
    f = 0.09
    frame = pbr("win_frame", "weathered_brown_planks", scale=0.5, tint=(0.55, 0.42, 0.3))
    leaf_m = pbr(f"win_leaf{variant}", "weathered_brown_planks", scale=0.8,
                 tint=((0.42, 0.62, 0.58), (0.62, 0.48, 0.34))[variant])
    pal = palette("win_bits", [(0.015, 0.012, 0.01), (0.05, 0.045, 0.04)])
    parts = [
        box("top", (w + 2 * f, 0.1, f), (0, -0.05, h / 2 + f / 2), frame),
        box("bottom", (w + 2 * f + 0.06, 0.13, f * 0.8), (0, -0.065, -h / 2 - f * 0.4), frame),
        box("left", (f, 0.1, h), (-w / 2 - f / 2, -0.05, 0), frame),
        box("right", (f, 0.1, h), (w / 2 + f / 2, -0.05, 0), frame),
    ]
    leaves = 2 if large else 1
    lw = w / leaves
    for k in range(leaves):
        x = -w / 2 + lw * (k + 0.5)
        parts.append(box("leaf", (lw - 0.012, 0.03, h - 0.012), (x, -0.025, 0), leaf_m))
        # A batten across each leaf near its top and bottom.
        for z in (-h / 2 + 0.12, h / 2 - 0.12):
            parts.append(box("batten", (lw - 0.06, 0.02, 0.07), (x, -0.05, z), leaf_m))
    # Vents: dark triangles, point up, just proud of the wall.
    n = 3 if large else 2
    for k in range(n):
        x = (k - (n - 1) / 2) * 0.2
        bm = bmesh.new()
        z0 = h / 2 + f + 0.1
        vs = [bm.verts.new((x - 0.065, -0.004, z0)), bm.verts.new((x + 0.065, -0.004, z0)), bm.verts.new((x, -0.004, z0 + 0.15))]
        bm.faces.new(vs)
        me = bpy.data.meshes.new("vent")
        bm.to_mesh(me)
        bm.free()
        tri = bpy.data.objects.new("vent", me)
        bpy.context.collection.objects.link(tri)
        palette_uv(tri, pal, 0)
        parts.append(tri)
    o = join(parts, f"najdi_window_{'l' if large else 's'}0{variant + 1}")
    o["keep_origin"] = True
    return o


def make_najdi_spout():
    """A rain spout (marzam) of a Najdi roof: half a palm trunk hollowed into a trough, 0.8 m out
    from the wall at roof level and tipped down a little, resting on a short block. Its origin is
    where the trough meets the wall's face; it reaches -Y (Godot's +Z)."""
    bark = pbr("spout_bark", "palm_trunk_bark", scale=0.6, tint=(0.6, 0.5, 0.4))
    inner = plain("spout_inner", (0.12, 0.08, 0.05), 0.9)
    bpy.ops.mesh.primitive_cylinder_add(vertices=12, radius=0.085, depth=0.85, location=(0, -0.375, 0), rotation=(math.radians(90), 0, 0))
    o = bpy.context.active_object
    bm = bmesh.new()
    bm.from_mesh(o.data)
    # Keep the lower half and hollow it: drop the top verts, then give it a wall.
    bmesh.ops.delete(bm, geom=[v for v in bm.verts if v.co.z > 0.01], context="VERTS")
    bm.to_mesh(o.data)
    bm.free()
    sol = o.modifiers.new("sol", "SOLIDIFY")
    sol.thickness = 0.025
    sol.material_offset = 1
    o.data.materials.append(bark)
    o.data.materials.append(inner)
    bpy.context.view_layer.objects.active = o
    bpy.ops.object.modifier_apply(modifier="sol")
    cube_uv(o, 0.6)
    o.rotation_euler[0] = math.radians(-6)
    bpy.ops.object.transform_apply(rotation=True)
    o = join([o], "najdi_spout_01")
    o["keep_origin"] = True
    return o


def frond_mat(name, look):
    """A double-sided alpha-cut material from a frond picture (tools/assets/make_frond_texture.py)."""
    m = bpy.data.materials.new(name)
    m.use_nodes = True
    nt = m.node_tree
    b = nt.nodes["Principled BSDF"]
    t = nt.nodes.new("ShaderNodeTexImage")
    t.image = bpy.data.images.load(os.path.join(TEX, "date_palm_frond", f"date_palm_frond_{look}_1k.png"), check_existing=True)
    nt.links.new(t.outputs["Color"], b.inputs["Base Color"])
    nt.links.new(t.outputs["Alpha"], b.inputs["Alpha"])
    b.inputs["Roughness"].default_value = 0.7
    m.blend_method = "CLIP"
    m.alpha_threshold = 0.5
    m.use_backface_culling = False
    return m


def frond(bm, uv, origin, yaw, elev, length, droop, width, fold, segs=8):
    """One frond as a strip of quads along its rachis: it leaves `origin` heading `yaw` at `elev`
    above the horizontal and bends down by `droop` radians over its length. Three vertices across:
    the two edges stand `fold` above the rachis, as a date palm's leaflets rise in a V."""
    d_side = Vector((math.cos(yaw + math.pi / 2), math.sin(yaw + math.pi / 2), 0.0))
    p = Vector(origin)
    rows = []
    for i in range(segs + 1):
        t = i / segs
        a = elev - droop * t * t
        fwd = Vector((math.cos(yaw) * math.cos(a), math.sin(yaw) * math.cos(a), math.sin(a)))
        up = fwd.cross(d_side).normalized()
        if up.z < 0:
            up = -up
        w = width * (0.35 + 0.65 * min(1.0, t * 3.0))  # narrow at the stalk
        row = [bm.verts.new(p + d_side * (w * 0.5 * k) + up * (fold * w * abs(k))) for k in (-1, 0, 1)]
        rows.append((row, t))
        p = p + fwd * (length / segs)
    for i in range(segs):
        (r0, t0), (r1, t1) = rows[i], rows[i + 1]
        for j in range(2):
            f = bm.faces.new((r0[j], r0[j + 1], r1[j + 1], r1[j]))
            for loop, (u, v) in zip(f.loops, ((j * 0.5, t0), ((j + 1) * 0.5, t0), ((j + 1) * 0.5, t1), (j * 0.5, t1))):
                loop[uv].uv = (u, v)


def make_date_palm(variant=0):
    """A date palm (nakhla): a ringed trunk of old leaf bases rising with a slight curve, a crown of
    grey-green fronds (the young ones upright, the old ones arching out and down), a skirt of dead
    straw-brown fronds hanging under them, and in the fruiting variants bunches of dates.
    variant 0: 8.5 m, nearly straight; 1: 6 m, leaning, with dates; 2: a young palm 3 m high with a
    stump of a trunk, fronds from low down, no dead skirt. Origin at the foot of the trunk."""
    rng = random.Random(41 + variant * 17)
    height, lean, r0 = [(8.5, 0.35, 0.26), (6.0, 0.9, 0.24), (0.45, 0.0, 0.3)][variant]
    bark = pbr(f"palm_bark{variant}", "palm_trunk_bark", tint=(0.82, 0.76, 0.68))
    bark.node_tree.nodes.remove([n for n in bark.node_tree.nodes if n.type == "TEX_IMAGE" and "rough" in n.image.name][0])
    bark.node_tree.nodes["Principled BSDF"].inputs["Roughness"].default_value = 0.85
    live = frond_mat("frond_live", "live")
    dry = frond_mat("frond_dry", "dry")
    lean_dir = rng.uniform(0, math.tau)
    top = Vector((math.cos(lean_dir) * lean, math.sin(lean_dir) * lean, height))

    def axis(t):  # a quadratic curve: straight up at the foot, leaning more towards the top
        return Vector((top.x * t * t, top.y * t * t, height * t))

    # Trunk: rings every ~0.55 m, 10 sides, wider at the foot and swelling under the crown.
    sides = 10
    rings = max(3, int(height / 0.55))
    bm = bmesh.new()
    uvl = bm.loops.layers.uv.verify()
    ring_v = []
    for i in range(rings + 1):
        t = i / rings
        c = axis(t)
        r = r0 * (1.0 + 0.25 * max(0.0, 0.15 - t) / 0.15 - 0.12 * t + 0.18 * max(0.0, t - 0.9) / 0.1)
        ring_v.append([bm.verts.new(c + Vector((math.cos(a) * r, math.sin(a) * r, 0)))
                       for a in (k * math.tau / sides for k in range(sides))])
    circ = math.tau * r0
    for i in range(rings):
        for k in range(sides):
            k1 = (k + 1) % sides
            f = bm.faces.new((ring_v[i][k], ring_v[i][k1], ring_v[i + 1][k1], ring_v[i + 1][k]))
            for loop, (u, v) in zip(f.loops, ((k, i), (k + 1, i), (k + 1, i + 1), (k, i + 1))):
                loop[uvl].uv = (u / sides * circ / 0.55, v * (height / rings) / 0.55)
    bm.faces.new(ring_v[-1][::-1])
    me = bpy.data.meshes.new("trunk")
    bm.to_mesh(me)
    bm.free()
    trunk = bpy.data.objects.new("trunk", me)
    bpy.context.collection.objects.link(trunk)
    trunk.data.materials.append(bark)
    bpy.context.view_layer.objects.active = trunk
    trunk.select_set(True)
    bpy.ops.object.shade_smooth()

    # Crown: live fronds by the golden angle, the youngest (innermost) upright and short.
    crown = axis(1.0) + Vector((0, 0, 0.1))
    n_live = [34, 30, 22][variant]
    flen = [3.4, 3.0, 2.6][variant]
    bm = bmesh.new()
    uvl = bm.loops.layers.uv.verify()
    golden = math.pi * (3 - math.sqrt(5))
    for i in range(n_live):
        k = i / (n_live - 1)  # 0 youngest .. 1 oldest
        yaw = i * golden + rng.uniform(-0.1, 0.1)
        elev = math.radians(78 - 95 * k + rng.uniform(-6, 6))
        length = flen * (0.6 + 0.4 * min(1.0, k * 2.5)) * rng.uniform(0.9, 1.08)
        droop = math.radians(15 + 55 * k)
        base = crown + Vector((math.cos(yaw) * 0.12, math.sin(yaw) * 0.12, -0.25 * k))
        frond(bm, uvl, base, yaw, elev, length, droop, 1.15, 0.22)
    me = bpy.data.meshes.new("live")
    bm.to_mesh(me)
    bm.free()
    live_o = bpy.data.objects.new("live", me)
    bpy.context.collection.objects.link(live_o)
    live_o.data.materials.append(live)

    # Skirt of dead fronds hanging against the trunk under the crown.
    bm = bmesh.new()
    uvl = bm.loops.layers.uv.verify()
    n_dry = [10, 8, 0][variant]
    for i in range(n_dry):
        yaw = i * math.tau / n_dry + rng.uniform(-0.2, 0.2)
        base = crown + Vector((math.cos(yaw) * 0.2, math.sin(yaw) * 0.2, -0.35))
        frond(bm, uvl, base, yaw, math.radians(rng.uniform(-62, -48)), flen * rng.uniform(0.55, 0.75),
              math.radians(rng.uniform(15, 30)), 0.8, 0.1, segs=5)
    parts = [trunk, live_o]
    if n_dry:
        me = bpy.data.meshes.new("dry")
        bm.to_mesh(me)
        dry_o = bpy.data.objects.new("dry", me)
        bpy.context.collection.objects.link(dry_o)
        dry_o.data.materials.append(dry)
        parts.append(dry_o)
    bm.free()

    if variant == 1:
        # Bunches of dates on long orange stalks, hanging out over the old fronds.
        cols = palette("dates_pal", [(0.75, 0.42, 0.08), (0.55, 0.2, 0.05), (0.8, 0.55, 0.15)])
        for b in range(4):
            yaw = b * math.tau / 4 + 0.4
            out = Vector((math.cos(yaw), math.sin(yaw), 0))
            stalk = box(f"stalk{b}", (0.03, 0.03, 0.7), (0, 0, 0), cols)
            stalk.rotation_euler = (0, math.radians(55), yaw)
            stalk.location = crown + out * 0.4 + Vector((0, 0, -0.35))
            bpy.ops.object.select_all(action="DESELECT")
            stalk.select_set(True)
            bpy.context.view_layer.objects.active = stalk
            bpy.ops.object.transform_apply(location=True, rotation=True)
            palette_uv(stalk, cols, 2)
            bpy.ops.mesh.primitive_ico_sphere_add(subdivisions=2, radius=1, location=crown + out * 0.72 + Vector((0, 0, -0.85)))
            bunch = bpy.context.active_object
            bunch.scale = (0.2, 0.2, 0.36)
            bpy.ops.object.transform_apply(scale=True)
            for v in bunch.data.vertices:  # lumpy: the dates stand out of the bunch
                v.co += v.normal * rng.uniform(-0.02, 0.035)
            palette_uv(bunch, cols, b % 2)
            parts += [stalk, bunch]
    o = join(parts, f"date_palm_0{variant + 1}")
    o["png"] = True  # keep the frond pictures' transparency
    return o


# --- Export and preview -------------------------------------------------------------------------

def ground_to_zero(o):
    bpy.context.view_layer.update()
    zmin = min((o.matrix_world @ Vector(c)).z for c in o.bound_box)
    o.location.z -= zmin
    bpy.ops.object.select_all(action="DESELECT")
    o.select_set(True)
    bpy.context.view_layer.objects.active = o
    bpy.ops.object.transform_apply(location=True)


def export(o, pid):
    folder = os.path.join(OUT, pid)
    os.makedirs(folder, exist_ok=True)
    bpy.ops.object.select_all(action="DESELECT")
    o.select_set(True)
    bpy.ops.export_scene.gltf(filepath=os.path.join(folder, f"{pid}.gltf"), export_format="GLTF_SEPARATE",
                              export_texture_dir="textures", use_selection=True, export_yup=True,
                              export_apply=True, export_image_format="AUTO" if o.get("png") else "JPEG")
    tint_gltf(os.path.join(folder, f"{pid}.gltf"))
    tris = sum(len(p.vertices) - 2 for p in o.data.polygons)
    print(f"{pid}: exported, {tris} triangles")
    return tris


def tint_gltf(path):
    """Write each tinted material's tint as its baseColorFactor (glTF multiplies it by the picture)."""
    with open(path) as f:
        g = json.load(f)
    for m in g.get("materials", []):
        if m["name"] in TINTS:
            m.setdefault("pbrMetallicRoughness", {})["baseColorFactor"] = [*TINTS[m["name"]], 1.0]
    with open(path, "w") as f:
        json.dump(g, f, indent="\t", separators=(",", ":"))
        f.write("\n")


def render(o, pid):
    scn = bpy.context.scene
    scn.render.engine = "CYCLES"
    scn.cycles.device = "CPU"
    scn.cycles.samples = SAMPLES
    # Distro builds of Blender may lack OpenImageDenoise; more samples stand in for it there.
    scn.cycles.use_denoising = getattr(bpy.app.build_options, "openimagedenoise", False)
    scn.render.resolution_x, scn.render.resolution_y = 1280, 720
    scn.view_settings.view_transform = "AgX" if "AgX" in [v.identifier for v in type(scn.view_settings).bl_rna.properties["view_transform"].enum_items] else "Filmic"
    world = bpy.data.worlds.new("sky")
    scn.world = world
    world.use_nodes = True
    env = world.node_tree.nodes.new("ShaderNodeTexEnvironment")
    env.image = bpy.data.images.load(HDRI)
    world.node_tree.links.new(env.outputs["Color"], world.node_tree.nodes["Background"].inputs["Color"])
    # Sand underfoot.
    bpy.ops.mesh.primitive_plane_add(size=120, location=(0, 0, 0))
    g = bpy.context.active_object
    cube_uv(g, 2.0)
    g.data.materials.append(pbr("sand", "gravelly_sand", scale=1.0))
    bpy.ops.object.light_add(type="SUN", location=(4, -6, 8))
    sun = bpy.context.active_object
    sun.data.energy = 4.0
    sun.data.angle = math.radians(1.0)
    sun.rotation_euler = (math.radians(50), 0, math.radians(35))
    dims = o.dimensions
    r = max(dims.x, dims.y, dims.z) * 1.35 + 1.0
    bpy.ops.object.camera_add(location=(r * 0.75, -r * 1.05, dims.z * 0.6 + r * 0.35))
    cam = bpy.context.active_object
    cam.data.lens = 40
    target = Vector((0, 0, dims.z * 0.45))
    cam.rotation_euler = (target - cam.location).to_track_quat("-Z", "Y").to_euler()
    scn.camera = cam
    os.makedirs(RENDERS, exist_ok=True)
    scn.render.filepath = os.path.join(RENDERS, f"{pid}.png")
    bpy.ops.render.render(write_still=True)
    print(f"{pid}: rendered")


def main():
    stats = {}
    only = argv[argv.index("--only") + 1].split(",") if "--only" in argv else None
    for pid, make in (("sandbag_wall_01", make_sandbag_wall), ("najdi_gate_01", make_najdi_gate),
                      ("souq_stall_01", make_souq_stall), ("souq_stall_02", lambda: make_souq_stall(1)),
                      ("najdi_bench_01", make_najdi_bench), ("najdi_bench_02", lambda: make_najdi_bench(1)),
                      ("sadu_hanging_01", make_sadu_hanging), ("sadu_hanging_02", lambda: make_sadu_hanging(1)),
                      ("rolled_rugs_01", make_rolled_rugs),
                      ("spice_sacks_01", make_spice_sacks), ("grain_sacks_01", make_grain_sacks),
                      ("najdi_well_01", make_najdi_well), ("coffee_table_01", make_coffee_table),
                      ("najdi_door_01", make_najdi_door), ("najdi_door_02", lambda: make_najdi_door(1)),
                      ("najdi_door_03", lambda: make_najdi_door(2)),
                      ("najdi_window_s01", lambda: make_najdi_window(False)), ("najdi_window_s02", lambda: make_najdi_window(False, 1)),
                      ("najdi_window_l01", lambda: make_najdi_window(True)), ("najdi_window_l02", lambda: make_najdi_window(True, 1)),
                      ("najdi_spout_01", make_najdi_spout),
                      ("date_palm_01", make_date_palm), ("date_palm_02", lambda: make_date_palm(1)),
                      ("date_palm_03", lambda: make_date_palm(2))):
        if only and pid not in only:
            continue
        clear()
        o = make()
        if not o.get("keep_origin"):
            ground_to_zero(o)
        else:
            # A join keeps its first part's origin; the mesh must be in the model's own space.
            bpy.ops.object.select_all(action="DESELECT")
            o.select_set(True)
            bpy.context.view_layer.objects.active = o
            bpy.ops.object.transform_apply(location=True, rotation=True, scale=True)
        stats[pid] = export(o, pid)
        if RENDER:
            render(o, pid)
    # Blender copies each texture into every prop's folder; point them at one shared copy instead.
    sys.path.insert(0, str(Path(__file__).resolve().parents[1]))
    import share_model_textures
    share_model_textures.share(set(stats))
    print("done", stats)


main()
