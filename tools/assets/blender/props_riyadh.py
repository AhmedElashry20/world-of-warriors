"""Builds the props that dress Riyadh's grown blocks (the city round the real district, made by
tools/maps/riyadh_grow.py) in Blender and exports them as glTF for Godot, with a preview render of
each.

    blender -b --python tools/assets/blender/props_riyadh.py -- [--no-render] [--samples 48] [--only id,id]

Thousands of each stand on the roofs and walls (scenes/maps/styles/riyadh_city.gd draws them as
instances), so each is a few hundred triangles in one palette material (one draw call). Made here
from code, so they are ours. The scene helpers are copied from make_props.py (left alone).
Each goes to assets/models/<id>/<id>.gltf (+ .bin and its palette strip), a preview to
docs/renders/<id>.png. Units are metres, Y up after export (Blender's Z up is converted): what
faces Blender's -Y faces +Z in Godot.

Props:
  riyadh_roof_tank_01   a white plastic water tank with a blue lid on a steel stand, for flat roofs
  riyadh_roof_tank_02   the same, a squat blue fibreglass tank
  riyadh_dish_01        a satellite dish on a crossed-foot mast (all of them face south-west, at
                        the satellites, as on every roof in the city)
  riyadh_window_ac_01   a window air conditioner on two brackets, its back on the wall at Z = 0
  riyadh_villa_wall_01  2 m of a villa's boundary wall in cream plaster: plinth, wall, coping, its
                        middle at the origin along X (laid end to end round a villa)
  riyadh_villa_gate_01  a villa's steel double gate between two plastered pillars, 3.2 m clear,
                        its middle at the origin along X
"""
import math
import json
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


# --- Scene helpers (copied from make_props.py) -----------------------------------------------------

def clear():
    bpy.ops.wm.read_factory_settings(use_empty=True)


TINTS = {}


def pbr(name, tex_set, scale=1.0, tint=None, res="1k"):
    """A Principled material from a texture set's colour picture, its UVs scaled."""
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
        nt.links.new(d.outputs["Color"], bsdf.inputs["Base Color"])
    # (No roughness picture: Blender would export it as a new texture file for the phone to carry.)
    bsdf.inputs["Roughness"].default_value = 0.9
    return m


def box(name, size, loc, mat=None, rot=(0.0, 0.0, 0.0)):
    bpy.ops.mesh.primitive_cube_add(size=1, location=loc)
    o = bpy.context.active_object
    o.name = name
    o.scale = size
    o.rotation_euler = rot
    bpy.ops.object.transform_apply(location=False, rotation=True, scale=True)
    if mat:
        o.data.materials.append(mat)
    return o


def cube_uv(o, size=1.0):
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
    """One material for many small plain-coloured parts: a strip of colour cells (16 px each)."""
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
    return o


def ring_of(name, profile, seg=16):
    """A ring swept from a 2D profile [(radius, z), ...] round the Z axis (no UVs: palette_uv)."""
    bm = bmesh.new()
    rows = []
    for i in range(seg):
        a = math.tau * i / seg
        rows.append([bm.verts.new((math.cos(a) * r, math.sin(a) * r, z)) for r, z in profile])
    for i in range(seg):
        j = (i + 1) % seg
        for k in range(len(profile) - 1):
            bm.faces.new((rows[i][k], rows[j][k], rows[j][k + 1], rows[i][k + 1]))
    bmesh.ops.remove_doubles(bm, verts=bm.verts, dist=1e-5)
    bm.normal_update()
    me = bpy.data.meshes.new(name)
    bm.to_mesh(me)
    bm.free()
    o = bpy.data.objects.new(name, me)
    bpy.context.collection.objects.link(o)
    return o


