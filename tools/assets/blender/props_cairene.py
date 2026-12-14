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
  cairene_lantern_shop  Al-Muizz's coppersmiths: a table of copper and brass, trays, a coffee pot,
                        Ramadan lanterns of coloured glass hung on a pole frame over it
  cairene_vendor_table  a Downtown street seller's table: piles of folded clothes, shoe boxes, a
                        stand of socks, a faded beach umbrella on a pole in a tyre
  cairene_rakuba        a Khartoum rakuba: a shade of rough poles and straw mats, a rope bed
                        (angareeb) under it and a clay water jar on a stand

Downtown's and Khartoum's street life (one shared palette strip, cairene_street, so the game merges them):
  cairene_taxi          the old black-and-white Cairo taxi, a boxy 1970s saloon with no make
  cairene_microbus      a white microbus with a blue stripe and a loaded roof rack, no make
  cairene_scooter       a red delivery scooter on its stand with a box on the back
  cairene_bin           the big green steel rubbish container, lid half open, bags round it
  cairene_trash         a heap of rubbish bags, boxes and bottles against a wall
  cairene_fruit_stand   a greengrocer's three steps of crates out on the pavement
  cairene_clothes_rack  a clothes shop's rail of shirts and galabeyas out front
  cairene_plastics      a household shop's stacks of buckets and basins, brooms
  cairene_cafe          an ahwa's two tin tables, cane chairs, tea glasses and a water pipe
  cairene_khartoum_taxi Khartoum's yellow taxi, the same boxy saloon all in yellow
  cairene_raksha        a Khartoum raksha, a three-wheeled motor rickshaw under a canvas top
  cairene_amjad         a Khartoum amjad, a small white van taxi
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


def wpole(a, b, r, mat, verts=7, uv=1.0):
    """A round pole from a to b in a textured material (box-projected UVs)."""
    a, b = Vector(a), Vector(b)
    d = b - a
    o = cyl(r, d.length, (a + b) / 2, verts=verts)
    o.rotation_euler = d.to_track_quat("Z", "Y").to_euler()
    bpy.ops.object.transform_apply(location=True, rotation=True)
    cube_uv(o, uv)
    o.data.materials.append(mat)
    return o


def lantern(x, y, z, size, pal, frame_cell, glass_cell):
    """A Ramadan lantern (فانوس) hung from (x, y, z): a six-sided body of coloured glass in a
    brass frame, a pointed cap and a ring on top, a small cone under it. `size` is its height."""
    s = size
    glass = turned([(0.0, s * 0.18, 0), (s * 0.13, s * 0.2, 0), (s * 0.2, s * 0.42, 0), (s * 0.2, s * 0.62, 0),
                    (s * 0.12, s * 0.74, 0), (0.0, s * 0.74, 0)], [], (x, y, z - s), 6)
    palette_uv(glass, pal, glass_cell)
    frame = turned([(0.0, 0.0, 0), (s * 0.03, 0.0, 0), (s * 0.13, s * 0.18, 0), (s * 0.22, s * 0.2, 0),
                    (s * 0.22, s * 0.24, 0), (s * 0.15, s * 0.24, 0)], [], (x, y, z - s), 6)
    palette_uv(frame, pal, frame_cell)
    cap = turned([(s * 0.15, s * 0.72, 0), (s * 0.22, s * 0.74, 0), (s * 0.2, s * 0.78, 0), (s * 0.06, s * 0.92, 0),
                  (s * 0.02, s * 0.96, 0), (0.0, s * 0.96, 0)], [], (x, y, z - s), 6)
    palette_uv(cap, pal, frame_cell)
    ring = rod((x, y, z - s * 0.04), (x, y, z), 0.006, pal, frame_cell, 4)
    return [glass, frame, cap, ring]


