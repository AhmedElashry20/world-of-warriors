"""The shotgun's picture for the loadout and the HUD: a generic pump-action shotgun of our own
(no maker's shape or marks), modelled here and photographed side-on in Cycles, muzzle to the right,
on a transparent ground (the other weapons' pictures are photographs of their models:
tools/weapon_icons.gd; the procedural shotgun photographed so read as boxes and a plank, Dec 12).

    blender -b --python tools/assets/blender/make_shotgun_icon.py -- <out.png> [--samples N]

Writes the picture at 2048 px across; tools/assets/weapon_icon_copies.py crops it and makes the
512 px colour picture and its light-grey copy for the HUD.
"""
import math
import sys

import bpy

argv = sys.argv[sys.argv.index("--") + 1:] if "--" in sys.argv else []
OUT = argv[0] if argv else "/tmp/shotgun_icon.png"
SAMPLES = int(argv[argv.index("--samples") + 1]) if "--samples" in argv else 96

bpy.ops.wm.read_factory_settings(use_empty=True)
scene = bpy.context.scene


# --- Materials ------------------------------------------------------------------------------------

def principled(name, color, metallic=0.0, rough=0.5, coat=0.0):
    m = bpy.data.materials.new(name)
    m.use_nodes = True
    b = m.node_tree.nodes["Principled BSDF"]
    b.inputs["Base Color"].default_value = (*color, 1.0)
    b.inputs["Metallic"].default_value = metallic
    b.inputs["Roughness"].default_value = rough
    if "Coat Weight" in b.inputs:
        b.inputs["Coat Weight"].default_value = coat
    return m, b


def steel():
    m, b = principled("blued_steel", (0.03, 0.032, 0.036), 1.0, 0.3)
    nt = m.node_tree
    # Fine wear: the roughness broken a little, so the long steel faces are not one flat sheen.
    noise = nt.nodes.new("ShaderNodeTexNoise")
    noise.inputs["Scale"].default_value = 180.0
    ramp = nt.nodes.new("ShaderNodeMapRange")
    ramp.inputs["To Min"].default_value = 0.24
    ramp.inputs["To Max"].default_value = 0.42
    nt.links.new(noise.outputs["Fac"], ramp.inputs["Value"])
    nt.links.new(ramp.outputs["Result"], b.inputs["Roughness"])
    return m


def walnut():
    m, b = principled("walnut", (0.2, 0.09, 0.04), 0.0, 0.38, coat=0.35)
    nt = m.node_tree
    # World position: the curves' own axes are turned, the turned pump's are not.
    coord = nt.nodes.new("ShaderNodeNewGeometry")
    mapping = nt.nodes.new("ShaderNodeMapping")
    # The grain runs along the gun (x): stretched along it, fine across it.
    mapping.inputs["Scale"].default_value = (0.35, 1.0, 1.0)
    nt.links.new(coord.outputs["Position"], mapping.inputs["Vector"])
    wave = nt.nodes.new("ShaderNodeTexWave")
    wave.wave_type = "BANDS"
    wave.bands_direction = "Z"
    wave.inputs["Scale"].default_value = 60.0
    wave.inputs["Distortion"].default_value = 2.2
    wave.inputs["Detail"].default_value = 4.0
    wave.inputs["Detail Scale"].default_value = 1.2
    nt.links.new(mapping.outputs["Vector"], wave.inputs["Vector"])
    noise = nt.nodes.new("ShaderNodeTexNoise")
    noise.inputs["Scale"].default_value = 22.0
    noise.inputs["Detail"].default_value = 6.0
    nt.links.new(mapping.outputs["Vector"], noise.inputs["Vector"])
    mix = nt.nodes.new("ShaderNodeMath")
    mix.operation = "MULTIPLY_ADD"
    mix.inputs[1].default_value = 0.45
    nt.links.new(wave.outputs["Fac"], mix.inputs[0])
    nt.links.new(noise.outputs["Fac"], mix.inputs[2])
    ramp = nt.nodes.new("ShaderNodeValToRGB")
    ramp.color_ramp.elements[0].position = 0.15
    ramp.color_ramp.elements[0].color = (0.03, 0.012, 0.005, 1)
    ramp.color_ramp.elements[1].position = 0.95
    ramp.color_ramp.elements[1].color = (0.16, 0.068, 0.026, 1)
    nt.links.new(mix.outputs["Value"], ramp.inputs["Fac"])
    nt.links.new(ramp.outputs["Color"], b.inputs["Base Color"])
    return m