def rod(name, a, b, r, seg=6):
    """A thin cylinder from point a to point b."""
    a, b = Vector(a), Vector(b)
    bpy.ops.mesh.primitive_cylinder_add(vertices=seg, radius=r, depth=(b - a).length, location=(a + b) / 2)
    o = bpy.context.active_object
    o.name = name
    o.rotation_euler = (b - a).to_track_quat("Z", "Y").to_euler()
    bpy.ops.object.transform_apply(location=False, rotation=True, scale=True)
    return o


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
    # A plastered roof underfoot (with a wall behind, for the air conditioner).
    bpy.ops.mesh.primitive_plane_add(size=40, location=(0, 0, 0))
    g = bpy.context.active_object
    cube_uv(g, 2.0)
    g.data.materials.append(pbr("roof", "grey_plaster_03"))
    if o.get("on_wall"):
        w = box("wall", (6, 0.3, 4), (0, 0.15, 1.2))
        cube_uv(w, 2.0)
        w.data.materials.append(pbr("wall", "grey_plaster_03"))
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
    target = Vector((0, 0, o.location.z + dims.z * 0.45))
    cam.rotation_euler = (target - cam.location).to_track_quat("-Z", "Y").to_euler()
    scn.camera = cam
    os.makedirs(RENDERS, exist_ok=True)
    scn.render.filepath = os.path.join(RENDERS, f"{pid}.png")
    bpy.ops.render.render(write_still=True)
    print(f"{pid}: rendered")


# --- Props --------------------------------------------------------------------------------------

def stand(pal, steel, size, high):
    """A welded angle-iron stand: four legs, a frame round the top, a deck of slats."""
    parts = []
    s = size / 2 - 0.03
    for x in (-s, s):
        for y in (-s, s):
            parts.append(box("leg", (0.05, 0.05, high), (x, y, high / 2)))
    for y in (-s, s):
        parts.append(box("rail", (size, 0.05, 0.05), (0, y, high - 0.025)))
    for x in (-s, s):
        parts.append(box("rail", (0.05, size, 0.05), (x, 0, high - 0.025)))
    for k in range(4):
        parts.append(box("slat", (size - 0.06, 0.12, 0.03), (0, -s + 0.15 + k * (2 * s - 0.3) / 3, high + 0.015)))
    # (Low cross-braces between the legs.)
    parts.append(box("brace", (size, 0.04, 0.04), (0, -s, high * 0.35)))
    parts.append(box("brace", (size, 0.04, 0.04), (0, s, high * 0.35)))
    for p in parts:
        palette_uv(p, pal, steel)
    return parts


def make_roof_tank(variant=0):
    # White plastic with a blue lid, or blue fibreglass all over; a galvanised stand.
    if variant == 0:
        pal = palette("riyadh_tank_pal", [(0.82, 0.82, 0.8), (0.05, 0.16, 0.42), (0.35, 0.36, 0.36), (0.6, 0.6, 0.58)])
        r, z0, tall = 0.62, 0.62, 1.35
    else:
        pal = palette("riyadh_tank_pal2", [(0.12, 0.3, 0.62), (0.08, 0.2, 0.45), (0.35, 0.36, 0.36), (0.6, 0.6, 0.58)])
        r, z0, tall = 0.8, 0.5, 1.0
    parts = stand(pal, 2, r * 2 + 0.1, z0)
    # The body: a cylinder with two moulded ribs and a rounded shoulder.
    prof = [(r - 0.04, z0 + 0.03), (r, z0 + 0.08)]
    for f in (0.33, 0.66):
        z = z0 + tall * f
        prof += [(r, z - 0.05), (r + 0.025, z - 0.03), (r + 0.025, z + 0.03), (r, z + 0.05)]
    prof += [(r, z0 + tall), (r * 0.82, z0 + tall + 0.14), (0.24, z0 + tall + 0.2), (0.0, z0 + tall + 0.21)]
    body = palette_uv(ring_of("tank", [(0.0, z0 + 0.03)] + prof, seg=16), pal, 0)
    lid = palette_uv(ring_of("lid", [(0.0, z0 + tall + 0.32), (0.23, z0 + tall + 0.3), (0.25, z0 + tall + 0.22),
                                      (0.23, z0 + tall + 0.19)], seg=12), pal, 1)
    # The pipes: down from the bottom to the roof and out to the edge, a float valve's elbow on top.
    pipe = palette_uv(rod("pipe", (r * 0.6, -r * 0.3, z0 + 0.1), (r * 0.6, -r * 0.3, 0.02), 0.025), pal, 3)
    run = palette_uv(rod("pipe", (r * 0.6, -r * 0.3, 0.04), (r + 0.6, -r * 0.3, 0.04), 0.025), pal, 3)
    inlet = palette_uv(rod("inlet", (-r * 0.4, r * 0.55, z0 + tall + 0.05), (-r * 0.4, r * 0.55, z0 + tall + 0.25), 0.02), pal, 3)
    return join(parts + [body, lid, pipe, run, inlet], "riyadh_roof_tank")