def make_lantern_shop():
    """An Al-Muizz coppersmith's and lantern seller's front (النحاسين): a wooden table of hammered
    copper and brass, trays standing on edge at the back, a coffee pot, bowls and jugs, and over
    it a pole frame with Ramadan lanterns of coloured glass hanging from the cross bar, a big one in
    the middle. 1.6 m wide, 0.7 m deep, 2.35 m high."""
    wood = pbr("muizz_wood", "old_planks_02", scale=0.6, tint=(0.72, 0.6, 0.5))
    copper = plain("muizz_copper", (0.6, 0.28, 0.13), 0.45, 0.6)
    brass = plain("muizz_brass", (0.62, 0.45, 0.16), 0.42, 0.6)
    pal = palette("muizz_glass", [(0.28, 0.2, 0.08), (0.7, 0.12, 0.08), (0.1, 0.32, 0.6), (0.12, 0.45, 0.2),
                                  (0.85, 0.6, 0.12), (0.5, 0.15, 0.45), (0.3, 0.22, 0.15)])
    parts = []
    TZ = 0.78
    # The table: a plank top on four legs, a shelf low down with more copper on it.
    parts.append(box("top", (1.5, 0.6, 0.05), (0, 0.02, TZ), wood, 0.005))
    parts.append(box("shelf", (1.4, 0.5, 0.03), (0, 0.04, 0.2), wood))
    for x in (-0.7, 0.7):
        for y in (-0.24, 0.28):
            parts.append(box("leg", (0.05, 0.05, TZ), (x, y, TZ / 2), wood))
    # Trays on edge at the back, leaning on the frame, and two lying flat at the front.
    for k, (x, r) in enumerate(((-0.5, 0.24), (-0.18, 0.2), (0.2, 0.26), (0.52, 0.18))):
        t = cyl(r, 0.012, (x, 0.27, TZ + 0.03 + r), (math.radians(80), 0, 0), 20)
        t.data.materials.append(copper if k % 2 == 0 else brass)
        parts.append(t)
    for x, r in ((-0.4, 0.16), (0.45, 0.14)):
        t = turned([(0.0, 0.0, 0), (r * 0.8, 0.0, 0), (r, 0.03, 0), (r * 0.96, 0.035, 0), (0.0, 0.01, 0)], [copper], (x, -0.12, TZ + 0.025), 18)
        parts.append(t)
    # A coffee pot (دلة) with its beak, two jugs and a bowl on the table, a big pot on the shelf.
    dp = [(0.0, 0.0, 0), (0.08, 0.0, 0), (0.085, 0.1, 0), (0.05, 0.16, 0), (0.04, 0.2, 0), (0.06, 0.23, 0),
          (0.035, 0.28, 0), (0.01, 0.31, 0), (0.0, 0.31, 0)]
    parts.append(turned(dp, [brass], (0.0, -0.05, TZ + 0.025), 12))
    parts.append(rod((0.05, -0.05, TZ + 0.19), (0.13, -0.05, TZ + 0.3), 0.012, pal, 0, 6))
    jp = [(0.0, 0.0, 0), (0.06, 0.0, 0), (0.09, 0.08, 0), (0.07, 0.17, 0), (0.04, 0.22, 0), (0.05, 0.25, 0), (0.0, 0.25, 0)]
    parts.append(turned(jp, [copper], (-0.15, -0.1, TZ + 0.025), 12))
    parts.append(turned(jp, [brass], (0.18, -0.02, TZ + 0.025), 12))
    parts.append(turned([(0.0, 0.0, 0), (0.06, 0.0, 0), (0.12, 0.07, 0), (0.11, 0.075, 0), (0.0, 0.02, 0)], [copper], (0.28, -0.17, TZ + 0.025), 14))
    parts.append(turned([(0.0, 0.0, 0), (0.12, 0.0, 0), (0.18, 0.12, 0), (0.15, 0.25, 0), (0.1, 0.3, 0), (0.0, 0.3, 0)], [copper], (-0.35, 0.05, 0.215), 14))
    parts.append(turned([(0.0, 0.0, 0), (0.1, 0.0, 0), (0.14, 0.1, 0), (0.0, 0.1, 0)], [brass], (0.35, 0.05, 0.215), 12))
    # The frame for the lanterns: two posts behind the table and a bar between them.
    for x in (-0.78, 0.78):
        parts.append(box("post", (0.05, 0.05, 2.3), (x, 0.32, 1.15), wood))
    parts.append(box("bar", (1.62, 0.05, 0.05), (0, 0.32, 2.27), wood))
    parts.append(box("arm", (0.05, 0.5, 0.04), (-0.55, 0.08, 2.22), wood))
    parts.append(box("arm", (0.05, 0.5, 0.04), (0.55, 0.08, 2.22), wood))
    parts.append(box("front", (1.2, 0.04, 0.04), (0, -0.15, 2.22), wood))
    # The lanterns hung from the front bar, a big one in the middle.
    for x, sz, cell, drop in ((-0.48, 0.34, 1, 0.12), (-0.24, 0.28, 2, 0.05), (0.0, 0.5, 4, 0.1), (0.25, 0.3, 3, 0.04), (0.48, 0.34, 5, 0.12)):
        parts.append(rod((x, -0.15, 2.2), (x, -0.15, 2.2 - drop), 0.004, pal, 0, 4))
        parts += lantern(x, -0.15, 2.2 - drop, sz, pal, 0, cell)
    # Two smaller ones from the back bar.
    for x, cell in ((-0.36, 3), (0.36, 1)):
        parts.append(rod((x, 0.32, 2.25), (x, 0.3, 2.06), 0.004, pal, 0, 4))
        parts += lantern(x, 0.3, 2.06, 0.24, pal, 0, cell)
    o = join(parts, "cairene_lantern_shop")
    return o


def make_vendor_table():
    """A Downtown street seller's table (فرشة): a folding table with a cloth on it, piles of
    folded T-shirts and jeans, shoe boxes stacked beside, a stand of hanging socks, all under a
    big faded beach umbrella on a pole set in a weighted tyre. 1.2 m table, the umbrella 1.5 m
    across at 2.2 m."""
    wood = pbr("farsha_wood", "weathered_brown_planks", scale=0.6, tint=(0.75, 0.68, 0.6))
    cloth = pbr("farsha_cloth", "terlenka", scale=1.4, tint=(0.75, 0.3, 0.25))
    pal = palette("farsha_goods", [(0.08, 0.08, 0.09), (0.12, 0.22, 0.45), (0.62, 0.6, 0.55), (0.55, 0.1, 0.08),
                                   (0.15, 0.35, 0.22), (0.75, 0.68, 0.35), (0.25, 0.3, 0.42), (0.55, 0.42, 0.3),
                                   (0.8, 0.78, 0.72), (0.65, 0.22, 0.12), (0.4, 0.4, 0.42)])
    parts = []
    TZ = 0.74
    # The table: a top on folding X legs, a cloth hanging over the front.
    parts.append(box("top", (1.2, 0.62, 0.03), (0, 0.02, TZ), wood))
    for x in (-0.5, 0.5):
        parts.append(rod((x, -0.24, 0.0), (x, 0.28, TZ - 0.02), 0.015, pal, 10, 6))
        parts.append(rod((x, 0.28, 0.0), (x, -0.24, TZ - 0.02), 0.015, pal, 10, 6))
    parts.append(box("cloth", (1.24, 0.66, 0.008), (0, 0.02, TZ + 0.019), cloth))
    parts.append(box("hang", (1.24, 0.008, 0.28), (0, -0.31, TZ - 0.12), cloth))
    # Piles of folded clothes, each a few slabs of one colour on top of each other.
    piles = ((-0.45, -0.12, 1, 5), (-0.2, -0.12, 3, 4), (0.05, -0.12, 0, 6), (0.3, -0.12, 4, 4),
             (-0.4, 0.15, 6, 5), (-0.12, 0.15, 2, 3), (0.18, 0.15, 7, 5), (0.43, 0.15, 9, 4))
    for i, (x, y, cell, n) in enumerate(piles):
        for k in range(n):
            parts.append(pbox((0.22, 0.2, 0.035), (x + 0.008 * ((k * 3 + i) % 3 - 1), y + 0.006 * ((k + i) % 3 - 1), TZ + 0.04 + 0.036 * k),
                              pal, cell if k % 2 == 0 else (cell + 1) % 10, 0.04 * ((k + i) % 3 - 1)))
    # Shoe boxes stacked on the ground at the left.
    for k in range(5):
        parts.append(pbox((0.32, 0.2, 0.12), (-0.78 + 0.02 * (k % 2), 0.05, 0.06 + 0.12 * k), pal, (8, 3, 5, 1, 8)[k], 0.05 * (k % 3 - 1)))
    # A stand of hanging socks at the right: a pole with a cross bar and pairs dangling.
    parts.append(rod((0.78, 0.1, 0.0), (0.78, 0.1, 1.55), 0.014, pal, 10, 6))
    parts.append(rod((0.6, 0.1, 1.5), (0.96, 0.1, 1.5), 0.01, pal, 10, 6))
    for k in range(6):
        x = 0.63 + k * 0.065
        parts.append(pbox((0.05, 0.015, 0.26), (x, 0.1, 1.36), pal, (0, 8, 1, 0, 2, 6)[k]))
    base = cyl(0.14, 0.06, (0.78, 0.1, 0.03), verts=10)
    palette_uv(base, pal, 0)
    parts.append(base)
    # The umbrella: a pole from a tyre at the back, the canopy tipped a little forwards.
    PX, PY = -0.05, 0.2
    tyre = turned([(0.12, 0.0, 0), (0.2, 0.02, 0), (0.22, 0.08, 0), (0.2, 0.14, 0), (0.12, 0.16, 0), (0.1, 0.08, 0), (0.12, 0.0, 0)], [], (PX, PY, 0.0), 12)
    palette_uv(tyre, pal, 0)
    parts.append(tyre)
    top = Vector((PX, PY - 0.3, 2.25))
    parts.append(rod((PX, PY, 0.05), tuple(top), 0.018, pal, 2, 6))
    can = turned([(0.0, 0.0, 0), (0.78, -0.3, 0), (0.78, -0.4, 0), (0.74, -0.4, 0), (0.0, -0.06, 0)], [], (0, 0, 0), 12)
    palette_uv(can, pal, 9)
    can.rotation_euler = (math.radians(-10), 0, 0)
    can.location = top + Vector((0, 0, 0.05))
    bpy.ops.object.select_all(action="DESELECT")
    can.select_set(True)
    bpy.context.view_layer.objects.active = can
    bpy.ops.object.transform_apply(location=True, rotation=True)
    parts.append(can)
    o = join(parts, "cairene_vendor_table")
    return o


