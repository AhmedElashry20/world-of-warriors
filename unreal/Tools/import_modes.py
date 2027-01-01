"""The places the modes are fought for, in a city's level: at each a mast for the flag, a dressed post
round it (gabions, sandbags, concrete barriers, a canvas with a table, a map and a wireless under it,
crates), its edge marked with whitewashed stones; and the level's map of cover; with them, for every city,
the storm that closes in on a combat operation and the supply drop. The places come from the city's own
data (make_places.py). After `python3 unreal/Tools/make_modes.py`, on a level import_city.py has made:
    UnrealEditor-Cmd WorldOfWarriors.uproject -run=pythonscript -script="Tools/import_modes.py cairo" -AllowCommandletRendering
Any number of cities; `assets`: make the shapes and their materials again; `storm`: only the storm's and the smoke's. Run again it first takes out what it
put in before. The city it is put in is the player's to see; nothing of it is in or against a mosque or a church."""

import json
import math
import os
import random
import sys

import unreal

HERE = os.path.dirname(os.path.abspath(__file__))
REPO = os.path.dirname(os.path.dirname(HERE))
sys.path.insert(0, HERE)
import city_materials as cm  # noqa: E402
import make_places  # noqa: E402

EAL = unreal.EditorAssetLibrary
MEL = unreal.MaterialEditingLibrary
CITY = unreal.WowCityLibrary
POINT = unreal.WowStrongpoint
SHAPES = os.path.join(REPO, "unreal", "Import", "Modes")
HOME = "/Game/Modes"
FOLDER = "Modes"
TAG = "ModeDressing"
RADIUS = 700.0       # cm: Wow::Hardpoint::Radius, and room for Domination's six metres
PASS = 130.0         # cm kept free each side of a way in
P = unreal.MaterialProperty


def say(text):
    unreal.log_warning("[modes] " + text)


# ---- Pictures and looks

def picture(path, kind):
    """One of the game's own pictures, under /Game/Modes (made once)."""
    name = "T_" + os.path.splitext(os.path.basename(path))[0].replace("-", "_")
    asset = "%s/Textures/%s" % (HOME, name)
    if EAL.does_asset_exist(asset):
        return EAL.load_asset(asset)
    task = unreal.AssetImportTask()
    for k, v in dict(filename=os.path.join(REPO, path), destination_path=HOME + "/Textures", destination_name=name, automated=True, replace_existing=True, save=False).items():
        task.set_editor_property(k, v)
    cm.TOOLS.import_asset_tasks([task])
    t = EAL.load_asset(asset)
    if t is None:
        unreal.log_error("[modes] no picture %s" % path)
        return None
    if kind != "colour":
        t.set_editor_property("compression_settings", unreal.TextureCompressionSettings.TC_NORMALMAP if kind == "normal" else unreal.TextureCompressionSettings.TC_MASKS)
        t.set_editor_property("srgb", False)
    t.set_editor_property("virtual_texture_streaming", False)
    EAL.save_loaded_asset(t)
    return t


class Look(cm.Graph):
    """A master of our own, under /Game/Modes."""

    def __init__(self, name, **props):
        home, cm.MASTERS = cm.MASTERS, HOME + "/Materials"
        try:
            super().__init__(name, **props)
        finally:
            cm.MASTERS = home


SCAN = """FWowSurface S = (FWowSurface)0;
float3 Own = lerp(1.0, float3(0.86, 0.9, 0.94) + 0.22 * WowHash(floor(WowPoint(Pw).xz / 1.7)), 0.8);
S.Color = albedo_tex.SampleGrad(WOW_WRAP, Uv * tile, Uvx * tile, Uvy * tile).rgb * tint * Own;
float2 B = WowRelief(normal_tex.SampleGrad(WOW_WRAP, Uv * tile, Uvx * tile, Uvy * tile));
S.Normal = float3(B, sqrt(saturate(1.0 - dot(B, B))));
float3 R = arm_tex.SampleGrad(WOW_WRAP, Uv * tile, Uvx * tile, Uvy * tile).rgb;
S.Rough = lerp(R.g, R.r, single); S.AO = lerp(R.r, 1.0, single); S.Metal = R.b * metal * (1.0 - single); S.Spec = 0.35;
WowDust(S, Pw, Pdx, Pdy, Nw, sand, dust);"""

# Our own shapes: a picture's grain laid by the metre, in a colour of their own; worn at its raised spots,
# the paint off here and there; the gabions' wire drawn over their cloth.
MADE = """FWowSurface S = (FWowSurface)0;
float2 T = Uv / metres, Tx = Uvx / metres, Ty = Uvy / metres;
float3 A = base_tex.SampleGrad(WOW_WRAP, T, Tx, Ty).rgb;
float3 Pr = WowPoint(Pw);
float Broad = noise_tex.SampleLevel(WOW_WRAP, float2(Pr.x + Pr.y, Pr.z - Pr.y) / 2.3, 0).r - 0.5;
float Fine = noise_tex.SampleGrad(WOW_WRAP, Uv / 0.31, Uvx / 0.31, Uvy / 0.31).r - 0.5;
float Light = WowLuma(A) / max(level, 0.02);
S.Color = lerp(tint * clamp(Light, 0.4, 1.6), A * tint, keep) * (1.0 + 0.5 * Broad) * (1.0 + 0.35 * Fine);
float2 B = WowRelief(normal_tex.SampleGrad(WOW_WRAP, T, Tx, Ty)) * relief;
S.Rough = saturate(rough + 0.25 * Fine); S.Metal = metal; S.AO = 1; S.Spec = 0.3;
float Off = smoothstep(0.5 - chips, 0.54 - chips, Fine + 0.6 * Broad + 0.08);
S.Color = lerp(S.Color, float3(0.16, 0.085, 0.045) * (1.0 + 1.5 * Fine), Off * step(0.001, chips));
S.Metal *= 1.0 - Off; S.Rough = lerp(S.Rough, 0.9, Off);
if (wires > 0.0)
{
	// Welded wire at three inches: 4 mm thick, its shade on the cloth beside it.
	float2 C = Uv / 0.0762, Near = (0.5 - abs(frac(C) - 0.5)) * 0.0762;
	float2 Px = max(max(abs(Uvx), abs(Uvy)), 0.0002);
	float2 Line = (1.0 - smoothstep(0.0021, 0.0021 + Px, Near)) * saturate(0.0042 / Px + 0.1);
	float2 Dark = (1.0 - smoothstep(0.002, 0.011, Near)) * saturate(0.014 / Px);
	float Wire = max(Line.x, Line.y);
	S.Color *= 1.0 - 0.45 * max(Dark.x, Dark.y);
	S.Color = lerp(S.Color, float3(0.42, 0.41, 0.39) * (1.0 + 0.6 * Broad), Wire);
	S.Metal = Wire * 0.7; S.Rough = lerp(S.Rough, 0.5, Wire);
}
if (lines > 0.0)
{
	// A map sheet: the ground's heights, a road or two, its frame.
	float H = noise_tex.SampleLevel(WOW_WRAP, Uv * 0.33 + 0.2, 1).r * 14.0;
	float Pc = max(length(Uvx), length(Uvy)) * 30.0 + 0.04;
	float Contour = 1.0 - smoothstep(0.05, 0.05 + Pc, abs(frac(H) - 0.5));
	float2 Grid = 1.0 - smoothstep(0.004, 0.008, abs(frac(Uv * 6.0) - 0.5) / 6.0);
	float Road = 1.0 - smoothstep(0.008, 0.012, abs(Uv.y - 0.45 - 0.12 * sin(Uv.x * 5.0)));
	S.Color = lerp(S.Color, float3(0.42, 0.25, 0.13), 0.55 * Contour);
	S.Color = lerp(S.Color, float3(0.2, 0.3, 0.42), 0.25 * max(Grid.x, Grid.y));
	S.Color = lerp(S.Color, float3(0.45, 0.09, 0.05), 0.8 * Road);
	S.Color = lerp(float3(0.72, 0.69, 0.6), S.Color, step(0.03, min(min(Uv.x, 1.0 - Uv.x), min(Uv.y, 1.0 - Uv.y))));
}
S.Normal = float3(B, sqrt(saturate(1.0 - dot(B, B))));
WowDust(S, Pw, Pdx, Pdy, Nw, sand, dust);"""

