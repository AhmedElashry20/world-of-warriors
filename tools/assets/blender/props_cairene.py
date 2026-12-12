"""Builds the Cairene districts' own street props (Old Cairo, Downtown Cairo, Khartoum) in Blender
and exports them as glTF for Godot, with a preview render of each.

    blender -b --python tools/assets/blender/props_cairene.py -- [--no-render] [--samples 48] [--only id,id]

Made here from code like make_props.py's (its scene helpers are copied below, that file is left
as it is), with the CC0 texture sets already in assets/textures that the other Blender props use,
so no texture is added to the game. Each prop stands by a wall: its long side along X, its front
towards -Y (towards +Z in Godot), its footprint centred on the origin. They go to
assets/models/<id>/<id>.gltf, previews to docs/renders/<id>.png.

Props:
  cairene_foul_cart     Old Cairo's breakfast cart: a painted wooden barrow on two wheels, a big
                        copper pot of beans in it, bread on a tray, oil and spice bottles
  cairene_kiosk         a Downtown kiosk: a green steel booth with a counter, a fridge of drinks,
                        racks of papers and snacks, a flap roof over the front
  cairene_zeer_stand    Khartoum's street water: two big clay jars with lids on an iron stand under
                        a small tin roof, a tin cup on a chain
  cairene_tea_stall     a Khartoum tea seller's corner: a low tin box for a table, a charcoal stove
                        with a kettle, a tray of glasses, jars of sugar and spice, low stools
"""
import json
import math
import os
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


# --- Scene helpers (copied from make_props.py) --------------------------------------------------

def clear():
    bpy.ops.wm.read_factory_settings(use_empty=True)


TINTS = {}


def pbr(name, tex_set, scale=1.0, tint=None, res="1k"):
    """A Principled material from a texture set (diff, nor_gl, rough), its UVs scaled."""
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


def cube_uv(o, size=1.0):
    """Box-projected UVs in metres (a texture set covers `size` m)."""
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
        mod.segments = 1
        bpy.ops.object.modifier_apply(modifier="bevel")
    if mat is not None:
        cube_uv(o)
        o.data.materials.append(mat)
    return o


def join(objs, name):
    bpy.ops.object.select_all(action="DESELECT")
    for o in objs:
        o.select_set(True)
    bpy.context.view_layer.objects.active = objs[0]
    bpy.ops.object.join()
    o = bpy.context.active_object
    o.name = name
    return o


def palette(name, colours):
    """Many small plain-coloured parts in one material: a strip of 16 px colour cells."""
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
    nt.nodes["Principled BSDF"].inputs["Roughness"].default_value = 0.7
    m["cells"] = n
    return m


def palette_uv(o, mat, cell):
    n = mat["cells"]
    if not o.data.uv_layers:
        o.data.uv_layers.new()
    for d in o.data.uv_layers.active.data:
        d.uv = ((cell + 0.5) / n, 0.5)
    o.data.materials.clear()
    o.data.materials.append(mat)


def pbox(size, loc, pal, cell, rot_z=0.0):
    """A box in one palette cell."""
    o = box("p", size, loc, None, 0.0, rot_z)
    palette_uv(o, pal, cell)
    return o


def ring_of(name, profile, mats, seg=24, uv_size=1.0):
    """A lathe-turned ring from a profile [(radius, z, material index), ...] round Z."""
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


def turned(profile, mats, loc, seg=16, uv_size=0.5):
    o = ring_of("turned", profile, mats, seg, uv_size)
    o.location = loc
    bpy.context.view_layer.objects.active = o
    bpy.ops.object.select_all(action="DESELECT")
    o.select_set(True)
    bpy.ops.object.transform_apply(location=True)
    return o


def cyl(r, depth, loc, rot=(0, 0, 0), verts=12):
    bpy.ops.mesh.primitive_cylinder_add(vertices=verts, radius=r, depth=depth, location=loc, rotation=rot)
    return bpy.context.active_object


