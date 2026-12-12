"""Builds the Gulf style's own props (Dubai Creek: Al Fahidi and Deira) in Blender and exports them
as glTF for Godot, with a preview render of each.

    blender -b --python tools/assets/blender/props_gulf.py -- [--no-render] [--samples 48] [--only id,id]

Made from code (ours, no third-party mesh), with the CC0 photo-scanned texture sets already in
assets/textures (credited in CREDITS.md). Each goes to assets/models/<id>/<id>.gltf (+ .bin), its
textures pointed at the shared copies in assets/textures (share_model_textures), and a preview to
docs/renders/<id>.png. Units are metres, Y up after export; the origin is on the waterline, in the
middle of the boat (the game sets it on the creek's surface). The scene helpers are copied from
make_props.py (kept apart so each style's props build on their own).

Props:
  gulf_abra_01   the creek's water taxi (abra): an open wooden boat 10 m long, a long bench
                 down its middle under a flat canopy on posts, painted rails, a tyre fender
  gulf_dhow_01   a trading dhow at the wharf: a wooden hull 20 m long, its bow rising to a
                 long stem, a high square stern with a deckhouse, a mast, cargo on deck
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


# --- Scene helpers (copied from make_props.py) --------------------------------------------------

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





# --- Props --------------------------------------------------------------------------------------

def cylinder(name, r, depth, loc, mat, verts=8, rot=(0.0, 0.0, 0.0)):
    bpy.ops.mesh.primitive_cylinder_add(vertices=verts, radius=r, depth=depth, location=loc, rotation=rot)
    o = bpy.context.active_object
    o.name = name
    cube_uv(o, 0.5)
    o.data.materials.append(mat)
    return o



def hull(name, length, beam, depth, sheer_bow, sheer_stern, mat, stations=14, ring=5, transom=0.0, bow_rake=1.0):
    """A boat's hull as one skin: stations along x (stern at -L/2, bow at +L/2), each a U from the
    gunwale down to the keel and up the other side. The beam narrows to a point at the bow (and to
    `transom` x the beam at the stern), the sheer rises toward both ends, the keel line comes up
    to meet the stem. The waterline is z = 0: the keel `depth` under it."""
    bm = bmesh.new()
    rows = []
    for i in range(stations + 1):
        t = i / stations                      # 0 stern .. 1 bow
        x = -length / 2 + length * t
        # Half-beam: full amidships, a point at the bow, the transom's width at the stern.
        fwd = max(0.0, (t - 0.45) / 0.55)
        aft = max(0.0, (0.35 - t) / 0.35)
        half = beam / 2 * (1.0 - fwd ** 1.6) * (1.0 - (1.0 - transom) * aft ** 2)
        half = max(half, 0.02)
        sheer = 0.6 + sheer_bow * fwd ** 2 + sheer_stern * aft ** 2
        keel = -depth * (1.0 - fwd ** (2.2 * bow_rake)) * (1.0 - 0.5 * aft ** 2)
        x += bow_rake * 0.8 * fwd ** 3      # the stem leans forward as it rises
        row = []
        for k in range(-ring, ring + 1):
            a = k / ring                      # -1 port gunwale .. 0 keel .. 1 starboard gunwale
            y = half * math.sin(a * math.pi / 2)
            z = keel + (sheer - keel) * (1.0 - math.cos(a * math.pi / 2)) ** 0.8
            row.append(bm.verts.new((x, y, z)))
        rows.append(row)
    for i in range(stations):
        for k in range(2 * ring):
            bm.faces.new((rows[i][k], rows[i][k + 1], rows[i + 1][k + 1], rows[i + 1][k]))
    # The transom closes the stern.
    bm.faces.new(list(reversed(rows[0])))
    bmesh.ops.recalc_face_normals(bm, faces=bm.faces)
    me = bpy.data.meshes.new(name)
    bm.to_mesh(me)
    bm.free()
    o = bpy.data.objects.new(name, me)
    bpy.context.collection.objects.link(o)
    sol = o.modifiers.new("thick", "SOLIDIFY")
    sol.thickness = 0.06
    bpy.context.view_layer.objects.active = o
    bpy.ops.object.modifier_apply(modifier="thick")
    cube_uv(o, 1.5)
    o.data.materials.append(mat)
    return o


def deck_at(length, beam, z, start, end, transom=0.0):
    """The deck's outline (a polygon in x, y) between `start` and `end` (0 stern .. 1 bow), following
    the same beam as hull() a hand inside it."""
    pts_s, pts_p = [], []
    for i in range(13):
        t = start + (end - start) * i / 12
        fwd = max(0.0, (t - 0.45) / 0.55)
        aft = max(0.0, (0.35 - t) / 0.35)
        half = beam / 2 * (1.0 - fwd ** 1.6) * (1.0 - (1.0 - transom) * aft ** 2) - 0.12
        x = -length / 2 + length * t
        pts_s.append((x, max(half, 0.05), z))
        pts_p.append((x, -max(half, 0.05), z))
    return pts_s + list(reversed(pts_p))


def slab(name, outline, thick, mat):
    bm = bmesh.new()
    f = bm.faces.new([bm.verts.new(p) for p in outline])
    bmesh.ops.recalc_face_normals(bm, faces=[f])
    if f.normal.z < 0:
        f.normal_flip()
    ext = bmesh.ops.extrude_face_region(bm, geom=[f])
    for v in ext["geom"]:
        if isinstance(v, bmesh.types.BMVert):
            v.co.z -= thick
    bmesh.ops.recalc_face_normals(bm, faces=bm.faces)
    me = bpy.data.meshes.new(name)
    bm.to_mesh(me)
    bm.free()
    o = bpy.data.objects.new(name, me)
    bpy.context.collection.objects.link(o)
    cube_uv(o, 1.5)
    o.data.materials.append(mat)
    return o


def make_abra():
    """Dubai Creek's abra: 10 m of weathered teak, a long bench down the middle where the riders sit
    back to back, a flat canopy on six posts over it, the rails painted, an old tyre at the bow."""
    teak = pbr("abra_teak", "weathered_brown_planks", scale=1.0, tint=(0.66, 0.5, 0.36))
    paint = plain("abra_paint", (0.42, 0.07, 0.05), rough=0.6)
    roof = pbr("abra_roof", "old_planks_02", scale=1.0, tint=(0.82, 0.74, 0.62))
    rubber = plain("abra_tyre", (0.05, 0.05, 0.05), rough=0.9)
    L, B = 10.0, 2.6
    parts = [hull("hull", L, B, 0.55, 0.35, 0.25, teak, stations=12, ring=4, transom=0.7, bow_rake=0.6)]
    parts.append(slab("deck", deck_at(L, B, 0.25, 0.04, 0.9, 0.7), 0.05, teak))
    # The bench: a seat and a back down the middle.
    parts.append(box("bench", (6.2, 1.0, 0.08), (-0.4, 0, 0.7), teak))
    parts.append(box("bench_back", (6.2, 0.08, 0.5), (-0.4, 0, 0.98), teak))
    for x in (-3.2, -0.4, 2.4):
        parts.append(box("bench_leg", (0.1, 0.8, 0.45), (x, 0, 0.47), teak))
    # Canopy on six posts, its edge painted.
    for x in (-3.4, -0.4, 2.6):
        for y in (-1.0, 1.0):
            parts.append(box("post", (0.07, 0.07, 1.65), (x, y, 1.08), teak))
    parts.append(box("canopy", (6.6, 2.4, 0.06), (-0.4, 0, 1.92), roof))
    parts.append(box("canopy_edge", (6.7, 2.5, 0.1), (-0.4, 0, 1.86), paint))
    # Painted rails along the gunwales.
    for y in (-1.18, 1.18):
        parts.append(box("rail", (6.8, 0.07, 0.08), (-0.4, y, 0.68), paint))
    # A tyre hung at the bow as a fender.
    bpy.ops.mesh.primitive_torus_add(major_radius=0.28, minor_radius=0.09, major_segments=10, minor_segments=5,
                                     location=(L / 2 - 0.9, 0, 0.55), rotation=(0.0, math.pi / 2, 0.0))
    t = bpy.context.active_object
    t.data.materials.append(rubber)
    parts.append(t)
    return join(parts, "gulf_abra_01")


def make_dhow():
    """A trading dhow tied up at the wharf: 20 m of teak, the bow rising to a long raked stem, a high
    square stern with a small deckhouse on it, one mast, sacks and crates on the deck."""
    teak = pbr("dhow_teak", "weathered_brown_planks", scale=0.8, tint=(0.6, 0.44, 0.3))
    pale = pbr("dhow_pale", "old_planks_02", scale=1.0, tint=(0.92, 0.84, 0.7))
    sacks = pbr("dhow_sacks", "hessian_230", scale=2.0, tint=(0.9, 0.82, 0.66))
    crate = pbr("dhow_crate", "old_planks_02", scale=1.2, tint=(0.75, 0.62, 0.48))
    L, B = 20.0, 5.6
    parts = [hull("hull", L, B, 1.6, 1.6, 1.4, teak, stations=16, ring=5, transom=0.75, bow_rake=1.2)]
    parts.append(slab("deck", deck_at(L, B, 0.75, 0.03, 0.88, 0.75), 0.08, pale))
    # The raised stern deck and its deckhouse.
    parts.append(slab("poop", deck_at(L, B, 1.75, 0.0, 0.22, 0.75), 0.1, pale))
    parts.append(box("house", (2.6, 3.0, 1.9), (-L / 2 + 2.6, 0, 2.7), pale))
    parts.append(box("house_roof", (3.0, 3.4, 0.12), (-L / 2 + 2.6, 0, 3.7), teak))
    # The mast, raked forward a little, and its yard lowered along the deck.
    bpy.ops.mesh.primitive_cylinder_add(vertices=8, radius=0.16, depth=11.0, location=(1.5, 0, 6.2), rotation=(0.0, -0.06, 0.0))
    m = bpy.context.active_object
    cube_uv(m, 0.5)
    m.data.materials.append(teak)
    parts.append(m)
    parts.append(cylinder("yard", 0.11, 13.0, (1.0, 0.9, 1.1), teak, verts=6, rot=(0.0, math.pi / 2, 0.08)))
    # Cargo: crates and sacks stacked amidships.
    for i, (x, y, w) in enumerate([(-2.5, -1.2, 1.2), (-2.5, 0.2, 1.2), (-1.0, -1.0, 1.0), (4.0, 0.9, 1.1), (5.2, -0.6, 1.0)]):
        parts.append(box("crate", (w, w, w * 0.8), (x, y, 0.75 + w * 0.4), crate))
    for x, y in [(-0.2, 1.3), (0.6, 1.1), (0.2, 0.4), (3.0, -1.2), (3.6, -0.4)]:
        bpy.ops.mesh.primitive_uv_sphere_add(segments=8, ring_count=5, radius=0.45, location=(x, y, 1.05))
        s = bpy.context.active_object
        s.scale = (1.3, 0.8, 0.55)
        bpy.ops.object.transform_apply(scale=True)
        cube_uv(s, 0.7)
        s.data.materials.append(sacks)
        parts.append(s)
    # The gunwale's capping rail.
    for y in (-B / 2 + 0.25, B / 2 - 0.25):
        parts.append(box("rail", (12.0, 0.12, 0.15), (0.5, y, 1.32), teak))
    return join(parts, "gulf_dhow_01")


def main():
    stats = {}
    only = argv[argv.index("--only") + 1].split(",") if "--only" in argv else None
    for pid, make in (("gulf_abra_01", make_abra), ("gulf_dhow_01", make_dhow)):
        if only and pid not in only:
            continue
        clear()
        o = make()
        # (The origin stays on the waterline: the game puts it on the creek's surface.)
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