# The cloth of a flag: how far it is off its rest at (u along, v down), cm in its own frame. `Wind`:
# 1 straight out, less and less of it held up as the air drops.
WAVE = """
#define FLAG_AT(U, V) (15.0 * pow(max(U, 0.0), 0.8) * (0.3 + Wind) * (sin(6.2832 * (1.45 * (U) - 1.3 * Clock) + 1.3 * (V)) + 0.38 * sin(6.2832 * (3.1 * (U) - 2.15 * Clock) - 2.4 * (V) + 1.7)))
"""
BLOW = WAVE + """float U = Uv.x, V = Uv.y;
float Sag = (1.0 - Wind) * (0.55 + 0.75 * U);
float Along = 180.0 * U;
float3 Off = float3(Along * (cos(Sag) - 1.0) - 6.0 * U * Wind, FLAG_AT(U, V), -Along * sin(Sag) * (1.0 - 0.3 * V));
return Off;"""
TURN = WAVE + """float U = Uv.x, V = Uv.y, E = 0.01;
float Du = (FLAG_AT(U + E, V) - FLAG_AT(U - E, V)) / (2.0 * E * 180.0);
float Dv = (FLAG_AT(U, V + E) - FLAG_AT(U, V - E)) / (2.0 * E * 120.0);
return normalize(float3(-Du, 1.0, Dv));"""
# Two sides that are nobody's: the Shield's sand and deep blue-green, the Grey Legion's grey and rust.
FLAG = """FWowSurface S = (FWowSurface)0;
float2 Q = float2((Uv.x - 0.5) * 1.5, Uv.y - 0.5);
float Px = max(length(Uvx), length(Uvy)) * 1.5 + 0.0015;
float3 C;
if (Side < 0.5)
{
	C = lerp(float3(0.012, 0.075, 0.085), float3(0.46, 0.31, 0.13), smoothstep(-Px, Px, abs(Q.y) - 0.385));
	// A shield, two chevrons cut in it.
	float Top = Q.y + 0.24, Wide = 0.205 * sqrt(saturate(1.0 - pow(saturate(Top / 0.52), 2.6)));
	float Shield = max(abs(Q.x) - Wide, max(-Top, Top - 0.52));
	float Rank = abs(frac((Q.y + 0.75 * abs(Q.x) + 0.05) / 0.17) - 0.5) - 0.24;
	float Cut = max(Rank * 0.17, max(abs(Q.y + 0.75 * abs(Q.x) - 0.035) - 0.17, abs(Q.x) - 0.145));
	C = lerp(C, float3(0.55, 0.4, 0.2), smoothstep(Px, -Px, max(Shield, -Cut)));
}
else
{
	C = float3(0.115, 0.12, 0.125);
	float Bend = abs(dot(Q, normalize(float2(1.0, 1.5))) ) - 0.075;
	C = lerp(C, float3(0.29, 0.05, 0.022), smoothstep(Px, -Px, Bend));
	C = lerp(C, float3(0.35, 0.35, 0.34), smoothstep(Px, -Px, abs(Bend - 0.022) - 0.007));
	// A six-sided ring on the bend.
	float2 H = abs(Q);
	float Hex = max(H.x * 0.866 + H.y * 0.5, H.y) - 0.2;
	C = lerp(C, float3(0.03, 0.031, 0.033), smoothstep(Px, -Px, Hex));
	C = lerp(C, float3(0.4, 0.4, 0.38), smoothstep(Px, -Px, abs(Hex + 0.032) - 0.016));
	C = lerp(C, float3(0.29, 0.05, 0.022), smoothstep(Px, -Px, Hex + 0.13));
}
// Its hem and its heading, the weave, the sun and the dust that have been at it.
float2 Edge = min(Uv, 1.0 - Uv) * float2(1.8, 1.2);
C *= 1.0 - 0.3 * (1.0 - smoothstep(0.0, 0.003, abs(min(Edge.x, Edge.y) - 0.028)));
C = lerp(float3(0.5, 0.46, 0.38), C, smoothstep(0.018, 0.024, Uv.x * 1.8 - 0.02));
float Weave = base_tex.SampleGrad(WOW_WRAP, Uv * float2(6.0, 4.0), Uvx * float2(6.0, 4.0), Uvy * float2(6.0, 4.0)).g;
float Old = noise_tex.SampleGrad(WOW_WRAP, Uv * 0.8 + Side * 0.37, Uvx * 0.8, Uvy * 0.8).r;
C = lerp(C, WowLuma(C) * float3(1.5, 1.35, 1.1) + 0.03, 0.12 + 0.3 * smoothstep(0.4, 0.75, Old) + 0.12 * Uv.x);
S.Color = C * (0.75 + 0.5 * Weave);
S.Normal = normalize(Nl) * Back; S.Rough = 0.86; S.AO = 1; S.Spec = 0.2;"""