def rod(a, b, r, pal, cell, verts=6):
    """A thin round bar from a to b in one palette cell."""
    a, b = Vector(a), Vector(b)
    d = b - a
    o = cyl(r, d.length, (a + b) / 2, verts=verts)
    o.rotation_euler = d.to_track_quat("Z", "Y").to_euler()
    bpy.ops.object.transform_apply(rotation=True)
    palette_uv(o, pal, cell)
    return o


def wheel(x, y, z, r, pal, rim_cell, hub_cell, spokes=8):
    """A bicycle-type wheel in the XZ plane: tyre, rim and spokes."""
    parts = []
    bpy.ops.mesh.primitive_torus_add(major_radius=r, minor_radius=0.022, major_segments=20, minor_segments=5,
                                     location=(x, y, z), rotation=(math.radians(90), 0, 0))
    t = bpy.context.active_object
    palette_uv(t, pal, rim_cell)
    parts.append(t)
    for k in range(spokes):
        a = math.pi * k / spokes
        parts.append(rod((x - math.cos(a) * r, y, z - math.sin(a) * r), (x + math.cos(a) * r, y, z + math.sin(a) * r), 0.005, pal, hub_cell, 4))
    h = cyl(0.04, 0.08, (x, y, z), (math.radians(90), 0, 0), 8)
    palette_uv(h, pal, hub_cell)
    parts.append(h)
    return parts


# --- Props --------------------------------------------------------------------------------------