def make_rakuba():
    """A Khartoum rakuba (راكوبة): a shade of rough wooden poles with forked tops holding a flat
    roof of straw mats over cross poles, against the wall; under it a rope bed (عنقريب) on turned
    legs and a clay water jar on a little stand. 2.2 m wide, 1.5 m deep, 2.2 m high."""
    pole = pbr("rakuba_pole", "old_planks_02", scale=1.2, tint=(0.6, 0.5, 0.4))
    straw = pbr("rakuba_straw", "ThatchedRoof001A", scale=0.7, tint=(0.88, 0.78, 0.6))
    wood = pbr("rakuba_wood", "weathered_brown_planks", scale=0.6, tint=(0.7, 0.55, 0.42))
    pal = palette("rakuba_rope", [(0.55, 0.45, 0.3), (0.42, 0.34, 0.22), (0.66, 0.36, 0.22), (0.4, 0.22, 0.14), (0.3, 0.3, 0.3)])
    parts = []
    W, D, H = 2.2, 1.5, 2.1
    # Four posts, a little crooked, the back two against the wall.
    posts = ((-W / 2 + 0.08, -D / 2 + 0.08, 0.03), (W / 2 - 0.08, -D / 2 + 0.08, -0.04),
             (-W / 2 + 0.08, D / 2 - 0.05, -0.02), (W / 2 - 0.08, D / 2 - 0.05, 0.02))
    for x, y, lean in posts:
        parts.append(wpole((x, y, 0.0), (x + lean, y + lean * 0.5, H), 0.05, pole))
    # Beams across the tops, then the thin cross poles, then the mats.
    for y in (-D / 2 + 0.08, D / 2 - 0.05):
        parts.append(wpole((-W / 2 - 0.05, y, H - 0.02), (W / 2 + 0.05, y, H + 0.01), 0.045, pole))
    for k in range(6):
        x = -W / 2 + 0.15 + k * (W - 0.3) / 5
        parts.append(wpole((x, -D / 2 - 0.08, H + 0.06), (x + 0.03, D / 2 + 0.02, H + 0.06), 0.025, pole))
    for k, (x0, x1, y0, y1) in enumerate(((-W / 2 - 0.1, 0.05, -D / 2 - 0.12, D / 2 + 0.03), (-0.05, W / 2 + 0.1, -D / 2 - 0.08, D / 2 + 0.03))):
        m = box("mat", (x1 - x0, y1 - y0, 0.04), ((x0 + x1) / 2, (y0 + y1) / 2, H + 0.1 + 0.015 * k), straw, 0.01, 0.015 * (1 - 2 * k))
        parts.append(m)
    # The rope bed: a frame of four rails on turned legs, a woven top.
    BX, BY, BZ = -0.25, 0.05, 0.45
    BL, BW = 1.85, 0.85
    for dx in (-BL / 2 + 0.05, BL / 2 - 0.05):
        for dy in (-BW / 2 + 0.05, BW / 2 - 0.05):
            parts.append(turned([(0.03, 0.0, 0), (0.045, 0.12, 0), (0.035, 0.25, 0), (0.05, 0.38, 0), (0.04, BZ + 0.03, 0), (0.0, BZ + 0.03, 0)], [wood], (BX + dx, BY + dy, 0.0), 8))
    for dy in (-BW / 2 + 0.05, BW / 2 - 0.05):
        parts.append(box("rail", (BL, 0.06, 0.07), (BX, BY + dy, BZ), wood))
    for dx in (-BL / 2 + 0.05, BL / 2 - 0.05):
        parts.append(box("rail", (0.06, BW, 0.07), (BX + dx, BY, BZ), wood))
    parts.append(pbox((BL - 0.12, BW - 0.12, 0.02), (BX, BY, BZ + 0.015), pal, 0))
    for k in range(9):
        parts.append(pbox((BL - 0.12, 0.015, 0.025), (BX, BY - BW / 2 + 0.1 + k * (BW - 0.2) / 8, BZ + 0.02), pal, 1))
    # A folded blanket at one end of the bed.
    parts.append(pbox((0.35, 0.6, 0.08), (BX - BL / 2 + 0.3, BY, BZ + 0.07), pal, 2, 0.05))
    # The water jar on its stand by the right post, its lid and cup.
    JX, JY = W / 2 - 0.35, D / 2 - 0.4
    for a in range(3):
        an = math.tau * a / 3
        parts.append(rod((JX + math.cos(an) * 0.18, JY + math.sin(an) * 0.18, 0.0), (JX + math.cos(an) * 0.12, JY + math.sin(an) * 0.12, 0.35), 0.015, pal, 4))
    jar = turned([(0.0, 0.0, 0), (0.1, 0.0, 0), (0.2, 0.08, 0), (0.24, 0.22, 0), (0.2, 0.4, 0), (0.12, 0.5, 0), (0.13, 0.53, 0), (0.0, 0.53, 0)], [], (JX, JY, 0.25), 14)
    palette_uv(jar, pal, 2)
    parts.append(jar)
    cup = turned([(0.0, 0.0, 0), (0.04, 0.0, 0), (0.045, 0.08, 0), (0.0, 0.08, 0)], [], (JX + 0.05, JY, 0.78), 8)
    palette_uv(cup, pal, 4)
    parts.append(cup)
    o = join(parts, "cairene_rakuba")
    return o


