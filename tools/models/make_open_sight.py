"""The carbine's open reflex sight, our own design (Dec 25): a wide clear window in a thin frame on
a skeleton riser, so that aiming leaves the target and the ground round it in view (the model's own
holographic sight filled a quarter of the phone's screen with its back plate).

  python3 tools/models/make_open_sight.py assets/weapons/open_sight/open_sight.glb

Blender's own Python package (pip install bpy). Metres; -Y ahead and Z up here, which glTF turns into
Godot's Y up and +Z ahead: the game turns it round where it is fitted (Viewmodel.open_sight). The
origin is the middle of the window's plane; the rail is RISE below it. One surface, one 512 px map
pair: worn charcoal metal, its edges rubbed bright and dust in its corners, baked from the shape."""
import math
import sys

import bpy  # (first: it brings bmesh)
import bmesh

OUT = sys.argv[-1]
RISE = 0.0366        # the window's middle over the rail
WIN = (0.0370, 0.0285)  # the clear window
R_IN = 0.0066
WALL = 0.0024
DEEP = 0.017
SIZE = 512

bpy.ops.wm.read_factory_settings(use_empty=True)
scene = bpy.context.scene
parts = []


def add(name, bm, bevel=0.0005, segs=2):
    me = bpy.data.meshes.new(name)
    bm.normal_update()
    bm.to_mesh(me)
    bm.free()
    ob = bpy.data.objects.new(name, me)
    scene.collection.objects.link(ob)
    if bevel:
        m = ob.modifiers.new("b", "BEVEL")
        m.width = bevel
        m.segments = segs
        m.limit_method = "ANGLE"
        m.angle_limit = math.radians(35)
        m.harden_normals = False
    bpy.context.view_layer.objects.active = ob
    ob.select_set(True)
    if bevel:
        bpy.ops.object.modifier_apply(modifier="b")
    ob.select_set(False)
    parts.append(ob)
    return ob


def rounded(w, h, r, n=5):
    pts = []
    for cx, cy, a0 in ((w / 2 - r, h / 2 - r, 0), (-w / 2 + r, h / 2 - r, 90), (-w / 2 + r, -h / 2 + r, 180), (w / 2 - r, -h / 2 + r, 270)):
        for k in range(n + 1):
            a = math.radians(a0 + 90 * k / n)
            pts.append((cx + r * math.cos(a), cy + r * math.sin(a)))
    return pts


def ring(outer, inner, y0, y1, lean):
    """A frame: outer and inner outlines (x, z) from y0 (the eye's side) to y1 (ahead); `lean`(z, end) moves y."""
    bm = bmesh.new()
    loops = []
    for pts in (outer, inner):
        for end, y in ((0, y0), (1, y1)):
            loops.append([bm.verts.new((x, lean(z, end) + y, z)) for x, z in pts])
    o0, o1, i0, i1 = loops
    n = len(outer)
    for k in range(n):
        j = (k + 1) % n
        bm.faces.new((o0[k], o0[j], o1[j], o1[k]))
        bm.faces.new((i0[j], i0[k], i1[k], i1[j]))
        bm.faces.new((o0[j], o0[k], i0[k], i0[j]))
        bm.faces.new((o1[k], o1[j], i1[j], i1[k]))
    bmesh.ops.recalc_face_normals(bm, faces=bm.faces)
    return bm


def side_plate(profile, half, holes=()):
    """A side profile (y, z) drawn out to x = -half..half."""
    bm = bmesh.new()
    a = [bm.verts.new((-half, y, z)) for y, z in profile]
    f = bm.faces.new(a)
    r = bmesh.ops.extrude_face_region(bm, geom=[f])
    for v in r["geom"]:
        if isinstance(v, bmesh.types.BMVert):
            v.co.x = half
    bmesh.ops.recalc_face_normals(bm, faces=bm.faces)
    return bm


def cyl(name, r, h, at, axis="X", seg=20, bevel=0.0004):
    bm = bmesh.new()
    bmesh.ops.create_cone(bm, cap_ends=True, segments=seg, radius1=r, radius2=r, depth=h)
    ob = add(name, bm, bevel, 1)
    ob.rotation_euler = {"X": (0, math.pi / 2, 0), "Y": (math.pi / 2, 0, 0), "Z": (0, 0, 0)}[axis]
    ob.location = at
    return ob


def cut(ob, cutter):
    m = ob.modifiers.new("c", "BOOLEAN")
    m.operation = "DIFFERENCE"
    m.object = cutter
    m.solver = "EXACT"
    bpy.context.view_layer.objects.active = ob
    bpy.ops.object.modifier_apply(modifier="c")
    parts.remove(cutter)
    bpy.data.objects.remove(cutter)


# The frame round the window: thin, its brow swept ahead over the glass, its lower corners fuller.
outer = rounded(WIN[0] + 2 * WALL, WIN[1] + 2 * WALL, R_IN + WALL)
inner = rounded(WIN[0], WIN[1], R_IN)