def make_foul_cart():
    """Old Cairo's foul cart (عربية الفول): a wooden barrow painted green and red with a yellow
    edge, on two bicycle wheels at the back and a leg at the front, push handles to the left; in
    it the big copper pot (قدرة) with its lid and a ladle, a tray of round loaves, bottles of oil
    and lemon and a tin of cumin. 1.7 m long, 0.8 m deep, the pot's lid at 1.3 m."""
    wood = pbr("cart_wood", "weathered_brown_planks", scale=0.6, tint=(0.9, 0.82, 0.72))
    pal = palette("cart_paint", [(0.08, 0.26, 0.14), (0.45, 0.07, 0.05), (0.62, 0.48, 0.1),
                                 (0.05, 0.05, 0.05), (0.55, 0.55, 0.55), (0.62, 0.42, 0.2),
                                 (0.55, 0.45, 0.05), (0.75, 0.68, 0.3), (0.35, 0.18, 0.07)])
    copper = plain("cart_copper", (0.62, 0.3, 0.16), 0.38, 0.85)
    parts = []
    # The bed: a plank floor and painted side boards.
    BED = 0.74
    parts.append(box("floor", (1.5, 0.74, 0.05), (0.05, 0, BED), wood, 0.005))
    for y in (-0.37, 0.37):
        parts.append(pbox((1.5, 0.03, 0.2), (0.05, y, BED + 0.12), pal, 0))
        parts.append(pbox((1.5, 0.035, 0.03), (0.05, y, BED + 0.235), pal, 2))
    for x in (-0.7, 0.8):
        parts.append(pbox((0.03, 0.74, 0.2), (x, 0, BED + 0.12), pal, 1))
        parts.append(pbox((0.035, 0.76, 0.03), (x, 0, BED + 0.235), pal, 2))
    # A red panel along the front with a yellow star-like diamond.
    parts.append(pbox((1.5, 0.02, 0.32), (0.05, -0.385, BED - 0.16), pal, 1))
    parts.append(pbox((0.16, 0.012, 0.16), (0.05, -0.398, BED - 0.16), pal, 2, math.radians(45)))
    # Wheels under the back (right), a leg at the front, the axle and the handles.
    for y in (-0.42, 0.42):
        parts += wheel(0.45, y, 0.33, 0.33, pal, 3, 4)
    parts.append(rod((0.45, -0.46, 0.33), (0.45, 0.46, 0.33), 0.015, pal, 4))
    for y in (-0.3, 0.3):
        parts.append(rod((-0.55, y, BED - 0.02), (-0.55, y, 0.0), 0.025, pal, 3))
        parts.append(rod((-0.68, y, BED + 0.02), (-0.85, y, BED + 0.12), 0.022, pal, 8))
    # The pot: wide belly, narrow neck, a domed lid with a knob.
    prof = [(0.0, 0.0, 0), (0.14, 0.0, 0), (0.24, 0.08, 0), (0.27, 0.2, 0), (0.24, 0.33, 0), (0.15, 0.42, 0),
            (0.12, 0.47, 0), (0.15, 0.5, 0), (0.13, 0.52, 0), (0.09, 0.56, 0), (0.03, 0.58, 0), (0.025, 0.62, 0), (0.0, 0.63, 0)]
    parts.append(turned(prof, [copper], (0.3, 0.02, BED + 0.025), 20, 0.3))
    # A ladle hooked on the neck.
    parts.append(rod((0.42, -0.06, BED + 0.6), (0.6, -0.12, BED + 0.25), 0.008, pal, 4))
    # The bread tray and the round loaves (عيش بلدي) stacked on it.
    parts.append(pbox((0.5, 0.42, 0.025), (-0.3, 0.05, BED + 0.04), pal, 4))
    for i, (x, y, z) in enumerate(((-0.42, -0.06, 0.07), (-0.2, -0.04, 0.07), (-0.34, 0.14, 0.07), (-0.14, 0.15, 0.07),
                                    (-0.32, 0.03, 0.1), (-0.22, 0.08, 0.13))):
        bpy.ops.mesh.primitive_uv_sphere_add(segments=10, ring_count=4, radius=0.1, location=(x, y, BED + z))
        b = bpy.context.active_object
        b.scale = (1.0, 1.0, 0.18)
        b.rotation_euler = (0.15 * (i % 3 - 1), 0.12 * ((i + 1) % 3 - 1), 0)
        bpy.ops.object.transform_apply(scale=True, rotation=True)
        palette_uv(b, pal, 5)
        parts.append(b)
    # Bottles of oil and lemon, and a cumin tin, at the front corner.
    for k, (x, cell, h) in enumerate(((0.62, 6, 0.24), (0.68, 7, 0.22), (0.56, 6, 0.24))):
        bp = [(0.0, 0.0, 0), (0.035, 0.0, 0), (0.035, h * 0.7, 0), (0.014, h * 0.85, 0), (0.014, h, 0), (0.0, h, 0)]
        b = turned(bp, [], (x, -0.24 + 0.07 * k, BED + 0.025), 8)
        palette_uv(b, pal, cell)
        parts.append(b)
    t = cyl(0.05, 0.1, (0.7, 0.2, BED + 0.075), verts=10)
    palette_uv(t, pal, 1)
    parts.append(t)
    o = join(parts, "cairene_foul_cart")
    return o


