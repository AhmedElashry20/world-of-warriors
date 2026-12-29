"""Real date palms in place of the painted ones, in the same places. After `python3
unreal/Tools/make_palms.py`; called by import_city.py, or by itself on a level already made:
    UnrealEditor-Cmd WorldOfWarriors.uproject -run=pythonscript -script="Tools/import_palms.py dubai" -AllowCommandletRendering
`shapes`: bring the shapes in again. What stops a bullet is the map's own collision, as it was."""

import json
import os
import random
import sys

import unreal

HERE = os.path.dirname(os.path.abspath(__file__))
REPO = os.path.dirname(os.path.dirname(HERE))
sys.path.insert(0, HERE)
import city_materials as cm  # noqa: E402
import import_desert  # noqa: E402

EAL, MEL = unreal.EditorAssetLibrary, cm.MEL
CITY = unreal.WowCityLibrary
FOLDER = "Cities/Palms"
BARK = "res://assets/textures/palm_trunk_bark/palm_trunk_bark_%s_2k.jpg"
# The Godot game's two palms, by their bark's name in the export, and ours of that height.
KINDS = {"palm_bark0": 0, "palm_bark1": 1}


def say(text):
    unreal.log_warning("[palms] " + text)


def looks(export):
    out = {}
    g = cm.Graph("M_PalmTrunk")
    g.world()
    g.uv()
    for n, what, k in (("albedo_tex", "diff", "colour"), ("normal_tex", "nor_gl", "normal"), ("rough_tex", "rough", "mask")):
        g.picture(n, cm.texture(BARK % what, REPO, export), k)
    out["trunk"] = g.finish("""FWowSurface S = (FWowSurface)0;
float3 P = WowPoint(Pw);
float Tone = WowHash(floor(Uv * 1.6 + 0.5) + 3.1);
S.Color = albedo_tex.SampleGrad(WOW_WRAP, Uv, Uvx, Uvy).rgb * lerp(0.75, 1.15, Tone) * float3(1.0, 0.95, 0.88);
// Grey with dust and sun by the foot, browner under the crown.
S.Color = lerp(S.Color, WowLuma(S.Color) * float3(1.25, 1.12, 0.95), 0.55 * (1.0 - smoothstep(1.0, 5.0, P.y)));
float2 B = WowRelief(normal_tex.SampleGrad(WOW_WRAP, Uv, Uvx, Uvy)) * 1.2;
S.Normal = float3(B, sqrt(saturate(1.0 - dot(B, B))));
S.Rough = lerp(0.82, 1.0, rough_tex.SampleGrad(WOW_WRAP, Uv, Uvx, Uvy).r); S.AO = 1.0; S.Spec = 0.25;""", tangent=True)

    g = cm.Graph("M_PalmCrown", two_sided=True, shading_model=unreal.MaterialShadingModel.MSM_TWO_SIDED_FOLIAGE)
    g.world()
    g.uv(slope=False)
    g.add("Any", g.node(unreal.MaterialExpressionPerInstanceRandom))
    # What of the sun comes through a leaflet: a little, and yellower than the leaf. None through ribs, dates and dead leaves.
    through = MEL.create_material_expression(g.m, unreal.MaterialExpressionCustom, -300, 500)
    i = unreal.CustomInput()
    i.set_editor_property("input_name", "Uv")
    through.set_editor_property("inputs", [i])
    through.set_editor_property("output_type", cm.F3)
    through.set_editor_property("code", "return Uv.x < 1.0 ? float3(0.030, 0.042, 0.010) : Uv.x < 2.0 ? float3(0.030, 0.020, 0.008) : 0.0;")
    MEL.connect_material_expressions(g.node(unreal.MaterialExpressionTextureCoordinate, coordinate_index=0), "", through, "Uv")
    MEL.connect_material_property(through, "", cm.P.MP_SUBSURFACE_COLOR)
    out["crown"] = g.finish("""FWowSurface S = (FWowSurface)0;
float Kind = floor(Uv.x), Along = frac(Uv.x), Own = frac(Uv.y * 7.31 + Any);
float3 C;
S.Rough = 0.55; S.Spec = 0.35;
if (Kind < 0.5)
{
	// Grey-green with its bloom of wax, each frond a little its own; the tips scorched.
	C = lerp(float3(0.052, 0.080, 0.034), float3(0.092, 0.118, 0.056), Own);
	C = lerp(C, float3(0.075, 0.098, 0.030), 0.5 * Any);
	C = lerp(C, float3(0.230, 0.180, 0.085), smoothstep(0.80, 1.0, Along) * (0.35 + 0.5 * Own));
	C = lerp(C, float3(0.300, 0.230, 0.140), 0.16);
}
else if (Kind < 1.5)
{
	C = lerp(float3(0.26, 0.17, 0.085), float3(0.36, 0.27, 0.16), Own) * lerp(0.75, 1.1, Along);
	S.Rough = 0.9; S.Spec = 0.15;
}
else if (Kind < 2.5)
{
	C = lerp(float3(0.27, 0.24, 0.10), float3(0.12, 0.13, 0.05), smoothstep(0.1, 0.7, Along));
	S.Rough = 0.45;
}
else if (Kind < 3.5)
{
	// Khalal, yellow, on the way to rutab, brown: a bunch is of one age, its dates nearly.
	float Ripe = saturate(frac(Own * 3.7) * 1.3 + (Along - 0.5) * 0.35);
	C = lerp(float3(0.62, 0.32, 0.035), float3(0.18, 0.055, 0.018), smoothstep(0.35, 0.85, Ripe));
	S.Rough = 0.32; S.Spec = 0.5;
}
else
{
	C = float3(0.50, 0.34, 0.09);
	S.Rough = 0.6;
}
S.Color = C; S.Normal = normalize(Nw); S.AO = 1.0;""")
    return out


