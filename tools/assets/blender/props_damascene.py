"""Builds the Levant districts' own props (Damascus, Amman, Beirut) in Blender and exports them as
glTF for Godot, with a preview render of each.

    blender -b --python tools/assets/blender/props_damascene.py -- [--no-render] [--samples 48] [--only id,id]

Made here from code (no third-party mesh), their materials from the CC0 texture sets already in
assets/textures. The helpers are copied from make_props.py (left as it is). Each goes to
assets/models/<id>/<id>.gltf (+ .bin), its textures pointed at the shared copies in assets/textures,
and a preview to docs/renders/<id>.png. Metres; Y up after export (Blender's Z up converted).

Props:
  damascene_souq_vault  one bay (4 m) of a covered souq's iron vault, as Souq al-Hamidiyya's: an arch
                        of corrugated iron sheet over a steel rib, a steel stringer along each side.
                        Made for a 10 m span; the game scales it across to the street it covers
                        (CityMap / DamasceneStyle.souq_vaults). Its origin is the middle of the bay at
                        the springing (the stringers' top), the street along the model's Z.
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

argv = sys.argv[sys.argv.index("--") + 1:] if "--" in sys.argv else []
RENDER = "--no-render" not in argv
SAMPLES = int(argv[argv.index("--samples") + 1]) if "--samples" in argv else 96


# --- Helpers (copied from make_props.py) ----------------------------------------------------------

def clear():
    bpy.ops.wm.read_factory_settings(use_empty=True)


TINTS = {}


def pbr(name, tex_set, scale=1.0, tint=None, res="1k", double=False):
    """A Principled material from a texture set (diff, nor_gl, rough), its UVs scaled."""
    if tint:
        TINTS[name] = tint
    m = bpy.data.materials.new(name)
    m.use_nodes = True
    m.use_backface_culling = not double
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


def join(objs, name):
    bpy.ops.object.select_all(action="DESELECT")
    for o in objs:
        o.select_set(True)
    bpy.context.view_layer.objects.active = objs[0]
    bpy.ops.object.join()
    o = bpy.context.active_object
    o.name = name
    return o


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


def render(o, pid, cam_at=None, target=None):
    scn = bpy.context.scene
    scn.render.engine = "CYCLES"
    scn.cycles.device = "CPU"
    scn.cycles.samples = SAMPLES
    scn.cycles.use_denoising = getattr(bpy.app.build_options, "openimagedenoise", False)
    scn.render.resolution_x, scn.render.resolution_y = 1280, 720
    names = [v.identifier for v in type(scn.view_settings).bl_rna.properties["view_transform"].enum_items]
    scn.view_settings.view_transform = "AgX" if "AgX" in names else "Filmic"
    world = bpy.data.worlds.new("sky")
    scn.world = world
    world.use_nodes = True
    world.node_tree.nodes["Background"].inputs["Color"].default_value = (0.55, 0.65, 0.8, 1.0)
    world.node_tree.nodes["Background"].inputs["Strength"].default_value = 0.6
    bpy.ops.mesh.primitive_plane_add(size=120, location=(0, 0, -6.0))
    g = bpy.context.active_object
    cube_uv(g, 2.0)
    g.data.materials.append(pbr("paving", "cobblestone_square"))
    bpy.ops.object.light_add(type="SUN", location=(4, -6, 8))
    sun = bpy.context.active_object
    sun.data.energy = 4.0
    sun.data.angle = math.radians(1.0)
    sun.rotation_euler = (math.radians(40), 0, math.radians(35))
    bpy.ops.object.camera_add(location=cam_at)
    cam = bpy.context.active_object
    cam.data.lens = 24
    cam.rotation_euler = (Vector(target) - cam.location).to_track_quat("-Z", "Y").to_euler()
    scn.camera = cam
    os.makedirs(RENDERS, exist_ok=True)
    scn.render.filepath = os.path.join(RENDERS, f"{pid}.png")
    bpy.ops.render.render(write_still=True)
    print(f"{pid}: rendered")


# --- Props ----------------------------------------------------------------------------------------

# The vault's bay: its span (the model's), rise over the springing, length along the street.
SPAN = 10.0
RISE = 4.6
BAY = 4.0
ARC_SEGS = 20


def arc_point(t, r_scale=1.0):
    """The vault's curve (half an ellipse) at t in [0, 1], from the left springing to the right."""
    a = math.pi * (1.0 - t)
    return (SPAN * 0.5 * math.cos(a) * r_scale, RISE * math.sin(a) * r_scale)