STEEL = steel()
WOOD = walnut()
RUBBER = principled("rubber", (0.018, 0.018, 0.018), 0.0, 0.75)[0]
DARK = principled("port", (0.008, 0.008, 0.009), 0.6, 0.5)[0]
BRASS = principled("brass", (0.75, 0.55, 0.22), 1.0, 0.25)[0]


# --- Shapes ---------------------------------------------------------------------------------------

def profile(name, pts, thick, bevel, mat, res=4):
    """A flat outline in the gun's side plane (x along, z up), given a thickness across (y) and
    rounded edges: a curve filled and extruded, made a mesh."""
    cu = bpy.data.curves.new(name, "CURVE")
    cu.dimensions = "2D"
    cu.fill_mode = "BOTH"
    cu.extrude = max(thick * 0.5 - bevel, 0.0005)
    cu.bevel_depth = bevel
    cu.bevel_resolution = res
    sp = cu.splines.new("POLY")
    sp.points.add(len(pts) - 1)
    for i, (x, z) in enumerate(pts):
        sp.points[i].co = (x, z, 0.0, 1.0)
    sp.use_cyclic_u = True
    ob = bpy.data.objects.new(name, cu)
    ob.rotation_euler = (math.pi / 2, 0, 0)
    scene.collection.objects.link(ob)
    ob.data.materials.append(mat)
    return ob


def smooth_outline(pts, n=6):
    """Rounds an outline's corners (Chaikin's corner cutting), so the wood's lines flow."""
    for _ in range(n):
        out = []
        for i in range(len(pts)):
            a = pts[i]
            b = pts[(i + 1) % len(pts)]
            out.append((a[0] * 0.75 + b[0] * 0.25, a[1] * 0.75 + b[1] * 0.25))
            out.append((a[0] * 0.25 + b[0] * 0.75, a[1] * 0.25 + b[1] * 0.75))
        pts = out
    return pts


def tube(name, x0, x1, z, r, mat, y=0.0, verts=48):
    bpy.ops.mesh.primitive_cylinder_add(vertices=verts, radius=r, depth=x1 - x0,
                                        location=((x0 + x1) * 0.5, y, z), rotation=(0, math.pi / 2, 0))
    ob = bpy.context.object
    ob.name = name
    ob.data.materials.append(mat)
    bpy.ops.object.shade_smooth()
    bev = ob.modifiers.new("bevel", "BEVEL")
    bev.width = min(r * 0.15, 0.0015)
    bev.segments = 3
    return ob


def lathe(name, x0, x1, z, radius_at, mat, rings=160, verts=48):
    """A turned part along x, its radius radius_at(t) for t in 0..1."""
    import bmesh
    me = bpy.data.meshes.new(name)
    bm = bmesh.new()
    prev = None
    for i in range(rings + 1):
        t = i / rings
        r = radius_at(t)
        x = x0 + (x1 - x0) * t
        ring = [bm.verts.new((x, r * math.cos(a), z + r * math.sin(a)))
                for a in (2 * math.pi * k / verts for k in range(verts))]
        if prev:
            for k in range(verts):
                bm.faces.new((prev[k], prev[(k + 1) % verts], ring[(k + 1) % verts], ring[k]))
        prev = ring
    bm.to_mesh(me)
    ob = bpy.data.objects.new(name, me)
    scene.collection.objects.link(ob)
    me.materials.append(mat)
    for p in me.polygons:
        p.use_smooth = True
    return ob