def main(name, again=False):
    export = os.path.join(REPO, "unreal", "Import", "Cities", name)
    with open(os.path.join(export, "city.json"), encoding="utf-8") as f:
        city = json.load(f)
    actors = unreal.get_editor_subsystem(unreal.EditorActorSubsystem)
    parts = ["PalmTrunk_%d" % s for s in (0, 1)] + ["PalmCrown_%d_%d" % (s, k) for s in (0, 1) for k in (0, 1)]
    have = {p: EAL.load_asset("%s/%s" % (import_desert.HOME, p)) for p in parts if EAL.does_asset_exist("%s/%s" % (import_desert.HOME, p))}
    if again or len(have) < len(parts):
        look = looks(export)
        have = {p: import_desert.mesh(p, look["trunk" if "Trunk" in p else "crown"], thin="Crown" in p) for p in parts}
    rand = random.Random(5)
    stood = 0
    # Where they were put on an earlier run, or else where the painted ones stand.
    places = {s: [t for k in (0, 1) for t in CITY.instances_of(have["PalmCrown_%d_%d" % (s, k)], True)] for s in (0, 1)}
    for s in (0, 1):
        CITY.instances_of(have["PalmTrunk_%d" % s], True)
    for m in city["meshes"]:
        names = [city["materials"][x["material"]].get("name", "") for x in m["sections"]] if m["name"].startswith("Prop_") else []
        for bark, s in KINDS.items():
            if bark in names:
                places[s] += list(CITY.instances_of(EAL.load_asset("/Game/Cities/%s/Meshes/%s" % (name, m["name"])), True))
    actors.destroy_actors([a for a in actors.get_all_level_actors() if str(a.get_folder_path()) == FOLDER])
    for s, at in places.items():
        for t in at:
            # (Each its own way round, about the vertical: no two stand alike.)
            t.rotation = unreal.Rotator(0, 0, rand.uniform(0, 360)).quaternion()
        # (Two of three bear dates.)
        crowns = [[t for i, t in enumerate(at) if (i % 3 == 2) == bool(k)] for k in (0, 1)]
        CITY.scatter(have["PalmTrunk_%d" % s], at, "PalmTrunks_%d" % s, FOLDER, 0.0, False)
        for k in (0, 1):
            CITY.scatter(have["PalmCrown_%d_%d" % (s, k)], crowns[k], "PalmCrowns_%d_%d" % (s, k), FOLDER, 0.0, False)
        stood += len(at)
    say("%d date palms" % stood)


if __name__ == "__main__":
    which = sys.argv[1] if len(sys.argv) > 1 else "riyadh"
    import import_city
    levels = unreal.get_editor_subsystem(unreal.LevelEditorSubsystem)
    levels.load_level(import_city.level_of(which))
    CITY.settle()
    main(which, "shapes" in sys.argv)
    levels.save_current_level()
    say("saved")