def custom(m, code, kind, inputs, x, y):
    c = MEL.create_material_expression(m, unreal.MaterialExpressionCustom, x, y)
    c.set_editor_property("output_type", kind)
    c.set_editor_property("code", code)
    ins = []
    for name, _, _ in inputs:
        i = unreal.CustomInput()
        i.set_editor_property("input_name", name)
        ins.append(i)
    c.set_editor_property("inputs", ins)
    for name, node, pin in inputs:
        MEL.connect_material_expressions(node, pin, c, name)
    return c


def turned(m, node, x, y):
    """A direction of the flag's own frame in the world's."""
    t = MEL.create_material_expression(m, unreal.MaterialExpressionTransform, x, y)
    t.set_editor_property("transform_source_type", unreal.MaterialVectorCoordTransformSource.TRANSFORMSOURCE_LOCAL)
    t.set_editor_property("transform_type", unreal.MaterialVectorCoordTransform.TRANSFORM_WORLD)
    MEL.connect_material_expressions(node, "", t, "")
    return t


def flag_look(noise, weave):
    g = Look("M_ModeFlag", two_sided=True, shading_model=unreal.MaterialShadingModel.MSM_TWO_SIDED_FOLIAGE)
    g.uv()
    uv = g.inputs[0]
    wind = g.node(unreal.MaterialExpressionScalarParameter, parameter_name="Wind", default_value=0.8)
    clock = g.node(unreal.MaterialExpressionTime)
    three = [uv, ("Wind", wind, ""), ("Clock", clock, "")]
    out = turned(g.m, custom(g.m, BLOW, cm.F3, three, -500, 700), -300, 700)
    MEL.connect_material_property(out, "", P.MP_WORLD_POSITION_OFFSET)
    g.add("Nl", turned(g.m, custom(g.m, TURN, cm.F3, three, -900, 800), -700, 800))
    g.add("Back", g.node(unreal.MaterialExpressionTwoSidedSign))
    g.scalar("Side", 0.0)
    g.picture("base_tex", weave, "colour")
    g.picture("noise_tex", noise, "mask")
    through = MEL.create_material_expression(g.m, unreal.MaterialExpressionConstant3Vector, -300, 500)
    through.set_editor_property("constant", unreal.LinearColor(0.12, 0.1, 0.07, 1))
    MEL.connect_material_property(through, "", P.MP_SUBSURFACE_COLOR)
    return g.finish(FLAG)


def instance(name, parent, pictures, numbers, tint):
    path = "%s/Materials/%s" % (HOME, name)
    m = EAL.load_asset(path) if EAL.does_asset_exist(path) else cm.TOOLS.create_asset(name, HOME + "/Materials", unreal.MaterialInstanceConstant, unreal.MaterialInstanceConstantFactoryNew())
    MEL.set_material_instance_parent(m, parent)
    for n, t in pictures.items():
        MEL.set_material_instance_texture_parameter_value(m, n, t)
    for n, v in numbers.items():
        MEL.set_material_instance_scalar_parameter_value(m, n, v)
    MEL.set_material_instance_vector_parameter_value(m, "tint", unreal.LinearColor(*tint, 1.0))
    MEL.update_material_instance(m)
    EAL.save_loaded_asset(m)
    return m


# The scans used, as (picture set's folder, name, end of its rough or arm picture, tint, dust).
SCANS = {
    "sandbag_wall_01": ("assets/textures/hessian_230/hessian_230_%s_1k%s.jpg", (0.95, 0.86, 0.68), 0.9),
    "concrete_road_barrier_02": ("assets/models/concrete_road_barrier_02/textures/concrete_road_barrier_02_%s_1k%s.jpg", (1.0, 0.95, 0.86), 0.7),
    "wooden_crate_01": ("assets/models/wooden_crate_01/textures/wooden_crate_01_%s_1k%s.jpg", (0.95, 0.9, 0.8), 0.6),
    "wooden_crate_02": ("assets/models/wooden_crate_02/textures/wooden_crate_02_%s_1k%s.jpg", (0.85, 0.85, 0.75), 0.6),
    "ammo_box": ("assets/models/ammo_box/textures/ammo_box_%s_1k%s.jpg", (0.9, 0.9, 0.85), 0.4),
    "metal_jerrycan": ("assets/models/metal_jerrycan/textures/metal_jerrycan_%s_1k%s.jpg", (0.9, 0.9, 0.85), 0.5),
    "old_tyre": ("assets/models/old_tyre/textures/old_tyre_%s_1k%s.jpg", (1.0, 0.95, 0.9), 0.8),
    "folding_wooden_stool": ("assets/models/folding_wooden_stool/textures/folding_wooden_stool_%s_1k%s.jpg", (1.0, 0.95, 0.9), 0.4),
}
SOLID = ("sandbag_wall_01", "concrete_road_barrier_02", "wooden_crate_01", "wooden_crate_02", "Gabion", "FieldTable", "MastFoot", "SupplyCrate")