def box(name, x0, x1, z0, z1, thick, mat, bevel=0.001):
    bpy.ops.mesh.primitive_cube_add(location=((x0 + x1) * 0.5, 0, (z0 + z1) * 0.5))
    ob = bpy.context.object
    ob.name = name
    ob.scale = ((x1 - x0) * 0.5, thick * 0.5, (z1 - z0) * 0.5)
    bpy.ops.object.transform_apply(scale=True)
    ob.data.materials.append(mat)
    bev = ob.modifiers.new("bevel", "BEVEL")
    bev.width = bevel
    bev.segments = 2
    return ob


# The gun along +x (butt at 0, muzzle at ~1.06 m), z up; the bore's line at z = 0.022.
BORE = 0.022

# The stock: a classic pump stock, the comb high, a slim wrist down into the receiver's back.
stock = smooth_outline([
    (0.020, 0.034), (0.120, 0.039), (0.260, 0.036), (0.335, 0.028), (0.372, 0.022), (0.404, 0.024),
    (0.404, -0.020), (0.372, -0.030), (0.340, -0.036), (0.250, -0.058), (0.130, -0.080), (0.020, -0.098),
], 5)
profile("stock", stock, 0.044, 0.014, WOOD, 5)
# The recoil pad: black rubber, a little proud of the wood all round.
profile("pad", [(0.000, 0.037), (0.022, 0.037), (0.022, -0.101), (0.000, -0.101)], 0.047, 0.008, RUBBER)
profile("pad_line", [(0.0215, 0.0375), (0.025, 0.0375), (0.025, -0.1015), (0.0215, -0.1015)], 0.046, 0.0015, BRASS)

# The receiver: long and flat-sided, its top sloping down behind into the wrist.
recv = smooth_outline([(0.400, 0.026), (0.430, 0.040), (0.640, 0.040), (0.650, 0.034), (0.650, -0.004),
                       (0.640, -0.022), (0.470, -0.024), (0.420, -0.022), (0.400, -0.016)], 2)
profile("receiver", recv, 0.030, 0.004, STEEL)
# The ejection port on the right side, and the bolt in it.
box("port", 0.515, 0.600, 0.014, 0.032, 0.0312, DARK, 0.0008)
box("bolt", 0.520, 0.560, 0.017, 0.029, 0.0316, STEEL, 0.0008)
# Pins through the receiver's side.
for x, z in [(0.452, -0.010), (0.610, -0.010)]:
    bpy.ops.mesh.primitive_cylinder_add(vertices=24, radius=0.0028, depth=0.0315, location=(x, 0, z),
                                        rotation=(math.pi / 2, 0, 0))
    bpy.context.object.data.materials.append(STEEL)

# The trigger guard and the trigger under the receiver.
guard = [(0.445, -0.022), (0.448, -0.046), (0.470, -0.060), (0.505, -0.058), (0.522, -0.040), (0.526, -0.022),
         (0.518, -0.022), (0.514, -0.038), (0.500, -0.050), (0.474, -0.052), (0.456, -0.042), (0.454, -0.022)]
profile("guard", smooth_outline(guard, 3), 0.012, 0.0025, STEEL)
profile("trigger", smooth_outline([(0.484, -0.022), (0.482, -0.034), (0.476, -0.046), (0.481, -0.047),
                                   (0.490, -0.036), (0.492, -0.022)], 2), 0.006, 0.0012, STEEL)

# The barrel, its ventilated rib, the bead at the muzzle.
tube("barrel", 0.640, 1.065, BORE, 0.0115, STEEL)
tube("muzzle", 1.050, 1.066, BORE, 0.0122, STEEL)
box("rib", 0.650, 1.060, BORE + 0.0112, BORE + 0.0142, 0.007, STEEL, 0.0006)
for k in range(17):
    x = 0.665 + k * 0.024
    box("rib_post_%d" % k, x, x + 0.006, BORE + 0.009, BORE + 0.0125, 0.0055, STEEL, 0.0004)
bpy.ops.mesh.primitive_uv_sphere_add(radius=0.0022, location=(1.055, 0, BORE + 0.0165))
bpy.context.object.data.materials.append(BRASS)
bpy.ops.object.shade_smooth()