def palette_uv_ret(o, pal, cell):
    palette_uv(o, pal, cell)
    return o


# --- Downtown street life (Dec 13): one shared palette, merged by CaireneStyle.street_life -------

# Every street-life prop is painted from this one strip, so the game can merge all of them near
# each other into one mesh with one material (one draw call a 50 m square). The cells, in order:
STREET_COLOURS = [
    (0.018, 0.018, 0.02),   # 0 car black
    (0.78, 0.78, 0.75),     # 1 white paint
    (0.42, 0.43, 0.44),     # 2 grey metal
    (0.035, 0.05, 0.06),    # 3 dark glass
    (0.025, 0.025, 0.025),  # 4 tyre
    (0.55, 0.03, 0.02),     # 5 red lamp
    (0.8, 0.42, 0.04),      # 6 amber lamp
    (0.88, 0.88, 0.82),     # 7 headlamp
    (0.04, 0.16, 0.42),     # 8 microbus stripe blue
    (0.028, 0.12, 0.05),    # 9 bin green
    (0.014, 0.06, 0.025),   # 10 bin green, shade
    (0.015, 0.015, 0.017),  # 11 rubbish bag black
    (0.07, 0.13, 0.32),     # 12 rubbish bag blue
    (0.42, 0.28, 0.14),     # 13 cardboard
    (0.42, 0.56, 0.6),      # 14 plastic bottle
    (0.33, 0.19, 0.08),     # 15 wood
    (0.16, 0.09, 0.045),    # 16 dark wood
    (0.78, 0.3, 0.02),      # 17 oranges
    (0.5, 0.04, 0.02),      # 18 tomatoes
    (0.78, 0.58, 0.07),     # 19 bananas
    (0.1, 0.32, 0.05),      # 20 greens
    (0.48, 0.05, 0.04),     # 21 red plastic crate
    (0.05, 0.14, 0.38),     # 22 blue plastic crate
    (0.48, 0.4, 0.28),      # 23 cloth beige
    (0.05, 0.07, 0.16),     # 24 cloth navy
    (0.42, 0.07, 0.11),     # 25 cloth maroon
    (0.72, 0.7, 0.64),      # 26 cloth white
    (0.46, 0.3, 0.13),      # 27 cane chair
    (0.55, 0.53, 0.5),      # 28 tin table top
    (0.32, 0.1, 0.04),      # 29 tea
    (0.52, 0.37, 0.1),      # 30 brass
    (0.42, 0.03, 0.03),     # 31 scooter red
    (0.05, 0.04, 0.035),    # 32 seat
    (0.28, 0.13, 0.06),     # 33 rust
    (0.6, 0.45, 0.04),      # 34 yellow plastic
    (0.5, 0.12, 0.22),      # 35 pink plastic
    (0.07, 0.3, 0.32),      # 36 teal plastic
    (0.6, 0.6, 0.58),       # 37 plate grey-white
    (0.72, 0.5, 0.03),      # 38 Khartoum taxi yellow
    (0.03, 0.12, 0.34),     # 39 raksha blue
    (0.05, 0.24, 0.1),      # 40 raksha green
    (0.36, 0.26, 0.17),     # 41 dust
]
_STREET_PAL = None


def street_pal():
    """The street-life palette (made once a scene: clear() empties the scene's data)."""
    global _STREET_PAL
    try:
        alive = _STREET_PAL is not None and _STREET_PAL.name in bpy.data.materials
    except ReferenceError:
        alive = False
    if not alive:
        _STREET_PAL = palette("cairene_street", STREET_COLOURS)
    return _STREET_PAL


def sb(size, loc, cell, bevel=0.0, rot_z=0.0, rot=None):
    """A box in one street palette cell, bevelled, turned about Z (or by `rot`, XYZ radians)."""
    o = box("s", size, loc, None, bevel, rot_z)
    if rot is not None:
        o.rotation_euler = rot
        bpy.ops.object.select_all(action="DESELECT")
        o.select_set(True)
        bpy.context.view_layer.objects.active = o
        bpy.ops.object.transform_apply(rotation=True)
    palette_uv(o, street_pal(), cell)
    return o


def sc(r, depth, loc, cell, rot=(0, 0, 0), verts=10, r2=None):
    """A cylinder (a cone when r2 is given) in one street palette cell."""
    if r2 is None:
        o = cyl(r, depth, loc, rot, verts)
    else:
        bpy.ops.mesh.primitive_cone_add(vertices=verts, radius1=r, radius2=r2, depth=depth, location=loc, rotation=rot)
        o = bpy.context.active_object
    palette_uv(o, street_pal(), cell)
    return o


def sblob(r, loc, cell, scale=(1, 1, 1), subdiv=1):
    """A lumpy round thing (a fruit, a rubbish bag): an icosphere, squashed."""
    bpy.ops.mesh.primitive_ico_sphere_add(subdivisions=subdiv, radius=r, location=loc)
    o = bpy.context.active_object
    o.scale = scale
    bpy.ops.object.transform_apply(scale=True)
    for f in o.data.polygons:
        f.use_smooth = True
    palette_uv(o, street_pal(), cell)
    return o