def looks():
    """Every material by the slot's name (our shapes) or the scan's."""
    tex = lambda set_, what, kind, size="1k": picture("assets/textures/%s/%s_%s_%s.jpg" % (set_, set_, what, size), kind)   # noqa: E731
    noise = picture_of_noise()
    sand = tex("gravelly_sand", "diff", "colour")
    plain = [tex("white_rough_plaster", "diff", "colour"), tex("white_rough_plaster", "nor_gl", "normal")]
    cloth = [tex("hessian_230", "diff", "colour"), tex("hessian_230", "nor_gl", "normal")]
    weave = [tex("terlenka", "diff", "colour"), tex("terlenka", "nor_gl", "normal")]
    out = {"cloth": flag_look(noise, weave[0])}

    g = Look("M_ModeScan")
    g.world()
    g.uv()
    for n, t, k in zip(("albedo_tex", "normal_tex", "arm_tex"), cloth + [tex("white_rough_plaster", "rough", "mask")], ("colour", "normal", "mask")):
        g.picture(n, t, k)
    g.picture("sand", sand, "colour")
    g.colour("tint")
    for n, v in (("dust", 0.6), ("tile", 1.0), ("single", 0.0), ("metal", 1.0)):
        g.scalar(n, v)
    scan = g.finish(SCAN, tangent=True)
    for name, (path, tint, dust) in SCANS.items():
        single = "hessian" in path
        out[name] = instance("MI_" + name, scan, {"albedo_tex": picture(path % ("diff", ""), "colour"), "normal_tex": picture(path % ("nor_gl", ""), "normal"),
                                                 "arm_tex": picture(path % ("rough" if single else "arm", "_gltf" if single else ""), "mask")},
                             {"dust": dust, "single": 0.0, "metal": 1.0, "tile": 1.0}, tint)

    base = dict(metres=1.0, level=0.6, keep=0.0, relief=1.0, rough=0.8, metal=0.0, chips=0.0, wires=0.0, lines=0.0, dust=0.5)
    masters = []
    for name, props in (("M_ModeMade", {}), ("M_ModeCanopy", dict(shading_model=unreal.MaterialShadingModel.MSM_TWO_SIDED_FOLIAGE))):
        g = Look(name, two_sided=True, **props)
        g.world()
        g.uv()
        for n, t, k in zip(("base_tex", "normal_tex"), plain, ("colour", "normal")):
            g.picture(n, t, k)
        g.picture("sand", sand, "colour")
        g.picture("noise_tex", noise, "mask")
        g.colour("tint")
        for n, v in base.items():
            g.scalar(n, v)
        if props:
            # (The sun comes through it.)
            through = MEL.create_material_expression(g.m, unreal.MaterialExpressionConstant3Vector, -300, 500)
            through.set_editor_property("constant", unreal.LinearColor(0.30, 0.27, 0.17, 1))
            MEL.connect_material_property(through, "", P.MP_SUBSURFACE_COLOR)
        masters.append(g.finish(MADE, tangent=True))
    made, cloth_made = masters
    out["storm"] = storm_look()
    plume_look()
    out["canopy"] = instance("MI_Mode_canopy", cloth_made, dict(zip(("base_tex", "normal_tex"), weave)), {**base, **dict(metres=0.3, rough=0.9, relief=0.35, dust=0.0, level=0.4)}, (0.40, 0.375, 0.25))
    planks = [tex("weathered_brown_planks", "diff", "colour"), tex("weathered_brown_planks", "nor_gl", "normal")]
    for name, pics, tint, own in (
            ("case", planks, (0.115, 0.12, 0.066), dict(metres=0.9, rough=0.8, chips=0.07, level=0.24, dust=0.4)),
            ("strap", weave, (0.42, 0.37, 0.24), dict(metres=0.12, rough=0.9, relief=0.8, dust=0.2, level=0.4)),
            ("line", weave, (0.55, 0.52, 0.42), dict(metres=0.1, rough=0.9, relief=0.0, dust=0.0, level=0.4)),
            ("white", plain, (0.74, 0.71, 0.64), dict(chips=0.06, rough=0.92, dust=0.8, metres=0.8)),
            ("pole", plain, (0.5, 0.5, 0.47), dict(metal=0.5, rough=0.5, chips=0.1, relief=0.2, dust=0.1)),
            ("rope", cloth, (0.5, 0.42, 0.28), dict(metres=0.06, rough=0.95, dust=0.0)),
            ("gabion", cloth, (0.42, 0.34, 0.22), dict(metres=0.7, rough=0.95, wires=1.0, dust=0.9, level=0.35)),
            ("earth", [sand, tex("gravelly_sand", "nor_gl", "normal")], (0.9, 0.85, 0.75), dict(keep=1.0, metres=1.3, rough=0.97, relief=1.3, dust=0.0)),
            ("wire", plain, (0.4, 0.39, 0.37), dict(metal=0.8, rough=0.5, chips=0.05, relief=0.0, dust=0.0)),
            ("canvas", weave, (0.36, 0.3, 0.19), dict(metres=0.45, rough=0.93, relief=0.7, dust=0.7, level=0.4)),
            ("wood", planks, (0.95, 0.9, 0.82), dict(keep=1.0, metres=0.7, rough=0.85, dust=0.2)),
            ("olive", plain, (0.085, 0.09, 0.052), dict(rough=0.6, chips=0.04, relief=0.3, dust=0.5)),
            ("steel", plain, (0.3, 0.3, 0.29), dict(metal=0.8, rough=0.45, chips=0.05, relief=0.1, dust=0.1)),
            ("rubber", plain, (0.022, 0.022, 0.021), dict(rough=0.7, relief=0.4, dust=0.25)),
            ("glass", plain, (0.05, 0.075, 0.06), dict(rough=0.15, relief=0.0, dust=0.0)),
            ("paper", plain, (0.66, 0.62, 0.5), dict(rough=0.9, relief=0.1, lines=1.0, dust=0.0))):
        out[name] = instance("MI_Mode_" + name, made, dict(zip(("base_tex", "normal_tex"), pics)), {**base, **own}, tint)
    return out


def storm_noise():
    """The noise that fills space (make_modes.py noise()): its 64 slices lie side by side on one sheet."""
    flat, whole = HOME + "/Textures/T_StormNoise", HOME + "/Textures/VT_StormNoise"
    task = unreal.AssetImportTask()
    for k, v in dict(filename=os.path.join(SHAPES, "StormNoise.png"), destination_path=HOME + "/Textures", destination_name="T_StormNoise", automated=True, replace_existing=True, save=False).items():
        task.set_editor_property(k, v)
    cm.TOOLS.import_asset_tasks([task])
    t = EAL.load_asset(flat)
    vt = EAL.load_asset(whole) if EAL.does_asset_exist(whole) else cm.TOOLS.create_asset("VT_StormNoise", HOME + "/Textures", unreal.VolumeTexture, unreal.VolumeTextureFactory())
    for k, v in (("srgb", False), ("compression_settings", unreal.TextureCompressionSettings.TC_VECTOR_DISPLACEMENTMAP), ("mip_gen_settings", unreal.TextureMipGenSettings.TMGS_NO_MIPMAPS), ("never_stream", True)):
        t.set_editor_property(k, v)
    EAL.save_loaded_asset(t)
    for k, v in (("source2d_texture", t), ("source2d_tile_size_x", 64), ("source2d_tile_size_y", 64), ("srgb", False), ("compression_settings", unreal.TextureCompressionSettings.TC_VECTOR_DISPLACEMENTMAP),
                 ("mip_gen_settings", unreal.TextureMipGenSettings.TMGS_NO_MIPMAPS)):
        vt.set_editor_property(k, v)
    EAL.save_loaded_asset(vt)
    return vt