def lean(z, end):
    t = min(max(z / WIN[1] + 0.5, 0.0), 1.0)
    return (0.0045 * (1 - t) ** 1.5 if end == 0 else -0.006 * t ** 2) * 1.0


add("frame", ring(outer, inner, DEEP * 0.42, -DEEP * 0.58, lean), 0.00055, 2)
# A second, finer lip inside, where the glass sits.
lip_o = rounded(WIN[0] + 0.0004, WIN[1] + 0.0004, R_IN)
lip_i = rounded(WIN[0] - 0.0016, WIN[1] - 0.0016, R_IN - 0.0008)
add("lip", ring(lip_o, lip_i, 0.0011, -0.0011, lambda z, e: 0.0), 0.0002, 1)

# The riser: a waisted skeleton in side view, cut through, from the frame's sill to the rail.
sill = -WIN[1] / 2 - WALL + 0.0004
rail = -RISE
prof = [(0.0125, sill), (0.0165, sill - 0.0022), (0.0105, rail + 0.0105), (0.0230, rail + 0.0062), (0.0230, rail + 0.0012),
        (-0.0230, rail + 0.0012), (-0.0230, rail + 0.0062), (-0.0135, rail + 0.0105), (-0.0175, sill - 0.0022), (-0.0135, sill)]
riser = add("riser", side_plate(prof, 0.0098), 0)
bm = side_plate([(0.0070, sill - 0.0038), (0.0040, rail + 0.0098), (-0.0050, rail + 0.0098), (-0.0092, sill - 0.0038)], 0.02)
cut(riser, add("hole", bm, 0))
bm = bmesh.new()
bm.from_mesh(riser.data)
parts.remove(riser)
bpy.data.objects.remove(riser)
add("riser", bm, 0.0007, 2)
# The clamp on the rail: a foot with two jaws, a cross bolt and its lever nut.
add("foot", side_plate([(0.0245, rail + 0.0060), (0.0245, rail - 0.0030), (-0.0245, rail - 0.0030), (-0.0245, rail + 0.0060)], 0.0135), 0.0008, 2)
for s in (-1, 1):
    bm = side_plate([(0.0200, rail + 0.0040), (0.0215, rail - 0.0056), (-0.0215, rail - 0.0056), (-0.0200, rail + 0.0040)], 0.0018)
    bmesh.ops.translate(bm, verts=bm.verts, vec=(s * 0.0146, 0, 0))
    add("jaw", bm, 0.0007, 1)
for y in (0.0125, -0.0125):
    cyl("bolt", 0.0032, 0.0022, (0.0172, y, rail - 0.0004), "X", 6, 0.0003)
    cyl("boltl", 0.0026, 0.0014, (-0.0168, y, rail - 0.0004), "X", 14)
# The emitter behind the sill, its little hood, the battery cap (right) and two buttons (left).
add("emitter", side_plate([(0.0215, sill - 0.0002), (0.0215, sill + 0.0014), (0.0185, sill + 0.0026), (0.0125, sill + 0.0016), (0.0125, sill - 0.0024), (0.0185, sill - 0.0030)], 0.0050), 0.0005, 2)
cyl("cap", 0.0056, 0.0050, (0.0115, -0.0015, sill - 0.0050), "X", 22, 0.0006)
cyl("cap2", 0.0040, 0.0010, (0.0143, -0.0015, sill - 0.0050), "X", 22, 0.0003)
for z in (0.0, -0.0062):
    cyl("button", 0.0021, 0.0024, (-0.0104, -0.0005, sill - 0.0040 + z), "X", 14, 0.0004)

for ob in bpy.data.objects:
    ob.select_set(ob in parts)
bpy.context.view_layer.objects.active = parts[0]
bpy.ops.object.join()
ob = bpy.context.view_layer.objects.active
ob.name = "OpenSight"
bpy.ops.object.transform_apply(location=True, rotation=True, scale=True)
for p in ob.data.polygons:
    p.use_smooth = True
m = ob.modifiers.new("t", "TRIANGULATE")
bpy.ops.object.modifier_apply(modifier="t")
bpy.ops.object.shade_smooth_by_angle(angle=math.radians(38))
bpy.ops.object.mode_set(mode="EDIT")
bpy.ops.mesh.select_all(action="SELECT")
bpy.ops.uv.smart_project(angle_limit=math.radians(60), island_margin=0.012)
bpy.ops.object.mode_set(mode="OBJECT")