def srod(a, b, r, cell, verts=5):
    return rod(a, b, r, street_pal(), cell, verts)


def car_wheels(xs, half_w, r, width, parts):
    """Four wheels (tyre and a grey hub) at x in `xs`, either side at y = ±half_w."""
    for x in xs:
        for y in (-half_w, half_w):
            parts.append(sc(r, width, (x, y, r), 4, (math.radians(90), 0, 0), 12))
            parts.append(sc(r * 0.55, width + 0.02, (x, y, r), 2, (math.radians(90), 0, 0), 8))


def make_taxi():
    """Cairo's old black-and-white taxi: a small boxy 1970s saloon (no make), painted black with
    white doors and wings, a white box on the roof (no words), chrome bumpers, a plain plate.
    4.1 m long (along X, its nose to +X), 1.62 m wide, 1.45 m high."""
    p = []
    L, W = 4.1, 1.62
    p.append(sb((L, W, 0.58), (0, 0, 0.55), 0, 0.05))
    # The doors and front wings white (a panel either side, proud of the black body).
    for y in (-W / 2 - 0.004, W / 2 + 0.004):
        p.append(sb((2.15, 0.01, 0.42), (0.05, y, 0.6), 1))
        p.append(sb((0.75, 0.01, 0.3), (1.6, y, 0.62), 1))
    # The cabin: glass all round under a black roof, its pillars black.
    p.append(sb((2.05, W - 0.16, 0.44), (-0.15, 0, 1.06), 3, 0.03))
    p.append(sb((1.95, W - 0.14, 0.06), (-0.15, 0, 1.31), 0, 0.02))
    for x in (-1.12, -0.15, 0.82):
        for y in (-(W - 0.16) / 2 - 0.004, (W - 0.16) / 2 + 0.004):
            p.append(sb((0.08, 0.012, 0.44), (x, y, 1.06), 0))
    # The bonnet and boot a little lower than the wings' line, the taxi box on the roof.
    p.append(sb((0.5, 0.2, 0.13), (-0.1, 0, 1.41), 1, 0.01))
    # Bumpers, lamps and plates.
    for x, lamp in ((L / 2 + 0.04, 7), (-L / 2 - 0.04, 5)):
        p.append(sb((0.1, W + 0.04, 0.12), (x, 0, 0.36), 2, 0.02))
        for y in (-0.58, 0.58):
            p.append(sb((0.04, 0.26, 0.14), (x - 0.03 * (1 if x > 0 else -1), y, 0.6), lamp))
        p.append(sb((0.02, 0.42, 0.13), (x + 0.05 * (1 if x > 0 else -1), 0, 0.5), 37))
    p.append(sb((0.03, 0.6, 0.12), (L / 2 + 0.01, 0, 0.66), 2))   # the grille
    car_wheels((1.28, -1.25), W / 2 - 0.08, 0.3, 0.2, p)
    return join(p, "cairene_taxi")


def make_khartoum_taxi():
    """Khartoum's yellow taxi: the same small boxy saloon (no make) all in yellow, its bumpers
    grey, a dusty skirt along the sills, a white box on the roof (no words)."""
    p = []
    L, W = 4.1, 1.62
    p.append(sb((L, W, 0.58), (0, 0, 0.55), 38, 0.05))
    for y in (-W / 2 - 0.004, W / 2 + 0.004):
        p.append(sb((L - 0.3, 0.01, 0.12), (0, y, 0.34), 41))
    p.append(sb((2.05, W - 0.16, 0.44), (-0.15, 0, 1.06), 3, 0.03))
    p.append(sb((1.95, W - 0.14, 0.06), (-0.15, 0, 1.31), 38, 0.02))
    for x in (-1.12, -0.15, 0.82):
        for y in (-(W - 0.16) / 2 - 0.004, (W - 0.16) / 2 + 0.004):
            p.append(sb((0.08, 0.012, 0.44), (x, y, 1.06), 38))
    p.append(sb((0.5, 0.2, 0.13), (-0.1, 0, 1.41), 1, 0.01))
    for x, lamp in ((L / 2 + 0.04, 7), (-L / 2 - 0.04, 5)):
        p.append(sb((0.1, W + 0.04, 0.12), (x, 0, 0.36), 2, 0.02))
        for y in (-0.58, 0.58):
            p.append(sb((0.04, 0.26, 0.14), (x - 0.03 * (1 if x > 0 else -1), y, 0.6), lamp))
        p.append(sb((0.02, 0.42, 0.13), (x + 0.05 * (1 if x > 0 else -1), 0, 0.5), 37))
    p.append(sb((0.03, 0.6, 0.12), (L / 2 + 0.01, 0, 0.66), 2))
    car_wheels((1.28, -1.25), W / 2 - 0.08, 0.3, 0.2, p)
    return join(p, "cairene_khartoum_taxi")


