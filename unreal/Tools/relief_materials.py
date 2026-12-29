"""The materials of what a slope needed built (Tools/hills/build.py names them): dressed stone, ruins, columns, steps,
railings, lead. One master (Shaders/WowRelief.ush WowHillStone), one instance a kind, the same for every city.
Called by import_city.py."""

import os

import unreal

import city_materials as cm

FOLDER = "/Game/Cities/Hills"
SCAN = "res://assets/textures/%s/%s_%s_1k.jpg"
# name: (the scan, how many metres it covers, a course's height (0: none), tint, round, relief, metal, how overgrown)
KINDS = {
    "MI_hill_wall": ("grey_plaster_03", 1.7, 0.30, (1.16, 1.12, 1.02), 0, 1.0, 0, 0.25),
    "MI_hill_ruin": ("grey_plaster_03", 1.7, 0.52, (1.10, 1.02, 0.86), 0, 1.2, 0, 0.8),
    "MI_hill_column": ("grey_plaster_03", 1.3, 0.0, (1.24, 1.10, 0.88), 1, 1.3, 0, 0.5),
    "MI_hill_step": ("concrete_wall_008", 2.3, 0.0, (1.05, 0.99, 0.88), 0, 1.2, 0, 0.0),
    "MI_hill_metal": ("rusty_metal_02", 0.8, 0.0, (0.55, 0.42, 0.34), 1, 0.6, 1, 0.0),
    "MI_hill_lead": ("concrete_wall_008", 1.9, 0.0, (0.62, 0.60, 0.55), 1, 0.5, 0, 0.0),
    "MI_hill_dark": ("concrete_wall_008", 1.9, 0.0, (0.30, 0.25, 0.20), 0, 0.5, 0, 0.0),
}


def picture(scan, what):
    path = SCAN % (scan, scan, what)
    return cm.texture(path, cm.REPO, "") if os.path.exists(os.path.join(cm.REPO, path[6:])) else None


def master(noise):
    g = cm.Graph("M_HillStone")
    g.world()
    g.vertex_colour()
    for n, what, k in (("albedo_tex", "diff", "colour"), ("normal_tex", "nor_gl", "normal"), ("rough_tex", "rough", "mask")):
        g.picture(n, picture("grey_plaster_03", what), k)
    g.picture("wear_tex", noise, "mask")
    g.colour("tint")
    for n, v in (("metres", 1.7), ("block", 0.0), ("round", 0.0), ("relief", 1.0), ("metal", 0.0), ("grown", 0.0)):
        g.scalar(n, v)
    return g.finish("FWowSurface S = WowHillStone(Pw, Pdx, Pdy, Nw, float4(VRgb, VA), albedo_tex, normal_tex, rough_tex, wear_tex, tint, metres, block, round, relief, metal, grown);")


def make(ground):
    """Their instances, in the order of KINDS. `ground`: a ground material of the district, for its noise."""
    noise = cm.MEL.get_material_instance_texture_parameter_value(ground, "noise_tex")
    parent, out = master(noise), []
    for name, (scan, metres, block, tint, round_, relief, metal, grown) in KINDS.items():
        path = "%s/%s" % (FOLDER, name)
        m = cm.EAL.load_asset(path) if cm.EAL.does_asset_exist(path) else cm.TOOLS.create_asset(name, FOLDER, unreal.MaterialInstanceConstant, unreal.MaterialInstanceConstantFactoryNew())
        cm.MEL.set_material_instance_parent(m, parent)
        for n, v in dict(metres=metres, block=block, round=round_, relief=relief, metal=metal, grown=grown).items():
            cm.MEL.set_material_instance_scalar_parameter_value(m, n, float(v))
        cm.MEL.set_material_instance_vector_parameter_value(m, "tint", unreal.LinearColor(*(tint + (1.0,))))
        for slot, what in (("albedo_tex", "diff"), ("normal_tex", "nor_gl"), ("rough_tex", "rough")):
            t = picture(scan, what)
            if t:
                cm.MEL.set_material_instance_texture_parameter_value(m, slot, t)
        cm.MEL.update_material_instance(m)
        cm.EAL.save_loaded_asset(m)
        out.append(m)
    return out


def scatter(name, folder):
    """Boulders, bushes and dry grass over the wild ground (relief.json `scatter`), of the desert's scanned shapes."""
    import json
    path = os.path.join(folder, "relief.json")
    if not os.path.exists(path):
        return 0
    with open(path) as f:
        told = json.load(f).get("scatter", {})
    put = 0
    for shape, places in told.items():
        asset = "/Game/Cities/Desert/" + shape
        if not cm.EAL.does_asset_exist(asset):
            unreal.log_warning("[relief] no %s: run import_desert.py first" % asset)
            continue
        at = []
        for x, y, z, yaw, size, nx, ny, nz in places:
            up = unreal.Vector(-nz, nx, ny)
            stand = unreal.MathLibrary.make_rot_from_zx(up, unreal.Rotator(0, 0, yaw).get_forward_vector())
            at.append(unreal.Transform(unreal.Vector(-z * 100, x * 100, y * 100), stand, unreal.Vector(size, size, size)))
        big = shape.startswith("Boulder")
        unreal.WowCityLibrary.scatter(cm.EAL.load_asset(asset), at, "Hill_" + shape, "Cities/Hill", 0.0 if big else 90.0 if shape.startswith("Grass") else 160.0, big)
        put += len(at)
    return put