def make_dish():
    pal = palette("riyadh_dish_pal", [(0.78, 0.78, 0.76), (0.25, 0.25, 0.26), (0.12, 0.12, 0.12)])
    parts = []
    # A crossed foot weighted on the roof and a mast.
    parts.append(palette_uv(box("foot", (1.0, 0.08, 0.06), (0, 0, 0.03)), pal, 1))
    parts.append(palette_uv(box("foot", (0.08, 1.0, 0.06), (0, 0, 0.03)), pal, 1))
    parts.append(palette_uv(rod("mast", (0, 0, 0.0), (0, 0, 1.05), 0.03), pal, 1))
    # The dish: a shallow paraboloid, faced along -Y and up 35 degrees (Godot's +Z, turned in code).
    rad, f = 0.42, 0.32
    prof = [(r, r * r / (4 * f)) for r in (0.0, 0.12, 0.24, 0.34, rad)] + [(rad + 0.015, rad * rad / (4 * f) - 0.01)]
    dish = palette_uv(ring_of("dish", prof, seg=16), pal, 0)
    arm = palette_uv(rod("arm", (0, 0, -0.02), (0, -0.05, f), 0.012), pal, 1)
    lnb = palette_uv(box("lnb", (0.05, 0.05, 0.11), (0, -0.05, f + 0.04)), pal, 2)
    head = join([dish, arm, lnb], "head")
    head.rotation_euler = (math.radians(90 - 35), 0, 0)
    head.location = (0, -0.06, 1.0)
    bpy.ops.object.select_all(action="DESELECT")
    head.select_set(True)
    bpy.context.view_layer.objects.active = head
    bpy.ops.object.transform_apply(location=True, rotation=True, scale=True)
    o = join(parts + [head], "riyadh_dish")
    # Its sides drawn both ways (a dish seen from behind).
    for m in o.data.materials:
        m.use_backface_culling = False
    return o


def make_window_ac():
    # Off-white casing, a dark grille, galvanised brackets; the back flat on the wall (Y = 0).
    pal = palette("riyadh_ac_pal", [(0.74, 0.72, 0.66), (0.18, 0.18, 0.18), (0.45, 0.45, 0.44), (0.36, 0.3, 0.24)])
    w, d, h, z0 = 0.66, 0.42, 0.44, 0.08
    parts = [palette_uv(box("case", (w, d, h), (0, -d / 2, z0 + h / 2)), pal, 0)]
    # The grille: horizontal louvres standing a little off the front, a frame round them.
    for k in range(6):
        parts.append(palette_uv(box("louvre", (w - 0.1, 0.02, 0.025), (0, -d - 0.01, z0 + 0.07 + k * 0.058)), pal, 1))
    # Side vents (dark slots on each side) and a dust stain under the drip.
    for x in (-w / 2 - 0.005, w / 2 + 0.005):
        parts.append(palette_uv(box("vent", (0.01, d * 0.6, h * 0.45), (x, -d * 0.55, z0 + h * 0.6)), pal, 1))
    # Two angle brackets from the wall under the case.
    for x in (-w / 2 + 0.08, w / 2 - 0.08):
        parts.append(palette_uv(box("bracket", (0.04, d + 0.04, 0.04), (x, -(d + 0.04) / 2, z0 - 0.02)), pal, 2))
        parts.append(palette_uv(rod("strut", (x, -0.01, 0.0 - 0.12), (x, -d * 0.85, z0 - 0.03), 0.015, seg=4), pal, 2))
    # The drip pipe down the wall.
    parts.append(palette_uv(rod("drip", (w / 2 - 0.12, -0.03, z0), (w / 2 - 0.12, -0.03, -0.12), 0.012, seg=4), pal, 3))
    o = join(parts, "riyadh_window_ac")
    o["keep_origin"] = True
    o["on_wall"] = True
    return o


