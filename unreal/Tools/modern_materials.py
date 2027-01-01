"""The materials of the modern districts (Tools/modern): the towers' faces, what stands in the streets, the ground.
Their code: Shaders/WowModern.ush. city_materials.instance() asks here for the kinds below."""

import os

import unreal

import city_materials as cm
import town_materials

EAL, MEL = cm.EAL, cm.MEL
KINDS = ("modern_wall", "modern_thing", "modern_floor", "modern_stub", "modern_jet", "modern_sign", "modern_plain")
ASPHALT = "res://assets/textures/aerial_asphalt_01/aerial_asphalt_01_%s_2k.jpg"
SAND = "res://assets/textures/gravelly_sand/gravelly_sand_%s_2k.jpg"


def sheet():
    """What is written and shown in these districts (Tools/modern/signs.swift draws it into Import/Modern)."""
    path = cm.TEXTURES + "/T_ModernSigns"
    source = os.path.join(os.path.dirname(os.path.dirname(os.path.abspath(__file__))), "Import", "Modern", "signs.png")
    if os.path.exists(source) and (not EAL.does_asset_exist(path) or os.path.getmtime(source) > os.path.getmtime(unreal.Paths.convert_relative_path_to_full(unreal.Paths.project_content_dir()) + path[len("/Game/"):] + ".uasset")):
        task = unreal.AssetImportTask()
        for k, v in dict(filename=source, destination_path=cm.TEXTURES, destination_name="T_ModernSigns", automated=True, replace_existing=True, save=False).items():
            task.set_editor_property(k, v)
        cm.TOOLS.import_asset_tasks([task])
        t = EAL.load_asset(path)
        t.set_editor_property("compression_settings", unreal.TextureCompressionSettings.TC_BC7)
        t.set_editor_property("srgb", True)
        EAL.save_loaded_asset(t)
    return EAL.load_asset(path)


class Modern(cm.Graph):
    INCLUDE = "/Project/WowModern.ush"


class Jets(cm.Graph):
    INCLUDE = "/Project/WowJets.ush"


def wall():
    g = Modern("M_ModernWall")
    g.world(eye=True)
    g.vertex_colour()
    g.uv()
    g.uv("Size", 1, slope=False)
    g.picture("weather_tex", cm.weather(), "plain")
    g.colour("glass", (0.07, 0.16, 0.26, 0.6), "RGBA")
    g.colour("frame", (0.4, 0.42, 0.44, 1))
    g.colour("shape", (0, 0.2, 0.06, 0.4), "RGBA")
    g.scalar("warm", 0.5)
    g.night()
    g.weather()
    return g.finish("FWowFront F; F.Glass = glass; F.Frame = frame; F.Shape = shape; F.Warm = warm;\n"
                    "FWowSurface S = WowModernWall(Pw, Pdx, Pdy, Nw, Eye, float4(VRgb, VA), Uv, Uvx, Uvy, Size, F, weather_tex, Night);\nWowRained(S, Nw, Wet, 0.45);")


def thing():
    g = Modern("M_ModernThing")
    g.world(eye=True)
    g.vertex_colour()
    g.uv()
    g.uv("What", 1, slope=False)
    g.add("Tint", g.node(unreal.MaterialExpressionPerInstanceCustomData3Vector, data_index=0, const_default_value=unreal.LinearColor(1, 1, 1, 1)))
    g.picture("weather_tex", cm.weather(), "plain")
    g.picture("sheet_tex", sheet(), "colour")
    g.night()
    g.weather()
    g.add("T", g.node(unreal.MaterialExpressionTime))
    return g.finish("FWowSurface S = WowModernThing(Pw, Pdx, Pdy, Nw, Eye, VRgb, Uv, Uvx, Uvy, What, WowLinear(Tint), weather_tex, sheet_tex, Night, T);\nif (What.x < 3.5 || What.x > 4.5) { WowRained(S, Nw, Wet, 0.4); }")


def floor(repo, export):
    g = Modern("M_ModernFloor")
    g.world(eye=True)
    g.vertex_colour()
    g.uv(slope=False)
    g.uv("What", 1, slope=False)
    g.scalar("one_stuff", -1.0)      # (nought and up: the whole of it is this, whatever its corners say)
    g.picture("weather_tex", cm.weather(), "plain")
    for n, p, k in (("tar", ASPHALT % "diff", "colour"), ("tar_nor", ASPHALT % "nor_gl", "normal"), ("tar_rough", ASPHALT % "rough", "mask"), ("sand", SAND % "diff", "colour"), ("sand_nor", SAND % "nor_gl", "normal")):
        g.picture(n, cm.texture(p, repo, export), k)
    g.weather()
    g.night()
    g.add("T", g.node(unreal.MaterialExpressionTime))
    return g.finish("FWowSurface S = WowModernFloor(Pw, Pdx, Pdy, Nw, Eye, VRgb, Uv, one_stuff > -0.5 ? float2(one_stuff, 0.0) : What, weather_tex, tar, tar_nor, tar_rough, sand, sand_nor, Wet, Rain, T, Night);")