class Marched(Look):
    """Something in the air, marched through from the eye to what stands behind it."""

    INCLUDE = "/Project/WowModes.ush"

    def __init__(self, name):
        super().__init__(name, material_domain=unreal.MaterialDomain.MD_SURFACE, blend_mode=unreal.BlendMode.BLEND_TRANSLUCENT, shading_model=unreal.MaterialShadingModel.MSM_UNLIT,
                         disable_depth_test=True, two_sided=False, use_translucency_vertex_fog=False)
        self.add("Eye", self.node(unreal.MaterialExpressionCameraPositionWS))
        self.add("At", self.node(unreal.MaterialExpressionWorldPosition))
        self.add("Depth", self.node(unreal.MaterialExpressionSceneDepth))
        self.add("Noise", self.node(unreal.MaterialExpressionTextureObject, texture=EAL.load_asset(HOME + "/Textures/VT_StormNoise"), sampler_type=unreal.MaterialSamplerType.SAMPLERTYPE_LINEAR_COLOR))

    def four(self, name, value):
        n = self.node(unreal.MaterialExpressionVectorParameter, parameter_name=name, default_value=unreal.LinearColor(*value))
        both = self.node(unreal.MaterialExpressionAppendVector)
        MEL.connect_material_expressions(n, "", both, "A")
        MEL.connect_material_expressions(n, "A", both, "B")
        self.add(name, both)

    def seen(self, call):
        c = MEL.create_material_expression(self.m, unreal.MaterialExpressionCustom, -300, 0)
        c.set_editor_property("output_type", cm.F3)
        c.set_editor_property("description", self.m.get_name())
        c.set_editor_property("include_file_paths", [self.INCLUDE])
        c.set_editor_property("code", "float4 S = %s;\nCover = S.a;\nreturn S.rgb;" % call)
        ins = []
        for name, _, _ in self.inputs:
            i = unreal.CustomInput()
            i.set_editor_property("input_name", name)
            ins.append(i)
        c.set_editor_property("inputs", ins)
        o = unreal.CustomOutput()
        o.set_editor_property("output_name", "Cover")
        o.set_editor_property("output_type", cm.F1)
        c.set_editor_property("additional_outputs", [o])
        for name, node, pin in self.inputs:
            if not MEL.connect_material_expressions(node, pin, c, name):
                unreal.log_error("[modes] %s: input %s not connected" % (self.m.get_name(), name))
        MEL.connect_material_property(c, "return", P.MP_EMISSIVE_COLOR)
        MEL.connect_material_property(c, "Cover", P.MP_OPACITY)
        for e in MEL.recompile_material(self.m) or []:
            unreal.log_error("[modes] %s: %s" % (self.m.get_name(), e))
        EAL.save_loaded_asset(self.m)
        return self.m


def storm_look():
    storm_noise()
    g = Marched("M_ModeStorm")
    g.four("Ring", (0, 0, 180, 0))
    g.four("Roll", (0, 0, 0, 0))
    g.scalar("Tall", 90.0)
    g.scalar("Amount", 1.0)
    g.scalar("Veil", 0.0)
    return g.seen("ModeStorm(Noise, Eye, At, Depth, View.ViewForward, Ring, Roll.xyz, Tall, Amount, Veil, Parameters.SvPosition.xy)")


def plume_look():
    g = Marched("M_ModePlume")
    g.four("From", (0, 0, 0, 0))
    g.four("Blow", (1.5, 0, 0, 0))
    g.four("Tint", (0.95, 0.30, 0.05, 1))
    g.scalar("Clock", 0.0)
    g.scalar("Grown", 1.0)
    g.scalar("Amount", 1.0)
    return g.seen("ModePlume(Noise, Eye, At, Depth, View.ViewForward, From.xyz, Blow.xy, Clock, Grown, Tint.rgb, Amount, Parameters.SvPosition.xy)")


def storm_sound():
    task = unreal.AssetImportTask()
    for k, v in dict(filename=os.path.join(SHAPES, "StormRoar.wav"), destination_path=HOME + "/Sounds", destination_name="S_StormRoar", automated=True, replace_existing=True, save=False).items():
        task.set_editor_property(k, v)
    cm.TOOLS.import_asset_tasks([task])
    w = EAL.load_asset(HOME + "/Sounds/S_StormRoar")
    w.set_editor_property("looping", True)
    EAL.save_loaded_asset(w)


def picture_of_noise():
    """The city's own soft noise, where a city's export has it: a copy of ours."""
    import_ = os.path.join(REPO, "unreal", "Import", "Cities")
    for town in ["riyadh"] + sorted(os.listdir(import_)):
        path = os.path.join("unreal", "Import", "Cities", town, "textures", "made_00.png")
        if os.path.exists(os.path.join(REPO, path)):
            return picture(path, "mask")
    return EAL.load_asset("/Game/Cities/Textures/T_made_00")


# ---- Shapes

def mesh(file, name, look):
    """A glTF as a static mesh /Game/Modes/SM_<name>, its materials ours by their slots' names."""
    path = "%s/SM_%s" % (HOME, name)
    new = HOME + "/New"
    task = unreal.AssetImportTask()
    for k, v in dict(filename=file, destination_path=new, automated=True, replace_existing=True, save=False).items():
        task.set_editor_property(k, v)
    cm.TOOLS.import_asset_tasks([task])
    made = [a for a in (EAL.load_asset(a) for a in EAL.list_assets(new, recursive=True)) if isinstance(a, unreal.StaticMesh)]
    if not made:
        unreal.log_error("[modes] nothing came of %s" % file)
        return None
    if EAL.does_asset_exist(path):
        EAL.consolidate_assets(made[0], [EAL.load_asset(path)])
        EAL.delete_asset(path)
    EAL.rename_loaded_asset(made[0], path)
    m = EAL.load_asset(path)
    slots = m.get_editor_property("static_materials")
    for i, s in enumerate(slots):
        m.set_material(i, look.get(str(s.get_editor_property("material_slot_name")), look.get(str(s.get_editor_property("imported_material_slot_name")), look.get(name))))
    EAL.delete_directory(new)
    if name not in PLAIN:
        n = m.get_editor_property("nanite_settings")
        n.set_editor_property("enabled", True)
        m.set_editor_property("nanite_settings", n)
    CITY.set_solid(m, name in SOLID)
    EAL.save_loaded_asset(m)
    return m