def make_kiosk():
    """A Downtown kiosk (كشك): a steel booth painted dark green, its front open over a counter,
    a glass-fronted drinks fridge at the side, racks of newspapers and crisps hung in the opening,
    a strip of signboard on top and a sheet-steel flap propped out over the front. 1.6 m wide,
    0.9 m deep, 2.35 m high (the flap 0.55 m out at the top)."""
    pal = palette("kiosk_paint", [(0.06, 0.2, 0.12), (0.05, 0.14, 0.09), (0.55, 0.55, 0.52), (0.08, 0.08, 0.08),
                                  (0.6, 0.06, 0.04), (0.08, 0.2, 0.45), (0.75, 0.62, 0.1), (0.85, 0.83, 0.78),
                                  (0.15, 0.32, 0.38), (0.5, 0.3, 0.12), (0.7, 0.66, 0.6)])
    wood = pbr("kiosk_wood", "old_planks_02", scale=0.6, tint=(0.8, 0.7, 0.6))
    parts = []
    W, D, H = 1.6, 0.9, 2.2
    # Walls: back, sides; the front only below the counter and above the opening.
    parts.append(pbox((W, 0.04, H), (0, D / 2 - 0.02, H / 2), pal, 0))
    for x in (-W / 2 + 0.02, W / 2 - 0.02):
        parts.append(pbox((0.04, D, H), (x, 0, H / 2), pal, 0))
    parts.append(pbox((W, 0.04, 0.95), (0, -D / 2 + 0.02, 0.475), pal, 0))
    parts.append(pbox((W, 0.04, 0.3), (0, -D / 2 + 0.02, H - 0.15), pal, 0))
    # Base skirting, a darker band, and the roof slab.
    parts.append(pbox((W + 0.04, D + 0.04, 0.12), (0, 0, 0.06), pal, 1))
    parts.append(pbox((W + 0.1, D + 0.1, 0.05), (0, 0, H + 0.025), pal, 1))
    # The signboard: red with a pale blank panel (no words, no brand).
    parts.append(pbox((W, 0.03, 0.22), (0, -D / 2 - 0.01, H - 0.12), pal, 4))
    parts.append(pbox((W * 0.62, 0.012, 0.13), (0, -D / 2 - 0.028, H - 0.12), pal, 7))
    # The counter: a plank shelf out over the front, on two brackets.
    parts.append(box("counter", (W - 0.08, 0.32, 0.04), (0, -D / 2 - 0.12, 0.97), wood, 0.004))
    for x in (-0.6, 0.6):
        parts.append(pbox((0.03, 0.26, 0.03), (x, -D / 2 - 0.1, 0.9), pal, 3, 0))
    # Inside: shelves at the back with packets, the fridge on the right.
    for z in (1.2, 1.5, 1.8):
        parts.append(pbox((W - 0.5, 0.25, 0.02), (-0.2, D / 2 - 0.16, z), pal, 2))
        for k in range(7):
            parts.append(pbox((0.1, 0.06, 0.16), (-0.72 + k * 0.15, D / 2 - 0.16, z + 0.09), pal, (4, 5, 6, 8, 9)[(k + int(z * 10)) % 5]))
    parts.append(pbox((0.42, 0.55, 1.3), (W / 2 - 0.26, 0.1, 0.65 + 0.12), pal, 7))
    parts.append(pbox((0.36, 0.01, 0.9), (W / 2 - 0.26, -0.18, 0.85), pal, 8))
    for z in (0.55, 0.8, 1.05, 1.3):
        for k in range(3):
            parts.append(pbox((0.07, 0.07, 0.17), (W / 2 - 0.38 + k * 0.11, -0.13, z), pal, (4, 6, 5)[k]))
    # Newspapers clipped on a wire across the opening, and strips of crisp packets hung down.
    parts.append(rod((-W / 2 + 0.04, -D / 2 + 0.03, 1.85), (W / 2 - 0.04, -D / 2 + 0.03, 1.85), 0.004, pal, 3, 4))
    for k in range(5):
        parts.append(pbox((0.22, 0.008, 0.3), (-0.58 + k * 0.25, -D / 2 + 0.03, 1.69), pal, 10))
        parts.append(pbox((0.18, 0.009, 0.05), (-0.58 + k * 0.25, -D / 2 + 0.025, 1.78), pal, 3))
    for x in (-0.72, 0.72):
        for k in range(4):
            parts.append(pbox((0.09, 0.03, 0.11), (x, -D / 2 - 0.0, 1.78 - k * 0.13), pal, (4, 6, 5, 9)[k]))
    # The flap: a steel sheet hinged at the roof's front edge, propped out on two bars.
    flap = pbox((W + 0.06, 0.6, 0.02), (0, -D / 2 - 0.27, H - 0.03), pal, 1)
    flap.rotation_euler[0] = math.radians(-14)
    bpy.ops.object.select_all(action="DESELECT")
    flap.select_set(True)
    bpy.context.view_layer.objects.active = flap
    bpy.ops.object.transform_apply(rotation=True)
    parts.append(flap)
    for x in (-W / 2 + 0.05, W / 2 - 0.05):
        parts.append(rod((x, -D / 2 + 0.01, H - 0.45), (x, -D / 2 - 0.5, H - 0.12), 0.01, pal, 3))
    o = join(parts, "cairene_kiosk")
    return o


