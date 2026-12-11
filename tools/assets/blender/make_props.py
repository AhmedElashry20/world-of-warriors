"""Builds World of Warriors' own props in Blender and exports them as glTF for Godot, with a preview
render of each.

    blender -b --python tools/assets/blender/make_props.py -- [--no-render] [--samples 48]

Every prop is made here from code, so it is ours (no third-party mesh) and can be rebuilt; its
materials use the CC0 photo-scanned texture sets already in assets/textures (credited in
CREDITS.md). Each goes to assets/models/<id>/<id>.gltf (+ .bin and its textures), and a preview
to docs/renders/<id>.png. Units are metres, Y up after export (Blender's Z up is converted).

Props:
  sandbag_wall_01   a curved fighting position of three courses of hessian sandbags (war mode cover)
  najdi_gate_01     a Najdi mud-wall section with a timber double door and stepped crenellations
  souq_stall_01     a souq stall: palm-wood frame, hessian awning, crates of produce
"""
import math
import json
import os
import random
import sys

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


def plain(name, colour, rough=0.8):
    m = bpy.data.materials.new(name)
    m.use_nodes = True
    b = m.node_tree.nodes["Principled BSDF"]
    b.inputs["Base Color"].default_value = (*colour, 1.0)
    b.inputs["Roughness"].default_value = rough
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


def make_souq_stall():
    rng = random.Random(3)
    wood = pbr("stall_wood", "weathered_brown_planks", scale=0.45, tint=(0.72, 0.6, 0.48))
    cloth = pbr("awning", "hessian_230", tint=(0.75, 0.42, 0.28))
    parts = []
    W, D, H = 2.6, 1.6, 2.4
    for x in (-W / 2, W / 2):
        for y in (-D / 2, D / 2):
            parts.append(box("post", (0.09, 0.09, H), (x, y, H / 2), wood, 0.01))
    parts.append(box("counter", (W, 0.7, 0.06), (0, -D / 2 + 0.35, 0.9), wood, 0.01))
    parts.append(box("counter_front", (W, 0.04, 0.9), (0, -D / 2, 0.45), wood, 0.005))
    frame = join(parts, "stall_frame")
    # The awning: a sloped sheet with a sag, its front edge scalloped.
    bpy.ops.mesh.primitive_grid_add(x_subdivisions=24, y_subdivisions=10, size=1, location=(0, 0, 0))
    aw = bpy.context.active_object
    aw.scale = (W + 0.5, D + 0.8, 1)
    bpy.ops.object.transform_apply(scale=True)
    for v in aw.data.vertices:
        x, y = v.co.x, v.co.y
        sag = 0.08 * math.cos(x / (W + 0.5) * math.pi) * math.cos(y / (D + 0.8) * math.pi)
        v.co.z = H + 0.15 + (y / (D + 0.8)) * 0.6 - sag
        if y < -(D + 0.8) / 2 + 0.01:
            v.co.z -= 0.06 * abs(math.sin(x * 6.0))
    sol = aw.modifiers.new("thick", "SOLIDIFY")
    sol.thickness = 0.01
    bpy.ops.object.modifier_apply(modifier="thick")
    cube_uv(aw, 0.8)
    aw.data.materials.append(cloth)
    aw.name = "stall_awning"
    # Crates of produce on the counter: oranges and dates, simple spheres in the crates.
    crate_wood = pbr("crate_wood", "old_planks_02", scale=0.6, tint=(0.78, 0.68, 0.55))
    fruit = [plain("orange", (0.85, 0.38, 0.05), 0.45), plain("dates", (0.25, 0.1, 0.04), 0.35),
             plain("lemon", (0.85, 0.75, 0.15), 0.45)]
    crates = []
    for i, x in enumerate((-0.85, 0.0, 0.85)):
        crates.append(box(f"crate{i}", (0.6, 0.45, 0.18), (x, -D / 2 + 0.35, 1.02), crate_wood, 0.005))
        # A heaped mound of fruit, piled higher in the middle, spilling to the crate's rim.
        rad = 0.045 if i != 1 else 0.022
        for k in range(60 if i != 1 else 140):
            dx, dy = rng.uniform(-0.27, 0.27), rng.uniform(-0.19, 0.19)
            mound = 0.09 * max(0.0, 1.0 - (dx / 0.3) ** 2 - (dy / 0.22) ** 2)
            bpy.ops.mesh.primitive_uv_sphere_add(segments=10, ring_count=6, radius=rad,
                                                 location=(x + dx, -D / 2 + 0.35 + dy, 1.11 + rad * 0.6 + mound * rng.uniform(0.5, 1.0)))
            s = bpy.context.active_object
            if i == 1:
                s.scale = (1.0, 1.0, 1.6)
                s.rotation_euler = (rng.uniform(0, 3), rng.uniform(0, 3), 0)
            bpy.ops.object.transform_apply(rotation=True, scale=True)
            s.data.materials.append(fruit[i])
            crates.append(s)
    goods = join(crates, "stall_goods")
    thin(goods, 0.35)
    return join([frame, aw, goods], "souq_stall_01")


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
                              export_apply=True, export_image_format="JPEG")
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
    for pid, make in (("sandbag_wall_01", make_sandbag_wall), ("najdi_gate_01", make_najdi_gate),
                      ("souq_stall_01", make_souq_stall)):
        clear()
        o = make()
        ground_to_zero(o)
        stats[pid] = export(o, pid)
        if RENDER:
            render(o, pid)
    print("done", stats)


main()