def make_raksha():
    """Khartoum's raksha (a three-wheeled motor rickshaw, no make): one wheel in front, two behind,
    a rounded blue body with a green band, open sides, a black canvas roof on thin posts, a bench
    for two at the back and a handlebar in front. 2.65 m long, 1.3 m wide, 1.75 m high."""
    p = []
    # The floor pan and the body: a nose over the front wheel, the cabin's lower sides, the back.
    p.append(sb((2.2, 1.24, 0.12), (-0.15, 0, 0.36), 39, 0.03))
    p.append(sb((0.5, 0.9, 0.62), (0.98, 0, 0.66), 39, 0.12))
    p.append(sb((0.12, 1.24, 0.12), (0.72, 0, 0.98), 40, 0.02))
    for y in (-0.6, 0.6):
        p.append(sb((1.1, 0.06, 0.34), (-0.55, y, 0.6), 39, 0.02))
        p.append(sb((1.1, 0.065, 0.08), (-0.55, y, 0.66), 40))
    p.append(sb((0.36, 1.24, 0.62), (-1.1, 0, 0.66), 39, 0.06))
    # The windscreen, the handlebar, the driver's seat and the bench behind.
    p.append(sb((0.05, 1.0, 0.52), (0.84, 0, 1.28), 3, 0.0, 0.0, (0, math.radians(-14), 0)))
    p.append(srod((0.62, -0.32, 1.02), (0.62, 0.32, 1.02), 0.02, 0))
    p.append(sb((0.36, 0.4, 0.14), (0.3, 0, 0.82), 32, 0.03))
    p.append(sb((0.44, 1.1, 0.16), (-0.62, 0, 0.86), 32, 0.04))
    p.append(sb((0.12, 1.1, 0.46), (-0.86, 0, 1.12), 32, 0.03))
    # The roof: a black canvas top on four thin posts, its edge rolled.
    for x in (0.78, -1.2):
        for y in (-0.6, 0.6):
            p.append(srod((x, y, 0.62 if x < 0 else 0.92), (x, y, 1.66), 0.018, 2))
    p.append(sb((2.1, 1.32, 0.08), (-0.2, 0, 1.7), 0, 0.03))
    p.append(sb((2.1, 1.34, 0.03), (-0.2, 0, 1.64), 40))
    # The lamps: one in the nose, two small at the back.
    p.append(sb((0.04, 0.2, 0.14), (1.24, 0, 0.8), 7))
    for y in (-0.5, 0.5):
        p.append(sb((0.03, 0.12, 0.08), (-1.29, y, 0.72), 5))
    p.append(sb((0.02, 0.34, 0.12), (-1.29, 0, 0.5), 37))
    # The wheels: one in front, two behind.
    p.append(sc(0.21, 0.12, (1.0, 0, 0.21), 4, (math.radians(90), 0, 0), 12))
    p.append(sc(0.12, 0.14, (1.0, 0, 0.21), 2, (math.radians(90), 0, 0), 8))
    for y in (-0.55, 0.55):
        p.append(sc(0.21, 0.13, (-0.85, y, 0.21), 4, (math.radians(90), 0, 0), 12))
        p.append(sc(0.12, 0.15, (-0.85, y, 0.21), 2, (math.radians(90), 0, 0), 8))
    return join(p, "cairene_raksha")


def make_amjad():
    """Khartoum's amjad (a small white van taxi, no make): a short bonnet, a tall cabin with
    windows down both sides, a dusty band along the bottom, a sliding door. 4.3 m long, 1.7 m
    wide, 1.92 m high."""
    p = []
    L, W = 4.3, 1.7
    p.append(sb((L - 0.6, W, 1.5), (-0.3, 0, 1.02), 1, 0.1))
    p.append(sb((0.62, W - 0.04, 0.62), (L / 2 - 0.31, 0, 0.62), 1, 0.08))
    p.append(sb((0.06, W - 0.18, 0.56), (L / 2 - 0.62, 0, 1.32), 3, 0.0, 0.0, (0, math.radians(-24), 0)))
    for y in (-W / 2 - 0.004, W / 2 + 0.004):
        p.append(sb((2.9, 0.012, 0.46), (-0.5, y, 1.4), 3))
        p.append(sb((L - 0.4, 0.012, 0.16), (0, y, 0.42), 41))
        p.append(sb((L - 0.7, 0.012, 0.05), (-0.25, y, 1.08), 8))
        p.append(sb((0.8, 0.012, 0.012), (0.1, y, 0.82), 2))
    p.append(sb((0.012, W - 0.3, 0.46), (-L / 2 + 0.29, 0, 1.4), 3))
    for x, lamp in ((L / 2 + 0.03, 7), (-L / 2 + 0.26, 5)):
        p.append(sb((0.1, W + 0.04, 0.14), (x, 0, 0.36), 2, 0.02))
        for y in (-0.64, 0.64):
            p.append(sb((0.04, 0.22, 0.14), (x - 0.03 * (1 if x > 0 else -1), y, 0.66 if x > 0 else 0.9), lamp))
        p.append(sb((0.02, 0.4, 0.12), (x + 0.05 * (1 if x > 0 else -1), 0, 0.52), 37))
    car_wheels((1.4, -1.2), W / 2 - 0.1, 0.3, 0.2, p)
    return join(p, "cairene_amjad")


def make_microbus():
    """Cairo's white microbus (no make): a tall box van with a sliding side door, a blue stripe
    along it, tinted windows all round and a roof rack with bags tied on. 4.7 m long, 1.75 m
    wide, 2.15 m high with the load."""
    p = []
    L, W = 4.7, 1.75
    p.append(sb((L, W, 1.6), (0, 0, 1.06), 1, 0.08))
    # The windscreen leaning back over the short nose, the windows along both sides and the back.
    p.append(sb((0.06, W - 0.16, 0.6), (L / 2 - 0.05, 0, 1.45), 3, 0.0, 0.0, (0, math.radians(-12), 0)))
    for y in (-W / 2 - 0.004, W / 2 + 0.004):
        p.append(sb((3.6, 0.012, 0.5), (-0.35, y, 1.5), 3))
        p.append(sb((L - 0.2, 0.012, 0.1), (0, y, 1.0), 8))
        p.append(sb((0.9, 0.012, 0.012), (-0.1, y, 0.72), 0))   # the sliding door's rail
    p.append(sb((0.012, W - 0.3, 0.5), (-L / 2 - 0.004, 0, 1.5), 3))
    for x, lamp in ((L / 2 + 0.04, 7), (-L / 2 - 0.04, 5)):
        p.append(sb((0.1, W + 0.04, 0.16), (x, 0, 0.42), 2, 0.02))
        for y in (-0.66, 0.66):
            p.append(sb((0.04, 0.24, 0.16), (x - 0.03 * (1 if x > 0 else -1), y, 0.72), lamp))
        p.append(sb((0.02, 0.42, 0.13), (x + 0.05 * (1 if x > 0 else -1), 0, 0.56), 37))
    # The roof rack, and two bags and a box on it.
    for y in (-0.7, 0.7):
        p.append(srod((-1.9, y, 1.92), (1.4, y, 1.92), 0.015, 2))
    for x in (-1.6, -0.6, 0.4, 1.3):
        p.append(srod((x, -0.7, 1.92), (x, 0.7, 1.92), 0.012, 2))
    p.append(sblob(0.32, (-1.1, 0.1, 2.02), 12, (1.3, 1.0, 0.55)))
    p.append(sb((0.6, 0.5, 0.3), (0.2, -0.15, 2.07), 13, 0.01, 0.2))
    p.append(sblob(0.28, (0.9, 0.3, 2.0), 23, (1.2, 0.9, 0.5)))
    car_wheels((1.55, -1.5), W / 2 - 0.1, 0.32, 0.22, p)
    return join(p, "cairene_microbus")