# The finish, baked: charcoal, rubbed bright where the shape's edges stand out, dust where it folds.
scene.render.engine = "CYCLES"
scene.cycles.device = "CPU"
scene.cycles.samples = 48
scene.world = bpy.data.worlds.new("w")
mat = bpy.data.materials.new("open_sight")
mat.use_nodes = True
nt = mat.node_tree
nt.nodes.clear()
N = nt.nodes.new
L = nt.links.new
out = N("ShaderNodeOutputMaterial")
emit = N("ShaderNodeEmission")
L(emit.outputs[0], out.inputs[0])
geo = N("ShaderNodeNewGeometry")
bev = N("ShaderNodeBevel")
bev.samples = 16
bev.inputs["Radius"].default_value = 0.0007
dot = N("ShaderNodeVectorMath")
dot.operation = "DOT_PRODUCT"
L(bev.outputs[0], dot.inputs[0])
L(geo.outputs["Normal"], dot.inputs[1])
edge = N("ShaderNodeMapRange")
edge.inputs["From Min"].default_value = 0.985
edge.inputs["From Max"].default_value = 0.90
L(dot.outputs["Value"], edge.inputs["Value"])
ao = N("ShaderNodeAmbientOcclusion")
ao.inputs["Distance"].default_value = 0.008
ao.samples = 32
inv = N("ShaderNodeMapRange")
inv.inputs["From Min"].default_value = 0.75
inv.inputs["From Max"].default_value = 0.25
L(ao.outputs["AO"], inv.inputs["Value"])
noise = N("ShaderNodeTexNoise")
noise.inputs["Scale"].default_value = 420
noise.inputs["Detail"].default_value = 6
tex = N("ShaderNodeTexCoord")
L(tex.outputs["Object"], noise.inputs["Vector"])
rub = N("ShaderNodeMath")
rub.operation = "MULTIPLY"
nr = N("ShaderNodeMapRange")
nr.inputs["From Min"].default_value = 0.42
nr.inputs["From Max"].default_value = 0.62
L(noise.outputs["Fac"] if "Fac" in noise.outputs else noise.outputs[0], nr.inputs["Value"])
L(edge.outputs[0], rub.inputs[0])
L(nr.outputs[0], rub.inputs[1])


def mix(a, b, fac):
    x = N("ShaderNodeMix")
    x.data_type = "RGBA"
    for sock, v in ((x.inputs[6], a), (x.inputs[7], b)):
        if isinstance(v, tuple):
            sock.default_value = v
        else:
            L(v, sock)
    L(fac, x.inputs[0])
    return x.outputs[2]


grain = mix((0.026, 0.027, 0.030, 1), (0.040, 0.041, 0.043, 1), noise.outputs[0])
worn = mix(grain, (0.23, 0.225, 0.215, 1), rub.outputs[0])
dusty = mix(worn, (0.115, 0.090, 0.062, 1), inv.outputs[0])
colour = N("ShaderNodeMix")
colour.data_type = "RGBA"
colour.blend_type = "MULTIPLY"
colour.inputs[0].default_value = 1.0
L(dusty, colour.inputs[6])
aoc = N("ShaderNodeMapRange")
aoc.inputs["To Min"].default_value = 0.45
L(ao.outputs["AO"], aoc.inputs["Value"])
L(aoc.outputs[0], colour.inputs[7])
# Rough and metal: G and B of the second map.
rough = mix((0, 0.62, 0.35, 1), (0, 0.34, 0.9, 1), rub.outputs[0])
rough = mix(rough, (0, 0.92, 0.0, 1), inv.outputs[0])
ob.data.materials.clear()
ob.data.materials.append(mat)
images = {}
for name, src, cs in (("albedo", colour.outputs[2], "sRGB"), ("orm", rough, "Non-Color")):
    img = bpy.data.images.new("open_sight_" + name, SIZE, SIZE)
    img.colorspace_settings.name = cs
    node = N("ShaderNodeTexImage")
    node.image = img
    nt.nodes.active = node
    L(src, emit.inputs[0])
    bpy.ops.object.bake(type="EMIT", margin=6)
    images[name] = img

final = bpy.data.materials.new("open_sight")
final.use_nodes = True
f = final.node_tree
bsdf = next(n for n in f.nodes if n.type == "BSDF_PRINCIPLED")
a = f.nodes.new("ShaderNodeTexImage")
a.image = images["albedo"]
f.links.new(a.outputs[0], bsdf.inputs["Base Color"])
o = f.nodes.new("ShaderNodeTexImage")
o.image = images["orm"]
sep = f.nodes.new("ShaderNodeSeparateColor")
f.links.new(o.outputs[0], sep.inputs[0])
f.links.new(sep.outputs[1], bsdf.inputs["Roughness"])
f.links.new(sep.outputs[2], bsdf.inputs["Metallic"])
ob.data.materials.clear()
ob.data.materials.append(final)
print("triangles", len(ob.data.polygons), "size", tuple(round(v, 4) for v in ob.dimensions))
bpy.ops.export_scene.gltf(filepath=OUT, export_format="GLB", use_selection=True, export_image_format="AUTO")