# The magazine tube under the barrel, and its cap.
tube("mag_tube", 0.640, 0.985, -0.006, 0.0105, STEEL)
tube("mag_cap", 0.975, 1.000, -0.006, 0.0118, STEEL)
box("barrel_ring", 0.968, 0.980, -0.010, BORE + 0.006, 0.016, STEEL, 0.002)

# The pump: walnut, turned, ringed with grooves for the hand, on its action bars.
def pump_r(t):
    end = min(t, 1 - t)
    r = 0.0215 - 0.004 * max(0.0, 1 - end / 0.07) ** 2
    if 0.12 < t < 0.88:
        r -= 0.0024 * max(0.0, math.cos((t - 0.12) / 0.76 * 15 * 2 * math.pi)) ** 6
    return r


lathe("pump", 0.700, 0.880, -0.004, pump_r, WOOD)
box("action_bar", 0.648, 0.702, -0.012, -0.004, 0.026, STEEL, 0.001)


# --- Studio ---------------------------------------------------------------------------------------

world = bpy.data.worlds.new("studio")
world.use_nodes = True
bg = world.node_tree.nodes["Background"]
# A sky lighter above than below, for the steel to reflect.
grad = world.node_tree.nodes.new("ShaderNodeTexGradient")
coord = world.node_tree.nodes.new("ShaderNodeTexCoord")
sep = world.node_tree.nodes.new("ShaderNodeSeparateXYZ")
world.node_tree.links.new(coord.outputs["Generated"], sep.inputs[0])
ramp = world.node_tree.nodes.new("ShaderNodeValToRGB")
ramp.color_ramp.elements[0].color = (0.05, 0.055, 0.06, 1)
ramp.color_ramp.elements[1].color = (0.9, 0.92, 0.95, 1)
world.node_tree.links.new(sep.outputs["Z"], ramp.inputs["Fac"])
world.node_tree.links.new(ramp.outputs["Color"], bg.inputs["Color"])
bg.inputs["Strength"].default_value = 0.35
scene.world = world


def area(name, loc, rot, size, power, color=(1, 1, 1)):
    d = bpy.data.lights.new(name, "AREA")
    d.size = size
    d.energy = power
    d.color = color
    ob = bpy.data.objects.new(name, d)
    ob.location = loc
    ob.rotation_euler = rot
    scene.collection.objects.link(ob)


# Key from above in front (the camera's side), a long strip for the steel's highlight, a cool fill
# low, a warm rim behind.
area("key", (0.55, -0.9, 0.7), (math.radians(52), 0, 0), 1.2, 22, (1.0, 0.97, 0.92))
area("strip", (0.55, -0.6, 0.35), (math.radians(60), 0, 0), 1.6, 7)
area("fill", (0.5, -0.8, -0.6), (math.radians(130), 0, 0), 1.0, 6, (0.82, 0.9, 1.0))
area("rim", (0.5, 0.8, 0.5), (math.radians(-50), 0, 0), 1.2, 10, (1.0, 0.92, 0.8))

cam_data = bpy.data.cameras.new("cam")
cam_data.type = "ORTHO"
cam_data.ortho_scale = 1.14
cam = bpy.data.objects.new("cam", cam_data)
cam.location = (0.533, -2.0, -0.04)
cam.rotation_euler = (math.pi / 2, 0, 0)
scene.collection.objects.link(cam)
scene.camera = cam

scene.render.engine = "CYCLES"
scene.cycles.samples = SAMPLES
scene.cycles.use_denoising = False
scene.render.film_transparent = True
scene.render.resolution_x = 2048
scene.render.resolution_y = 640
scene.render.resolution_percentage = 100
scene.view_settings.view_transform = "Filmic" if "Filmic" in [v.identifier for v in
    scene.view_settings.bl_rna.properties["view_transform"].enum_items] else "Standard"
scene.view_settings.look = "Medium High Contrast" if scene.view_settings.view_transform == "Filmic" else "None"
scene.render.image_settings.file_format = "PNG"
scene.render.image_settings.color_mode = "RGBA"
scene.render.filepath = OUT
bpy.ops.render.render(write_still=True)
print("shotgun icon written", OUT)