def make_zeer_stand():
    """Khartoum's street water (الزير): two big round clay jars, wet and dark at the foot, each with
    a tin lid and a cloth over it, on a welded angle-iron stand, under a little sloped roof of
    corrugated tin on four posts, a tin cup on a chain. 1.2 m wide, 0.6 m deep, 1.75 m high."""
    clay = pbr("zeer_clay", "najdi_mud_plaster", scale=0.9, tint=(0.82, 0.48, 0.3))
    wet = pbr("zeer_wet", "najdi_mud_plaster", scale=0.9, tint=(0.45, 0.25, 0.16))
    pal = palette("zeer_iron", [(0.12, 0.11, 0.1), (0.3, 0.27, 0.23), (0.42, 0.38, 0.3), (0.2, 0.3, 0.42), (0.55, 0.53, 0.5)])
    parts = []
    W, D, LEG = 1.2, 0.6, 0.5
    # The stand: four legs, a ring of angle iron at the top, a cross bar low down.
    for x in (-W / 2 + 0.03, W / 2 - 0.03):
        for y in (-D / 2 + 0.03, D / 2 - 0.03):
            parts.append(pbox((0.035, 0.035, 1.75), (x, y, 0.875), pal, 0))
    for y in (-D / 2 + 0.03, D / 2 - 0.03):
        parts.append(pbox((W, 0.035, 0.035), (0, y, LEG), pal, 0))
        parts.append(pbox((W, 0.03, 0.03), (0, y, 0.12), pal, 0))
    for x in (-W / 2 + 0.03, 0.0, W / 2 - 0.03):
        parts.append(pbox((0.035, D, 0.035), (x, 0, LEG), pal, 0))
    # The roof: a tin sheet sloping to the back, on the legs.
    roof = pbox((W + 0.25, D + 0.3, 0.015), (0, 0.02, 1.76), pal, 1)
    roof.rotation_euler[0] = math.radians(8)
    bpy.ops.object.select_all(action="DESELECT")
    roof.select_set(True)
    bpy.context.view_layer.objects.active = roof
    bpy.ops.object.transform_apply(rotation=True)
    parts.append(roof)
    # The jars: round-bellied, a short neck and rolled lip, sitting in the frame.
    prof = [(0.0, 0.0, 1), (0.1, 0.0, 1), (0.2, 0.06, 1), (0.27, 0.18, 0), (0.29, 0.32, 0), (0.26, 0.48, 0),
            (0.18, 0.6, 0), (0.15, 0.64, 0), (0.17, 0.67, 0), (0.15, 0.69, 0), (0.0, 0.69, 0)]
    for x in (-0.3, 0.3):
        parts.append(turned(prof, [clay, wet], (x, 0, LEG - 0.2), 18, 0.6))
        lid = cyl(0.18, 0.02, (x, 0, LEG + 0.5), verts=14)
        palette_uv(lid, pal, 4)
        parts.append(lid)
        # A cloth draped over the lid.
        bpy.ops.mesh.primitive_uv_sphere_add(segments=10, ring_count=5, radius=0.2, location=(x, 0, LEG + 0.51))
        cl = bpy.context.active_object
        cl.scale = (1.0, 1.0, 0.25)
        bpy.ops.object.transform_apply(scale=True)
        palette_uv(cl, pal, 3 if x < 0 else 2)
        parts.append(cl)
    # The cup on its chain from the front bar.
    parts.append(rod((0.0, -D / 2 + 0.02, LEG), (0.0, -D / 2 - 0.02, LEG - 0.2), 0.005, pal, 1, 4))
    cup = turned([(0.0, 0.0, 0), (0.04, 0.0, 0), (0.045, 0.09, 0), (0.0, 0.09, 0)], [], (0.0, -D / 2 - 0.02, LEG - 0.3), 10)
    palette_uv(cup, pal, 4)
    parts.append(cup)
    o = join(parts, "cairene_zeer_stand")
    return o


