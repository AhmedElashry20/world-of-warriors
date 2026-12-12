"""Builds the Hijazi style's own props (Jeddah's Al-Balad) in Blender and exports them as glTF for
Godot, with a preview render of each.

    blender -b --python tools/assets/blender/props_hijazi.py -- [--no-render] [--samples 48] [--only id,id]

Made from code (ours, no third-party mesh), with the CC0 photo-scanned texture sets already in
assets/textures (credited in CREDITS.md). Each goes to assets/models/<id>/<id>.gltf (+ .bin), its
textures pointed at the shared copies in assets/textures (share_model_textures), and a preview to
docs/renders/<id>.png. Units are metres, Y up after export. The scene helpers are copied from
make_props.py (kept apart so each style's props build on their own).

Props:
  hijazi_kursi_01   a Jeddah café bench (karasi): a tall teak frame, a seat of woven palm rope
  hijazi_shade_01   a cloth shade strung across a souq lane on ropes, sagging, 1 m wide per unit
                    along the lane and spanning 1 m across it (scaled in the game to the lane)
  hijazi_zeer_01    a public water stand (zeer): three clay jars in a teak rack, a tin cup on a chain
  hijazi_neem_01    the old neem tree on the little square by Nassif House (the "house with the tree"):
                    a thick leaning trunk, four boughs and a wide crown of leaf clumps, about 12 m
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


def make_kursi():
    """A Jeddah café bench: four tall legs, side rails and stretchers in old teak, a seat panel of
    woven palm rope (the hessian set, tinted to dry palm fibre), a low back rail."""
    teak = pbr("kursi_teak", "weathered_brown_planks", scale=1.5, tint=(0.62, 0.45, 0.32))
    rope = pbr("kursi_rope", "hessian_230", scale=4.0, tint=(0.86, 0.72, 0.5))
    L, D, H = 1.6, 0.62, 0.62
    parts = []
    for x in (-L / 2 + 0.04, L / 2 - 0.04):
        for y in (-D / 2 + 0.04, D / 2 - 0.04):
            parts.append(box("leg", (0.07, 0.07, H), (x, y, H / 2), teak))
    # The seat frame and its rope panel.
    for y in (-D / 2 + 0.04, D / 2 - 0.04):
        parts.append(box("rail", (L, 0.06, 0.08), (0, y, H - 0.04), teak))
    for x in (-L / 2 + 0.04, L / 2 - 0.04):
        parts.append(box("rail", (0.06, D, 0.08), (x, 0, H - 0.04), teak))
    parts.append(box("seat", (L - 0.1, D - 0.1, 0.03), (0, 0, H - 0.03), rope))
    # Stretchers low down.
    for y in (-D / 2 + 0.04, D / 2 - 0.04):
        parts.append(box("stretcher", (L - 0.08, 0.04, 0.05), (0, y, 0.16), teak))
    # A low back: two posts up from the back legs and a rail.
    for x in (-L / 2 + 0.04, L / 2 - 0.04):
        parts.append(box("post", (0.06, 0.06, 0.38), (x, D / 2 - 0.04, H + 0.19), teak))
    parts.append(box("back", (L, 0.05, 0.1), (0, D / 2 - 0.04, H + 0.33), teak))
    return join(parts, "hijazi_kursi_01")


def make_shade():
    """A cloth shade across a lane: a strip of cloth 1 m along the lane, spanning 1 m across it
    (x from -0.5 to 0.5; the game scales x to the lane's width), sagging in the middle, its ends
    tied to ropes. Two sided (a thin slab): it is seen from under it."""
    cloth = pbr("shade_cloth", "hessian_230", scale=2.0, tint=(0.95, 0.9, 0.8))
    bpy.ops.mesh.primitive_grid_add(x_subdivisions=12, y_subdivisions=2, size=1.0, location=(0, 0, 0))
    o = bpy.context.active_object
    o.name = "hijazi_shade_01"
    for v in o.data.vertices:
        x = v.co.x
        # Sag: 0.18 m at the middle; the cloth's edge along the lane a little lower (it hangs).
        v.co.z = -0.18 * (1.0 - (2.0 * x) ** 2) - 0.03 * abs(v.co.y * 2.0)
    sol = o.modifiers.new("thick", "SOLIDIFY")
    sol.thickness = 0.01
    bpy.context.view_layer.objects.active = o
    bpy.ops.object.modifier_apply(modifier="thick")
    cube_uv(o, 1.0)
    o.data.materials.append(cloth)
    rope_mat = plain("shade_rope", (0.55, 0.47, 0.36), rough=0.9)
    parts = [o]
    for y in (-0.5, 0.5):
        parts.append(cylinder("rope", 0.008, 1.0, (0, y, 0.0), rope_mat, verts=4, rot=(0.0, math.pi / 2, 0.0)))
    o = join(parts, "hijazi_shade_01")
    o["keep_origin"] = True
    return o


def make_zeer():
    """A public water stand: a teak rack holding three clay jars (round bellies, short necks, a
    wooden lid each), a tin cup on the rack's rail."""
    teak = pbr("zeer_teak", "weathered_brown_planks", scale=1.5, tint=(0.6, 0.44, 0.3))
    clay = pbr("zeer_clay", "clay_plaster", scale=2.0, tint=(0.95, 0.72, 0.55))
    tin = plain("zeer_tin", (0.62, 0.63, 0.62), rough=0.4, metal=0.8)
    W, D, H = 1.5, 0.5, 0.72
    parts = []
    for x in (-W / 2 + 0.04, W / 2 - 0.04):
        for y in (-D / 2 + 0.04, D / 2 - 0.04):
            parts.append(box("leg", (0.07, 0.07, H), (x, y, H / 2), teak))
    for y in (-D / 2 + 0.04, D / 2 - 0.04):
        parts.append(box("rail", (W, 0.06, 0.07), (0, y, H - 0.035), teak))
        parts.append(box("low", (W, 0.05, 0.05), (0, y, 0.2), teak))
    parts.append(box("shelf", (W - 0.1, D - 0.08, 0.03), (0, 0, 0.21), teak))
    for i, x in enumerate((-0.48, 0.0, 0.48)):
        bpy.ops.mesh.primitive_uv_sphere_add(segments=12, ring_count=8, radius=0.24, location=(x, 0, H + 0.12))
        j = bpy.context.active_object
        j.scale = (1.0, 1.0, 1.15)
        bpy.ops.object.transform_apply(scale=True)
        cube_uv(j, 0.6)
        j.data.materials.append(clay)
        parts.append(j)
        parts.append(cylinder("neck", 0.09, 0.12, (x, 0, H + 0.43), clay, verts=10))
        parts.append(cylinder("lid", 0.12, 0.025, (x, 0, H + 0.5), teak, verts=10))
    parts.append(cylinder("cup", 0.04, 0.09, (W / 2 - 0.12, -D / 2 + 0.06, H + 0.045), tin, verts=8))
    return join(parts, "hijazi_zeer_01")


def make_neem():
    """An old neem: a thick trunk leaning a little, four boughs out of it, and a wide crown of
    lumpy leaf clumps (bumpy spheres, smooth, under a texture of small leaflets)."""
    import random
    rnd = random.Random(7)
    bark = pbr("neem_bark", "palm_trunk_bark", scale=1.2, tint=(0.55, 0.5, 0.45))
    # (The leaves our own: tools/assets/hijazi_leaf_texture.py. Flat green read as plastic, Dec 12.)
    leaf = pbr("neem_leaf", "neem_leaves", scale=1.0, tint=(0.74, 0.8, 0.7))
    leaf_dark = pbr("neem_leaf_dark", "neem_leaves", scale=1.0, tint=(0.5, 0.56, 0.48))
    parts = []
    trunk = cylinder("trunk", 0.5, 4.6, (0.0, 0.0, 2.3), bark, verts=10, rot=(0.06, 0.03, 0.0))
    bm = bmesh.new()
    bm.from_mesh(trunk.data)
    for v in bm.verts:
        # Wider at the foot, a little narrower up top.
        k = 1.35 - 0.3 * (v.co.z + 2.3) / 4.6
        v.co.x *= k
        v.co.y *= k
    bm.to_mesh(trunk.data)
    bm.free()
    parts.append(trunk)
    tips = []
    for i in range(4):
        a = i * math.pi / 2 + 0.4
        tilt = 0.75
        length = 3.4
        base = Vector((0.15, 0.1, 4.2))
        d = Vector((math.cos(a) * math.sin(tilt), math.sin(a) * math.sin(tilt), math.cos(tilt)))
        mid = base + d * (length / 2)
        rot = d.to_track_quat("Z", "Y").to_euler()
        parts.append(cylinder("bough", 0.18, length, tuple(mid), bark, verts=7, rot=tuple(rot)))
        tips.append(base + d * length)
    from mathutils import noise
    clumps = [(Vector((0.1, 0.0, 9.4)), 2.6)]
    for t in tips:
        clumps.append((t + Vector((0.0, 0.0, 1.0)), 2.1))
    for i in range(9):
        a = i * math.tau / 9 + 0.2
        rr = 4.0 + rnd.uniform(-0.5, 0.4)
        clumps.append((Vector((math.cos(a) * rr, math.sin(a) * rr, 7.4 + rnd.uniform(-0.3, 0.7))), 1.5 + rnd.uniform(0.0, 0.4)))
    for k, (c, r) in enumerate(clumps):
        bpy.ops.mesh.primitive_ico_sphere_add(subdivisions=3, radius=r, location=tuple(c))
        o = bpy.context.active_object
        o.scale = (1.0, 1.0, 0.7)
        bpy.ops.object.transform_apply(scale=True)
        for v in o.data.vertices:
            w = v.co + Vector(c) + Vector((k * 3.1, 0.0, 0.0))
            v.co += v.normal * (noise.noise(w * 0.9) * 0.35 + noise.noise(w * 2.7) * 0.12) * r
        cube_uv(o, 2.0)
        for poly in o.data.polygons:
            poly.use_smooth = True
        o.data.materials.append(leaf if k % 3 else leaf_dark)
        parts.append(o)
    return join(parts, "hijazi_neem_01")


def main():
    stats = {}
    only = argv[argv.index("--only") + 1].split(",") if "--only" in argv else None
    for pid, make in (("hijazi_kursi_01", make_kursi), ("hijazi_shade_01", make_shade), ("hijazi_zeer_01", make_zeer),
                      ("hijazi_neem_01", make_neem)):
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
    # Blender copies each texture into every prop's folder; point them at one shared copy instead.
    sys.path.insert(0, str(Path(__file__).resolve().parents[1]))
    import share_model_textures
    share_model_textures.share(set(stats))
    print("done", stats)


main()