OURS = ("Mast", "MastFoot", "Flag", "Gabion", "Shade", "FieldTable", "Wireless", "Stone_0", "Stone_1", "Stone_2", "SupplyCrate", "Canopy", "CanopyDown", "Room")
PLAIN = ("Flag", "Canopy", "CanopyDown", "Room")     # (no Nanite: cloth that moves, and what is only looked through)


def assets(again=False):
    """Everything placed, by name; made when it is not there yet."""
    names = list(OURS) + list(SCANS)
    wanted = [n for n in names if again or not EAL.does_asset_exist("%s/SM_%s" % (HOME, n))]
    if again or not EAL.does_asset_exist(HOME + "/Sounds/S_StormRoar"):
        storm_sound()
    if wanted:
        look = looks()
        for n in wanted:
            mesh(os.path.join(SHAPES, n + ".gltf"), n, look)
    return {n: EAL.load_asset("%s/SM_%s" % (HOME, n)) for n in names}


# ---- A place dressed

class Post:
    """One place: what already stands about it, the ways into it, what has been set down."""

    def __init__(self, world, at, ways, sides, rand):
        self.world, self.at, self.rand = world, at, rand
        self.put = []       # (mesh, transform)
        self.taken = []     # (x, y, radius)
        self.ways = [math.atan2(w.y - at.y, w.x - at.x) for w in ways]
        self.sides = sides  # the way each side comes in by (radians)
        self.around = [self.free(math.tau * k / 48) for k in range(48)]

    def hit(self, a, b):
        h = unreal.SystemLibrary.line_trace_single(self.world, a, b, unreal.TraceTypeQuery.TRACE_TYPE_QUERY1, False, [], unreal.DrawDebugTrace.NONE, True)
        return h.to_tuple() if h is not None else None

    def free(self, a):
        """How far it is open that way, knee and breast high (cm)."""
        out = RADIUS + 500
        for up in (55, 120):
            p = self.at + unreal.Vector(0, 0, up)
            h = self.hit(p, p + unreal.Vector(math.cos(a) * out, math.sin(a) * out, 0))
            if h:
                out = min(out, h[3])
        return out

    def ground(self, x, y):
        h = self.hit(unreal.Vector(x, y, self.at.z + 160), unreal.Vector(x, y, self.at.z - 260))
        return h[4].z if h else None

    def on_way(self, x, y, wide):
        """In the way of somebody coming in or going out."""
        dx, dy = x - self.at.x, y - self.at.y
        for a in self.ways + self.sides:
            along = dx * math.cos(a) + dy * math.sin(a)
            if along > -40 and abs(-dx * math.sin(a) + dy * math.cos(a)) < wide + PASS:
                return True
        return False

    def fits(self, x, y, half, high, yaw, gap):
        """Room for a thing of `half` (along, across; cm) turned by `yaw` (degrees), a man's passage round it."""
        z = self.ground(x, y)
        if z is None or abs(z - self.at.z) > 70:
            return None
        r = math.hypot(*half)
        if any(math.hypot(x - t[0], y - t[1]) < r * 0.9 + t[2] * 0.9 + gap for t in self.taken):
            return None
        # (Its corners' ground as well: not half over a kerb's edge or a stair.)
        c, s = math.cos(math.radians(yaw)), math.sin(math.radians(yaw))
        for u, v in ((-1, -1), (-1, 1), (1, -1), (1, 1)):
            zz = self.ground(x + c * u * half[0] - s * v * half[1], y + s * u * half[0] + c * v * half[1])
            if zz is None or abs(zz - z) > 22:
                return None
        box = unreal.SystemLibrary.box_trace_single(self.world, unreal.Vector(x, y, z + high / 2 + 24), unreal.Vector(x, y, z + high / 2 + 25), unreal.Vector(half[0] + 8, half[1] + 8, high / 2),
                                                    unreal.Rotator(0, 0, yaw), unreal.TraceTypeQuery.TRACE_TYPE_QUERY1, False, [], unreal.DrawDebugTrace.NONE, True)
        return None if box is not None else z

    def set(self, name, x, y, z, yaw, size=1.0, tilt=0.0):
        self.put.append((name, unreal.Transform(unreal.Vector(x, y, z), unreal.Rotator(tilt, 0, yaw), unreal.Vector(size, size, size))))

    def cover(self, a, far, kinds):
        """Something to get behind at `a` round the place and about `far` out, its face outward."""
        for kind in kinds:
            for step in range(26):
                aa = a + self.rand.uniform(-0.09, 0.09) * (1 + step / 5)
                d = far + self.rand.uniform(-60, 60) * (1 + step / 9)
                if d > self.around[int((aa % math.tau) / math.tau * 48) % 48] - 60:
                    continue
                x, y = self.at.x + math.cos(aa) * d, self.at.y + math.sin(aa) * d
                yaw = math.degrees(aa) + 90 + self.rand.uniform(-9, 9)
                half, high = {"bags": ((215, 50), 95), "gabions": ((165, 60), 137), "gabion": ((60, 60), 137), "barriers": ((165, 32), 111), "barrier": ((80, 32), 111)}[kind]
                if self.on_way(x, y, half[0] * 0.85):
                    continue
                z = self.fits(x, y, half, high, yaw, 100)
                if z is None:
                    continue
                c, s = math.cos(math.radians(yaw)), math.sin(math.radians(yaw))
                if kind == "bags":
                    # (The scan's middle is 21 cm off along it, its short arm turned in.)
                    self.set("sandbag_wall_01", x + c * 21, y + s * 21, z - 2, yaw)
                elif kind in ("gabions", "gabion"):
                    for u in ((-109, 0, 109) if kind == "gabions" else (0,)):
                        self.set("Gabion", x + c * u, y + s * u, z - 3, yaw + 90 * self.rand.randrange(4) + self.rand.uniform(-1.5, 1.5))
                else:
                    for k in ((-0.5, 0.5) if kind == "barriers" else (0,)):
                        self.set("concrete_road_barrier_02", x + c * 162 * k, y + s * 162 * k, z - 1, yaw + self.rand.uniform(-4, 4))
                self.taken.append((x, y, math.hypot(*half) * 0.8))
                # What lies behind it: a box of rounds, a can of water.
                if self.rand.random() < 0.75:
                    ix, iy = x - math.cos(aa) * 85 + c * self.rand.uniform(-60, 60), y - math.sin(aa) * 85 + s * self.rand.uniform(-60, 60)
                    iz = self.ground(ix, iy)
                    if iz is not None and abs(iz - z) < 25:
                        for k in range(self.rand.choice((1, 2, 2))):
                            self.set(self.rand.choice(("ammo_box", "ammo_box", "metal_jerrycan")), ix + c * k * 26, iy + s * k * 26, iz, yaw + self.rand.uniform(-30, 30))
                return kind
        return None

    def corner(self):
        """The post itself, by the nearest wall that no way comes in by: a canvas, its table and wireless, crates."""
        order = sorted(range(48), key=lambda k: self.around[k])
        for shade in (True, False):
            for k in order:
                a = math.tau * k / 48
                near = self.around[k]
                if near < 210 or near > RADIUS + 480:
                    if shade or near > RADIUS + 480:
                        continue
                if any(abs(math.remainder(a - w, math.tau)) < 0.5 for w in self.ways + self.sides):
                    continue
                d = min(near - (160 if shade else 55), RADIUS * 0.74)
                if d < 190:
                    continue
                x, y = self.at.x + math.cos(a) * d, self.at.y + math.sin(a) * d
                yaw = math.degrees(a)
                if self.on_way(x, y, 60):
                    continue
                z = self.fits(x, y, (158, 128) if shade else (40, 66), 150, yaw, 60)
                if z is None:
                    continue
                c, s = math.cos(math.radians(yaw)), math.sin(math.radians(yaw))
                at = lambda u, v: (x + c * u - s * v, y + s * u + c * v)   # noqa: E731
                if shade:
                    self.set("Shade", x, y, z, yaw)
                back = 60 if shade else 0
                tx, ty = at(back, 0)
                self.set("FieldTable", tx, ty, z, yaw)
                wx, wy = at(back + 6, 34)
                self.set("Wireless", wx, wy, z + 75, yaw + 180 + 12)
                sx, sy = at(back - 75, -18)
                self.set("folding_wooden_stool", sx, sy, z, yaw + self.rand.uniform(0, 90))
                cx, cy = at(back + 8, -104)
                self.set("wooden_crate_01", cx, cy, z, yaw + 90 + self.rand.uniform(-6, 6))
                self.set("wooden_crate_02" if self.rand.random() < 0.5 else "wooden_crate_01", cx, cy, z + 33, yaw + self.rand.uniform(-14, 14) + 90)
                if shade:
                    ax, ay = at(back - 6, 104)
                    self.set("wooden_crate_02", ax, ay, z, yaw + self.rand.uniform(-8, 8))
                    self.set("ammo_box", ax, ay, z + 45, yaw + 40)
                for k in range(3):
                    jx, jy = at(back + 34, 78 + k * 20)
                    self.set("metal_jerrycan", jx, jy, z, yaw + self.rand.uniform(-9, 9))
                self.taken.append((x, y, 205 if shade else 90))
                return True
        return False

    def edge(self):
        """Its edge, in stones as far apart as a stride, left open where the ways cross it."""
        n = int(math.tau * RADIUS / 125)
        for k in range(n):
            a = math.tau * k / n + self.rand.uniform(-0.03, 0.03)
            if self.around[int((a % math.tau) / math.tau * 48) % 48] < RADIUS + 25:
                continue
            x, y = self.at.x + math.cos(a) * (RADIUS + self.rand.uniform(-12, 12)), self.at.y + math.sin(a) * (RADIUS + self.rand.uniform(-12, 12))
            if any(abs(math.remainder(a - w, math.tau)) * RADIUS < 105 for w in self.ways):
                continue
            if any(math.hypot(x - t[0], y - t[1]) < t[2] + 15 for t in self.taken):
                continue
            z = self.ground(x, y)
            if z is None or abs(z - self.at.z) > 90:
                continue
            self.set("Stone_%d" % self.rand.randrange(3), x, y, z - 1.5, self.rand.uniform(0, 360), self.rand.uniform(0.85, 1.3))

    def dress(self):
        self.set("MastFoot", self.at.x, self.at.y, self.ground(self.at.x, self.at.y) or self.at.z, 0)
        self.taken.append((self.at.x, self.at.y, 60))
        self.corner()
        got = []
        kinds = [["gabions", "gabion", "barrier"], ["bags", "gabion", "barrier"]]
        for side, a in enumerate(self.sides):
            # Two for each side that comes, one each hand of its way in; high and low by turns.
            for hand in (-1, 1):
                got.append(self.cover(a + hand * 0.62, RADIUS * 0.74, kinds[(side + (hand > 0)) % 2]))
        for a in self.ways:
            if all(abs(math.remainder(a - s, math.tau)) > 0.8 for s in self.sides):
                got.append(self.cover(a + self.rand.choice((-0.55, 0.55)), RADIUS * 0.82, ["barriers", "barrier"]))
        self.edge()
        return [g for g in got if g]