def make_tea_stall():
    """A Khartoum tea seller's corner (ست الشاي): a low painted tin box for a table with a cloth on
    it, a charcoal stove (كانون) with a kettle on the coals, a tray of small glasses, jars of sugar,
    tea and spice, a thermos; three low stools (بنابر) in front. 1.4 m wide, 0.95 m deep."""
    wood = pbr("tea_wood", "weathered_brown_planks", scale=0.5, tint=(0.8, 0.68, 0.55))
    pal = palette("tea_paint", [(0.12, 0.3, 0.42), (0.5, 0.12, 0.08), (0.38, 0.38, 0.36), (0.06, 0.05, 0.05),
                                (0.6, 0.45, 0.12), (0.75, 0.72, 0.62), (0.4, 0.2, 0.08), (0.7, 0.25, 0.05),
                                (0.15, 0.4, 0.22), (0.62, 0.55, 0.38)])
    parts = []
    # The box against the wall, its cloth and the things on it.
    BY, BZ = 0.25, 0.5
    parts.append(pbox((0.95, 0.42, BZ), (-0.15, BY, BZ / 2), pal, 0))
    parts.append(pbox((0.97, 0.44, 0.015), (-0.15, BY, BZ + 0.007), pal, 1))
    parts.append(pbox((0.97, 0.015, 0.12), (-0.15, BY - 0.22, BZ - 0.05), pal, 1))
    parts.append(pbox((0.4, 0.3, 0.012), (-0.25, BY - 0.02, BZ + 0.02), pal, 2))
    for k in range(8):
        g = turned([(0.0, 0.0, 0), (0.018, 0.0, 0), (0.024, 0.07, 0), (0.0, 0.07, 0)], [], (-0.4 + (k % 4) * 0.08, BY - 0.08 + (k // 4) * 0.1, BZ + 0.026), 6)
        palette_uv(g, pal, 5 if k % 3 else 7)
        parts.append(g)
    for k, (x, cell) in enumerate(((0.06, 5), (0.15, 6), (0.24, 4))):
        j = turned([(0.0, 0.0, 0), (0.045, 0.0, 0), (0.045, 0.14, 0), (0.03, 0.16, 0), (0.0, 0.16, 0)], [], (x, BY + 0.08, BZ + 0.015), 10)
        palette_uv(j, pal, cell)
        parts.append(j)
    th = cyl(0.06, 0.32, (-0.52, BY + 0.1, BZ + 0.175), verts=10)
    palette_uv(th, pal, 8)
    parts.append(th)
    # The stove on the ground at the right: a tin bowl on three legs, coals, the kettle on top.
    SX, SY = 0.5, 0.2
    stove = turned([(0.0, 0.18, 0), (0.12, 0.18, 0), (0.17, 0.3, 0), (0.15, 0.3, 0), (0.0, 0.26, 0)], [], (SX, SY, 0.0), 12)
    palette_uv(stove, pal, 3)
    parts.append(stove)
    for a in range(3):
        an = math.tau * a / 3
        parts.append(rod((SX + math.cos(an) * 0.1, SY + math.sin(an) * 0.1, 0.18), (SX + math.cos(an) * 0.14, SY + math.sin(an) * 0.14, 0.0), 0.012, pal, 3))
    coal = cyl(0.14, 0.03, (SX, SY, 0.29), verts=12)
    palette_uv(coal, pal, 7)
    parts.append(coal)
    kp = [(0.0, 0.0, 0), (0.1, 0.0, 0), (0.12, 0.06, 0), (0.1, 0.16, 0), (0.05, 0.2, 0), (0.035, 0.22, 0), (0.0, 0.22, 0)]
    parts.append(palette_uv_ret(turned(kp, [], (SX, SY, 0.305), 12), pal, 2))
    parts.append(rod((SX + 0.1, SY, 0.42), (SX + 0.2, SY, 0.5), 0.012, pal, 2))
    parts.append(rod((SX - 0.06, SY, 0.5), (SX + 0.06, SY, 0.5), 0.008, pal, 3))
    # Three low stools in front: a wooden frame and a woven seat.
    for k, (x, y, rz) in enumerate(((-0.55, -0.3, 0.2), (-0.05, -0.38, -0.15), (0.45, -0.3, 0.35))):
        seat = pbox((0.32, 0.32, 0.04), (x, y, 0.3), pal, (4, 9, 8)[k], rz)
        parts.append(seat)
        for dx, dy in ((-0.13, -0.13), (0.13, -0.13), (-0.13, 0.13), (0.13, 0.13)):
            c, s = math.cos(rz), math.sin(rz)
            px, py = x + dx * c - dy * s, y + dx * s + dy * c
            leg = box("leg", (0.035, 0.035, 0.3), (px, py, 0.15), wood, 0.0, rz)
            parts.append(leg)
    o = join(parts, "cairene_tea_stall")
    return o


def palette_uv_ret(o, pal, cell):
    palette_uv(o, pal, cell)
    return o


# --- Export and preview (copied from make_props.py) ---------------------------------------------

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
                              export_apply=True, export_image_format="JPEG")
    tint_gltf(os.path.join(folder, f"{pid}.gltf"))
    tris = sum(len(p.vertices) - 2 for p in o.data.polygons)
    dims = o.dimensions
    print(f"{pid}: exported, {tris} triangles, {dims.x:.2f} x {dims.y:.2f} x {dims.z:.2f} m")
    return tris


def tint_gltf(path):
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
    scn.cycles.use_denoising = getattr(bpy.app.build_options, "openimagedenoise", False)
    scn.render.resolution_x, scn.render.resolution_y = 1280, 720
    scn.view_settings.view_transform = "AgX" if "AgX" in [v.identifier for v in type(scn.view_settings).bl_rna.properties["view_transform"].enum_items] else "Filmic"
    world = bpy.data.worlds.new("sky")
    scn.world = world
    world.use_nodes = True
    env = world.node_tree.nodes.new("ShaderNodeTexEnvironment")
    env.image = bpy.data.images.load(HDRI)
    world.node_tree.links.new(env.outputs["Color"], world.node_tree.nodes["Background"].inputs["Color"])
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


PROPS = (("cairene_foul_cart", make_foul_cart), ("cairene_kiosk", make_kiosk),
         ("cairene_zeer_stand", make_zeer_stand), ("cairene_tea_stall", make_tea_stall))


def main():
    stats = {}
    only = argv[argv.index("--only") + 1].split(",") if "--only" in argv else None
    for pid, make in PROPS:
        if only and pid not in only:
            continue
        clear()
        o = make()
        bpy.ops.object.select_all(action="DESELECT")
        o.select_set(True)
        bpy.context.view_layer.objects.active = o
        bpy.ops.object.transform_apply(location=True, rotation=True, scale=True)
        ground_to_zero(o)
        stats[pid] = export(o, pid)
        if RENDER:
            render(o, pid)
    sys.path.insert(0, str(Path(__file__).resolve().parents[1]))
    import share_model_textures
    share_model_textures.share(set(stats))
    print("done", stats)


main()