def make_scooter():
    """A red delivery scooter on its stand: two small wheels, a step-through body, a black seat, a
    box on the back. 1.8 m long, 0.65 m wide, 1.15 m high."""
    p = []
    for x in (0.62, -0.6):
        p.append(sc(0.24, 0.11, (x, 0, 0.24), 4, (math.radians(90), 0, 0), 12))
        p.append(sc(0.13, 0.13, (x, 0, 0.24), 2, (math.radians(90), 0, 0), 8))
    p.append(sb((0.9, 0.34, 0.32), (-0.25, 0, 0.55), 31, 0.06))
    p.append(sb((0.36, 0.3, 0.1), (0.2, 0, 0.36), 31, 0.02))
    p.append(sb((0.62, 0.3, 0.1), (-0.3, 0, 0.77), 32, 0.03))
    p.append(sb((0.16, 0.4, 0.62), (0.52, 0, 0.66), 31, 0.04, 0, (0, math.radians(-14), 0)))
    p.append(srod((0.62, 0, 0.24), (0.55, 0, 0.98), 0.025, 2))
    p.append(srod((0.55, -0.3, 1.0), (0.55, 0.3, 1.0), 0.018, 0))
    p.append(sb((0.08, 0.14, 0.1), (0.64, 0, 0.92), 7))
    p.append(sb((0.42, 0.42, 0.36), (-0.78, 0, 0.98), 1, 0.03))
    return join(p, "cairene_scooter")


def make_bin():
    """The district's big green steel rubbish container on wheels, its lid half open, bags heaped on
    it and round it. 1.5 m wide, 1.15 m deep, 1.4 m high."""
    p = []
    p.append(sb((1.3, 0.95, 0.95), (0, 0, 0.66), 9, 0.03))
    p.append(sb((1.36, 1.0, 0.06), (0, 0, 1.15), 10, 0.01))
    for x in (-0.55, 0.55):
        for y in (-0.38, 0.38):
            p.append(sc(0.08, 0.06, (x, y, 0.09), 4, (math.radians(90), 0, 0), 8))
    lid = sb((1.32, 1.0, 0.04), (0, 0.22, 1.35), 10, 0.0, 0.0, (math.radians(-38), 0, 0))
    p.append(lid)
    # The bags it will not take: on top under the lid, and spilt on the ground in front.
    p.append(sblob(0.3, (-0.25, -0.1, 1.28), 11, (1.2, 1.0, 0.7)))
    p.append(sblob(0.26, (0.28, -0.2, 1.24), 12, (1.0, 1.1, 0.75)))
    for x, y, r, cell in ((-0.55, -0.62, 0.27, 11), (-0.05, -0.68, 0.24, 11), (0.45, -0.62, 0.26, 12), (0.7, -0.3, 0.22, 11)):
        p.append(sblob(r, (x, y, r * 0.7), cell, (1.15, 1.0, 0.8)))
    p.append(sb((0.4, 0.3, 0.22), (0.15, -0.45, 0.11), 13, 0.0, 0.5))
    return join(p, "cairene_bin")


def make_trash():
    """A heap of rubbish against a wall: black and blue bags, flattened and torn boxes, plastic
    bottles. 1.6 m wide, 1.0 m deep, about 0.6 m high. Nothing in it is solid."""
    p = []
    for x, y, r, cell in ((-0.5, 0.15, 0.3, 11), (0.05, 0.2, 0.34, 11), (0.5, 0.1, 0.28, 12), (-0.2, -0.2, 0.25, 11),
                          (0.3, -0.25, 0.22, 11), (0.68, -0.25, 0.18, 12)):
        p.append(sblob(r, (x, y, r * 0.65), cell, (1.15, 1.0, 0.78)))
    p.append(sb((0.55, 0.4, 0.02), (-0.45, -0.32, 0.03), 13, 0.0, 0.4))
    p.append(sb((0.36, 0.28, 0.24), (0.7, 0.25, 0.14), 13, 0.0, -0.3))
    for x, y, a in ((-0.1, -0.42, 0.3), (0.15, -0.46, 1.6), (-0.65, -0.15, 2.4)):
        p.append(sc(0.04, 0.26, (x, y, 0.04), 14, (math.radians(90), 0, a), 6))
    return join(p, "cairene_trash")