CULL = {"Stone_0": 70, "Stone_1": 70, "Stone_2": 70, "ammo_box": 60, "metal_jerrycan": 60, "folding_wooden_stool": 60, "Wireless": 80, "FieldTable": 120}


def level_of(name):
    return "/Game/Maps/" + "".join(w.capitalize() for w in name.split("_"))


def walkable(levels, name):
    """The level's world, its navigation made for what stands in it now. (What is built inside a script is
    only there to ask of once the level has been left and come back to.)"""
    CITY.settle()
    levels.save_current_level()
    levels.load_level("/Engine/Maps/Entry")
    levels.load_level(level_of(name))
    return unreal.get_editor_subsystem(unreal.UnrealEditorSubsystem).get_editor_world()


def main(name, again=False):
    levels = unreal.get_editor_subsystem(unreal.LevelEditorSubsystem)
    actors = unreal.get_editor_subsystem(unreal.EditorActorSubsystem)
    have = assets(again)
    if not all(have.values()):
        return False
    levels.load_level(level_of(name))
    actors.destroy_actors([a for a in actors.get_all_level_actors() if str(a.get_folder_path()) == FOLDER])
    world = walkable(levels, name)
    starts = [a for a in actors.get_all_level_actors() if isinstance(a, unreal.PlayerStart)]
    homes = []
    for side in (0, 1):
        own = [a.get_actor_location() for a in starts if str(a.get_editor_property("player_start_tag")) == "Team%d" % side]
        if own:
            mid = unreal.Vector(sum(p.x for p in own) / len(own), sum(p.y for p in own) / len(own), own[0].z)
            homes.append(min(own, key=lambda p: (p - mid).length()))
    if len(homes) < 2 or len(POINT.way_to(world, homes[0], homes[1])) < 2:
        unreal.log_error("[modes] %s has no way from one side's starts to the other's" % name)
        return False
    floor = homes[0].z

    def ground(x, z):
        want = unreal.Vector(-z * 100, x * 100, floor)
        got = POINT.ground_at(world, want, 60.0)
        return got if (got - want).length_squared() > 1e-6 and abs(got.x - want.x) < 61 and abs(got.y - want.y) < 61 else None

    def stand(x, z):
        p = ground(x, z)
        if p is None or any(len(POINT.way_to(world, h, p)) < 2 for h in homes):
            return False
        return True

    seen = {}

    def ask(x, z):
        key = (round(x), round(z))
        if key not in seen:
            seen[key] = stand(x, z)
        return seen[key]

    sides = [[[p.y / 100.0, p.z / 100.0, -p.x / 100.0] for p in (a.get_actor_location() for a in starts) ] for starts in
             ([a for a in starts if str(a.get_editor_property("player_start_tag")) == "Team%d" % side] for side in (0, 1))]
    places = make_places.find(name, REPO, ask, sides)
    rand = random.Random(name)
    all_put = {}
    points = []
    for p in places:
        at = ground(p["at"][0], p["at"][1])
        a = actors.spawn_actor_from_class(POINT, at, unreal.Rotator())
        a.set_actor_label("Strongpoint_%s" % "_".join("%s%d" % (k[0].upper(), p[k]) for k in ("flag", "zone", "front") if p.get(k, -1) >= 0))
        a.set_folder_path(FOLDER)
        for k, v in dict(name_ar=p["ar"], name_en=p["en"], kind=p["kind"], radius=RADIUS, flag_no=p.get("flag", -1), zone_no=p.get("zone", -1), front_no=p.get("front", -1)).items():
            a.set_editor_property(k, v)
        a.find_ways()
        ways = list(a.get_editor_property("ways"))
        sides = []
        for h in homes:
            path = POINT.way_to(world, h, at)
            into = next((q for q in reversed(path) if math.hypot(q.x - at.x, q.y - at.y) > RADIUS), path[0])
            sides.append(math.atan2(into.y - at.y, into.x - at.x))
        post = Post(world, at, ways, sides, rand)
        got = post.dress()
        points.append((str(a.get_actor_label()), p))
        for n, t in post.put:
            all_put.setdefault(n, []).append(t)
        say("%-12s %s | %s at (%.0f, %.0f): %d ways in, cover %s" % (p["kind"], p["ar"], p["en"], p["at"][0], p["at"][1], len(ways), ", ".join(got) or "none"))
    # Nothing solid where a soldier comes in.
    for n in list(all_put):
        if n in SOLID:
            all_put[n] = [t for t in all_put[n] if all((t.translation - s.get_actor_location()).length() > 260 for s in starts)]
    for n, at in all_put.items():
        CITY.scatter(have[n], at, "Post_%s" % n, FOLDER, float(CULL.get(n, 0 if n in SOLID else 160)), n in SOLID)
    for a in actors.get_all_level_actors():
        if str(a.get_folder_path()) == FOLDER and str(a.get_actor_label()).startswith("Post_"):
            a.set_editor_property("tags", [TAG])
    world = walkable(levels, name)
    # Still reached by both sides, and the ways as they are with everything in place.
    shut = 0
    posts = {str(a.get_actor_label()): a for a in actors.get_all_level_actors() if isinstance(a, POINT)}
    walls = [t.translation for n in ("Gabion", "sandbag_wall_01") for t in all_put.get(n, [])]
    # (Its top is ground too, for whoever climbs it: only what goes through at the foot counts.)
    through = sum(1 for w in walls if (POINT.ground_at(world, w, 12.0) - w).length_squared() > 1e-6 and abs(POINT.ground_at(world, w, 12.0).z - w.z) < 50)
    if through:
        unreal.log_error("[modes] %s: the walkable ground goes through %d of %d things set down" % (name, through, len(walls)))
    for label, p in points:
        a = posts[label]
        a.find_ways()
        if any(len(POINT.way_to(world, h, a.get_actor_location() + unreal.Vector(150, 0, 0))) < 2 and len(POINT.way_to(world, h, a.get_actor_location() - unreal.Vector(150, 0, 0))) < 2 for h in homes):
            shut += 1
            unreal.log_error("[modes] %s: %s cannot be reached any more" % (name, p["en"]))
        if len(a.get_editor_property("ways")) < 3:
            say("%s: %s has %d ways in" % (name, p["en"], len(a.get_editor_property("ways"))))
    cover = actors.spawn_actor_from_class(unreal.WowCoverMap, unreal.Vector(), unreal.Rotator())
    cover.set_actor_label("CoverMap")
    cover.set_folder_path(FOLDER)
    about = make_places.about(name, REPO)
    for k, v in dict(place_ar=about["district_ar"], place_en=about["district"], city_ar=about["city_ar"], city_en=about["city"]).items():
        cover.set_editor_property(k, v or "")
    spots = cover.build()
    say("%s: %d places, %d things set down, %d spots of cover, %d shut" % (name, len(points), sum(map(len, all_put.values())), spots, shut))
    levels.save_current_level()
    return shut == 0


if __name__ == "__main__":
    args = sys.argv[1:]
    towns = [a for a in args if a not in ("assets", "storm")]
    if "storm" in args:
        storm_look()
        plume_look()
        storm_sound()
        say("the storm made")
    elif not towns:
        assets(True)
        say("assets made")
    for i, town in enumerate(towns):
        main(town, "assets" in args and i == 0)