def jet():
    """The fountain's water (Shaders/WowJets.ush): cut out of a tube and moved by the clock."""
    g = Jets("M_ModernJet", blend_mode=unreal.BlendMode.BLEND_MASKED, two_sided=True)
    g.uv("Uv", slope=False)
    g.uv("What", 1, slope=False)
    told = g.node(unreal.MaterialExpressionPerInstanceCustomData3Vector, data_index=0, const_default_value=unreal.LinearColor(0.2, 0, 0, 1))
    clock = g.node(unreal.MaterialExpressionTime)
    g.add("Told", told)
    g.add("Nw", g.node(unreal.MaterialExpressionVertexNormalWS))
    g.add("ToEye", g.node(unreal.MaterialExpressionCameraVectorWS))
    g.add("Any", g.node(unreal.MaterialExpressionPerInstanceRandom))
    g.add("T", clock)
    g.night()
    out = g.finish("float Cut; FWowSurface S = WowJet(Uv, What.y, Told, Nw, ToEye, float2(Any, frac(Any * 7.3)), Night, T, Cut);\n"
                   "OutMask = Cut + (WowHash(Parameters.SvPosition.xy + frac(T) * 61.0) - 0.5) * 0.7;", mask=True)
    up = g.node(unreal.MaterialExpressionTextureCoordinate, coordinate_index=0)
    wind = g.node(unreal.MaterialExpressionCollectionParameter, collection=cm.air())
    wind.set_editor_property("parameter_name", "Wind")
    c = MEL.create_material_expression(g.m, unreal.MaterialExpressionCustom, -300, 700)
    ins = []
    for n in ("Uv", "Told", "T", "Wind"):
        i = unreal.CustomInput()
        i.set_editor_property("input_name", n)
        ins.append(i)
    c.set_editor_property("inputs", ins)
    c.set_editor_property("output_type", cm.F3)
    c.set_editor_property("description", "Danced")
    c.set_editor_property("include_file_paths", [g.INCLUDE])
    c.set_editor_property("code", "return WowJetMoved(Uv.y, Told, T, Wind.xyz);")
    for n, node in (("Uv", up), ("Told", told), ("T", clock), ("Wind", wind)):
        if not MEL.connect_material_expressions(node, "", c, n):
            unreal.log_error("[city] M_ModernJet: %s not connected" % n)
    MEL.connect_material_property(c, "", unreal.MaterialProperty.MP_WORLD_POSITION_OFFSET)
    MEL.recompile_material(g.m)
    EAL.save_loaded_asset(g.m)
    return out


def sign():
    """Shops' boards and the screens on the walls (Shaders/WowSigns.ush)."""
    g = Modern("M_ModernSign")
    g.world(eye=True)
    g.uv()
    told = g.node(unreal.MaterialExpressionPerInstanceCustomData3Vector, data_index=0, const_default_value=unreal.LinearColor(0, 0, 0.1, 1))
    g.add("Told", told)
    g.add("High", g.node(unreal.MaterialExpressionPerInstanceCustomData, data_index=3, const_default_value=0.02))
    g.picture("sheet_tex", sheet(), "colour")
    g.picture("weather_tex", cm.weather(), "plain")
    g.night()
    g.weather()
    g.add("T", g.node(unreal.MaterialExpressionTime))
    return g.finish("FWowSurface S = WowSign(Pw, Nw, Uv, Uvx, Uvy, float4(Told, High), sheet_tex, weather_tex, Night, T);\nWowRained(S, Nw, Wet, 0.3);")


def hexed(text, a=1.0):
    return town_materials.linear([int(text[i:i + 2], 16) / 255.0 for i in (1, 3, 5)])[:3] + [a]


def dress(index, spec, repo, export, folder):
    kind, p = spec["kind"], spec["params"]
    if kind == "modern_wall":
        return cm.dressed(index, spec["name"] + "_" + kind, folder, town_materials.lazy("modern_wall", wall), {"warm": p["warm"]},
                          {"glass": (hexed(p["glass"], p["mirror"]),), "frame": (hexed(p["frame"]),), "shape": ([p["kind"], p["band"], p["mullion"], p["lit"]],)}, {}, repo, export)
    if kind == "modern_floor":
        return cm.dressed(index, kind, folder, town_materials.lazy("modern_floor", lambda: floor(repo, export)), {}, {}, {}, repo, export)
    if kind == "modern_plain":
        # The desert past the city: the sand of its empty plots.
        return cm.dressed(index, kind, folder, town_materials.lazy("modern_floor", lambda: floor(repo, export)), {"one_stuff": 4.0}, {}, {}, repo, export)
    if kind == "modern_sign":
        return cm.dressed(index, kind, folder, town_materials.lazy("modern_sign", sign), {}, {}, {}, repo, export)
    if kind == "modern_jet":
        return cm.dressed(index, kind, folder, town_materials.lazy("modern_jet", jet), {}, {}, {}, repo, export)
    return cm.dressed(index, kind, folder, town_materials.lazy("modern_thing", thing), {}, {}, {}, repo, export)