def crate(x, y, z, cell, fruit, p, w=0.5, d=0.34):
    """A crate of fruit: its sides, a bed of the fruit's colour, and a few fruits on top."""
    p.append(sb((w, d, 0.2), (x, y, z + 0.1), cell, 0.01))
    p.append(sb((w - 0.04, d - 0.04, 0.02), (x, y, z + 0.2), fruit))
    for k in range(5):
        fx = x - w * 0.3 + (k % 3) * w * 0.3
        fy = y - d * 0.18 + (k // 3) * d * 0.36
        p.append(sblob(0.055, (fx, fy, z + 0.24), fruit, (1, 1, 0.9), 0))


def make_fruit_stand():
    """A greengrocer's stand out on the pavement: three wooden steps of crates of oranges,
    tomatoes, bananas and greens, under a bare bulb on a stick. 1.6 m wide, 0.95 m deep."""
    p = []
    for k, (h, y) in enumerate(((0.35, -0.22), (0.62, 0.05), (0.88, 0.3))):
        p.append(sb((1.6, 0.3, 0.04), (0, y, h), 15, 0.005))
        for x in (-0.76, 0.76):
            p.append(sb((0.05, 0.05, h), (x, y, h / 2), 16))
        cells = ((21, 17), (15, 18), (22, 19), (15, 20), (21, 18), (22, 17))
        for j in range(3):
            c, f = cells[(k * 3 + j) % len(cells)]
            crate(-0.52 + j * 0.52, y, h + 0.02, c, f, p, 0.48, 0.28)
    p.append(srod((0.78, 0.3, 0.0), (0.78, 0.3, 1.9), 0.015, 16))
    p.append(srod((0.78, 0.3, 1.9), (0.3, 0.05, 1.9), 0.01, 16))
    p.append(sblob(0.04, (0.3, 0.05, 1.84), 7, (1, 1, 1.2), 1))
    return join(p, "cairene_fruit_stand")


def make_clothes_rack():
    """A clothes shop's rail out on the pavement: two steel posts and a bar, shirts, trousers and
    galabeyas on hangers, a stool. 1.6 m wide, 0.6 m deep, 1.8 m high."""
    p = []
    for x in (-0.78, 0.78):
        p.append(srod((x, 0, 0.0), (x, 0, 1.75), 0.016, 2))
        p.append(srod((x, -0.28, 0.01), (x, 0.28, 0.01), 0.016, 2))
    p.append(srod((-0.8, 0, 1.75), (0.8, 0, 1.75), 0.014, 2))
    cells = (23, 24, 25, 26, 24, 12, 23, 25, 26, 20, 24)
    for k, cell in enumerate(cells):
        x = -0.68 + k * 0.136
        long = k % 3 == 1
        h = 1.25 if long else 0.7
        p.append(sb((0.05, 0.46, h), (x, 0, 1.72 - h / 2), cell, 0.01, 0.0))
    p.append(sb((0.3, 0.3, 0.42), (0.55, -0.45, 0.21), 34, 0.02))
    return join(p, "cairene_clothes_rack")


def make_plastics():
    """A household shop's plastics out front: stacks of coloured buckets and basins, jerrycans,
    brooms leaning on the wall. 1.3 m wide, 0.65 m deep."""
    p = []
    cells = (35, 22, 34, 36, 21)
    for k in range(4):
        x = -0.48 + k * 0.32
        for j in range(3 + k % 2):
            p.append(sc(0.14, 0.24, (x, -0.05, 0.12 + j * 0.1), cells[(k + j) % 5], (0, 0, 0), 10, 0.11))
    for k in range(2):
        p.append(sc(0.27, 0.1, (-0.3 + k * 0.6, -0.2, 0.05 + 0.0), cells[(k + 2) % 5], (0, 0, 0), 12, 0.22))
    p.append(sb((0.26, 0.14, 0.36), (0.5, 0.18, 0.18), 34, 0.03))
    for k in range(3):
        a = (-0.55 + k * 0.08, 0.26, 0.0)
        b = (-0.5 + k * 0.1, 0.3, 1.25)
        p.append(srod(a, b, 0.012, 15))
        p.append(sb((0.22, 0.05, 0.12), (a[0], 0.26, 0.06), cells[k], 0.0))
    return join(p, "cairene_plastics")


def chair(x, y, a, p):
    """A street café's cane chair: seat, four legs, a back of three slats."""
    ca, sa = math.cos(a), math.sin(a)

    def at(u, v, z):
        return (x + u * ca - v * sa, y + u * sa + v * ca, z)
    p.append(sb((0.4, 0.4, 0.04), at(0, 0, 0.44), 27, 0.0, a))
    for u in (-0.17, 0.17):
        for v in (-0.17, 0.17):
            p.append(srod(at(u, v, 0.0), at(u, v, 0.44), 0.014, 16))
    for u in (-0.17, 0.0, 0.17):
        p.append(srod(at(u, 0.18, 0.44), at(u * 0.95, 0.22, 0.88), 0.012, 27))
    p.append(srod(at(-0.19, 0.22, 0.88), at(0.19, 0.22, 0.88), 0.014, 16))


def make_cafe():
    """An ahwa's tables out on the pavement: two small tin-topped tables, five cane chairs, tea
    glasses and a backgammon board, a water pipe. 2.6 m wide, 1.4 m deep. Nothing in it is solid."""
    p = []
    for tx in (-0.65, 0.65):
        p.append(sb((0.55, 0.55, 0.03), (tx, -0.05, 0.62), 28, 0.005))
        for u in (-0.23, 0.23):
            for v in (-0.23, 0.23):
                p.append(srod((tx + u, -0.05 + v, 0.0), (tx + u, -0.05 + v, 0.62), 0.013, 33))
        for k in range(3):
            p.append(sc(0.025, 0.08, (tx - 0.1 + k * 0.1, -0.1 + (k % 2) * 0.12, 0.68), 29, (0, 0, 0), 6))
    p.append(sb((0.36, 0.22, 0.03), (0.65, 0.05, 0.65), 16))
    for x, y, a in ((-1.05, -0.1, math.radians(90)), (-0.65, 0.4, math.radians(180)), (-0.25, -0.5, math.radians(-15)),
                    (0.65, 0.42, math.radians(170)), (1.08, -0.15, math.radians(-95))):
        chair(x, y, a, p)
    # The water pipe beside the second table: a glass base, a brass stem and bowl, the hose.
    p.append(sblob(0.11, (1.0, 0.45, 0.12), 3, (1, 1, 1.1), 1))
    p.append(srod((1.0, 0.45, 0.2), (1.0, 0.45, 0.68), 0.016, 30))
    p.append(sc(0.06, 0.07, (1.0, 0.45, 0.72), 30, (0, 0, 0), 8, 0.04))
    p.append(srod((1.0, 0.45, 0.45), (0.8, 0.2, 0.55), 0.01, 32))
    return join(p, "cairene_cafe")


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
         ("cairene_zeer_stand", make_zeer_stand), ("cairene_tea_stall", make_tea_stall),
         ("cairene_lantern_shop", make_lantern_shop), ("cairene_vendor_table", make_vendor_table),
         ("cairene_rakuba", make_rakuba),
         ("cairene_taxi", make_taxi), ("cairene_microbus", make_microbus), ("cairene_scooter", make_scooter),
         ("cairene_bin", make_bin), ("cairene_trash", make_trash), ("cairene_fruit_stand", make_fruit_stand),
         ("cairene_clothes_rack", make_clothes_rack), ("cairene_plastics", make_plastics), ("cairene_cafe", make_cafe),
         ("cairene_khartoum_taxi", make_khartoum_taxi), ("cairene_raksha", make_raksha), ("cairene_amjad", make_amjad))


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