VILLA_CREAM = (0.98, 0.88, 0.72)


def make_villa_wall():
    plaster = pbr("villa_plaster", "grey_plaster_03", tint=VILLA_CREAM)
    parts = [box("plinth", (2.0, 0.3, 0.3), (0, 0, 0.15)),
             box("wall", (2.0, 0.22, 2.3), (0, 0, 0.3 + 1.15)),
             box("coping", (2.0, 0.32, 0.12), (0, 0, 2.66))]
    for p in parts:
        cube_uv(p, 2.0)
        p.data.materials.clear()
        p.data.materials.append(plaster)
    return join(parts, "riyadh_villa_wall")


def make_villa_gate():
    plaster = pbr("villa_plaster", "grey_plaster_03", tint=VILLA_CREAM)
    steel = palette("riyadh_gate_pal", [(0.025, 0.045, 0.035), (0.45, 0.34, 0.1)])
    parts = []
    for x in (-1.85, 1.85):
        for p in (box("pillar", (0.5, 0.5, 2.9), (x, 0, 1.45)), box("cap", (0.62, 0.62, 0.14), (x, 0, 2.97))):
            cube_uv(p, 2.0)
            p.data.materials.clear()
            p.data.materials.append(plaster)
            parts.append(p)
    # Two leaves: a frame, a sheet below, bars above, a gilded band and finials (as on the city's gates).
    for side in (-1, 1):
        cx = side * 0.8
        frame = [box("f", (1.6, 0.06, 0.08), (cx, 0, 0.1)), box("f", (1.6, 0.06, 0.08), (cx, 0, 2.3)),
                 box("f", (0.08, 0.06, 2.28), (cx - side * 0.76, 0, 1.2)), box("f", (0.08, 0.06, 2.28), (cx + side * 0.76, 0, 1.2)),
                 box("sheet", (1.5, 0.03, 1.1), (cx, 0, 0.7))]
        for p in frame:
            palette_uv(p, steel, 0)
        parts += frame
        for k in range(7):
            x = cx - 0.6 + k * 0.2
            parts.append(palette_uv(box("bar", (0.035, 0.035, 1.05), (x, 0, 1.8)), steel, 0))
            parts.append(palette_uv(box("tip", (0.07, 0.07, 0.1), (x, 0, 2.4)), steel, 1))
        parts.append(palette_uv(box("band", (1.5, 0.05, 0.06), (cx, 0, 1.3)), steel, 1))
    return join(parts, "riyadh_villa_gate")


def main():
    stats = {}
    only = argv[argv.index("--only") + 1].split(",") if "--only" in argv else None
    for pid, make in (("riyadh_roof_tank_01", make_roof_tank), ("riyadh_roof_tank_02", lambda: make_roof_tank(1)),
                      ("riyadh_dish_01", make_dish), ("riyadh_window_ac_01", make_window_ac),
                      ("riyadh_villa_wall_01", make_villa_wall), ("riyadh_villa_gate_01", make_villa_gate)):
        if only and pid not in only:
            continue
        clear()
        o = make()
        if not o.get("keep_origin"):
            ground_to_zero(o)
        else:
            bpy.ops.object.select_all(action="DESELECT")
            o.select_set(True)
            bpy.context.view_layer.objects.active = o
            bpy.ops.object.transform_apply(location=True, rotation=True, scale=True)
        stats[pid] = export(o, pid)
        if RENDER:
            render(o, pid)
    sys.path.insert(0, str(Path(__file__).resolve().parents[1]))
    import share_model_textures
    share_model_textures.share(set(stats))
    print("done", stats)


main()