def make_souq_vault():
    iron = pbr("souq_iron", "corrugated_iron", tint=(0.15, 0.12, 0.095))
    steel = pbr("souq_steel", "rusty_metal_02", tint=(0.3, 0.22, 0.17), double=True)
    # The sheet: one surface over the bay, its corrugations running over the arch (the texture's
    # stripes run along its V: V is the length round the arch, U along the street).
    bm = bmesh.new()
    uv = bm.loops.layers.uv.verify()
    rows = []
    lengths = [0.0]
    pts = [arc_point(k / ARC_SEGS) for k in range(ARC_SEGS + 1)]
    for k in range(1, len(pts)):
        lengths.append(lengths[-1] + math.dist(pts[k - 1], pts[k]))
    for y in (-BAY * 0.5, BAY * 0.5):
        rows.append([bm.verts.new((x, y, z)) for x, z in pts])
    for k in range(ARC_SEGS):
        f = bm.faces.new((rows[0][k], rows[0][k + 1], rows[1][k + 1], rows[1][k]))
        for loop in f.loops:
            co = loop.vert.co
            i = rows[0].index(loop.vert) if loop.vert in rows[0] else rows[1].index(loop.vert)
            loop[uv].uv = (co.y / 2.0, lengths[i] / 2.0)
    bm.normal_update()
    # Normals down into the street (the side people see).
    for f in bm.faces:
        if f.normal.z > 0:
            f.normal_flip()
    # The far side as faces of its own, 2 cm up and facing the sky (one-sided both: a double-sided
    # sheet was lit from below with its top's normals, and shone like a mirror of the sky).
    top = bmesh.ops.duplicate(bm, geom=list(bm.faces))["geom"]
    top_faces = [g for g in top if isinstance(g, bmesh.types.BMFace)]
    top_verts = [g for g in top if isinstance(g, bmesh.types.BMVert)]
    bmesh.ops.reverse_faces(bm, faces=top_faces)
    bm.normal_update()
    for v in top_verts:
        x, z = v.co.x, v.co.z
        nx, nz = x / (SPAN * 0.5) ** 2, z / RISE ** 2
        nl = math.hypot(nx, nz) or 1.0
        v.co.x += nx / nl * 0.02
        v.co.z += nz / nl * 0.02
    me = bpy.data.meshes.new("sheet")
    bm.to_mesh(me)
    bm.free()
    sheet = bpy.data.objects.new("sheet", me)
    bpy.context.collection.objects.link(sheet)
    sheet.data.materials.append(iron)
    # The rib: a steel arch at the bay's start, under the sheet (the next bay's rib closes it).
    bm = bmesh.new()
    depth, width = 0.24, 0.14
    ring = []
    for k in range(ARC_SEGS + 1):
        t = k / ARC_SEGS
        x, z = arc_point(t)
        # (Inward: toward the ellipse's middle, scaled down by the rib's depth.)
        nx, nz = x / (SPAN * 0.5) ** 2, z / RISE ** 2
        nl = math.hypot(nx, nz)
        nx, nz = nx / nl, nz / nl
        xi, zi = x - nx * depth, z - nz * depth
        quad = []
        for (px, pz) in ((x, z), (xi, zi)):
            for y in (-BAY * 0.5, -BAY * 0.5 + width):
                quad.append(bm.verts.new((px, y + 0.02, pz - 0.02)))
        ring.append(quad)
    for k in range(ARC_SEGS):
        a, b = ring[k], ring[k + 1]
        # (quad: outer y0, outer y1, inner y0, inner y1)
        bm.faces.new((a[0], b[0], b[1], a[1]))
        bm.faces.new((a[2], a[3], b[3], b[2]))
        bm.faces.new((a[0], a[2], b[2], b[0]))
        bm.faces.new((a[1], b[1], b[3], a[3]))
    bmesh.ops.recalc_face_normals(bm, faces=bm.faces)
    me = bpy.data.meshes.new("rib")
    bm.to_mesh(me)
    bm.free()
    rib = bpy.data.objects.new("rib", me)
    bpy.context.collection.objects.link(rib)
    cube_uv(rib, 1.0)
    rib.data.materials.append(steel)
    # The stringers the ribs stand on, one each side, their top at the springing.
    parts = [sheet, rib]
    for side in (-1, 1):
        bpy.ops.mesh.primitive_cube_add(size=1, location=(side * (SPAN * 0.5 - 0.05), 0.0, -0.15))
        s = bpy.context.active_object
        s.scale = (0.3, BAY, 0.3)
        bpy.ops.object.transform_apply(location=False, rotation=False, scale=True)
        cube_uv(s, 1.0)
        s.data.materials.append(steel)
        parts.append(s)
    o = join(parts, "damascene_souq_vault")
    return o


def main():
    stats = {}
    only = argv[argv.index("--only") + 1].split(",") if "--only" in argv else None
    for pid, make, view in (("damascene_souq_vault", make_souq_vault, ((2.2, -9.0, -4.4), (0.0, 6.0, 1.8))),):
        if only and pid not in only:
            continue
        clear()
        o = make()
        bpy.ops.object.select_all(action="DESELECT")
        o.select_set(True)
        bpy.context.view_layer.objects.active = o
        bpy.ops.object.transform_apply(location=True, rotation=True, scale=True)
        stats[pid] = export(o, pid)
        if RENDER:
            # Several bays in a row, seen from the street under them.
            bays = [o]
            for k in range(1, 6):
                c = o.copy()
                c.data = o.data
                c.location.y = k * BAY
                bpy.context.collection.objects.link(c)
                bays.append(c)
            render(o, pid, *view)
    sys.path.insert(0, str(Path(__file__).resolve().parents[1]))
    import share_model_textures
    share_model_textures.share(set(stats))
    print("done", stats)


main()
