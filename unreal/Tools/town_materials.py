"""The materials the other cities need besides Al-Dirah's (city_materials.py): glass towers, water,
tiled roofs, shutters, souq shops, seafronts, trees. Their code: Shaders/WowTowns.ush."""

import os

import unreal

import city_looks
import city_materials as cm

MEL = cm.MEL
EAL = cm.EAL
P = cm.P
TOWN = "/Project/WowTowns.ush"
KINDS = ("terrain", "baghdadi_floor", "gulf_glass", "city_water", "roof_props", "corniche", "souq_shops", "shop_shutters", "tiled_roof", "maghrebi_seafront", "own_tree", "roof_skin")


class Town(cm.Graph):
    """A master whose code is in WowTowns.ush."""

    INCLUDE = TOWN


def lazy(name, make):
    """The master, made the first time it is asked for in a run."""
    if name not in _made:
        _made[name] = make()
    return _made[name]


_made = {}


def noise():
    return unreal.load_asset(cm.TEXTURES + "/T_made_00") or unreal.load_asset(cm.WHITE)


def plain(two_sided):
    g = Town("M_TownPlain" + ("Both" if two_sided else ""), two_sided=two_sided)
    g.uv()
    g.vertex_colour()
    white, flat = unreal.load_asset(cm.WHITE), unreal.load_asset(cm.FLAT)
    g.picture("albedo_tex", white, "colour")
    g.picture("normal_tex", flat, "normal")
    g.picture("rough_tex", noise(), "mask")
    g.colour("tint")
    for n, v in (("linear_vc", 1.0), ("relief", 0.0), ("roughness", 0.85), ("metallic", 0.0), ("has_rough", 0.0)):
        g.scalar(n, v)
    return g.finish("FWowSurface S = WowPlain(Uv, Uvx, Uvy, VRgb, albedo_tex, normal_tex, rough_tex, tint, linear_vc, relief, roughness, metallic, has_rough);", tangent=True)


def roof_things():
    g = Town("M_TownRoofThings", two_sided=True)
    g.world()
    g.vertex_colour()
    g.picture("noise_tex", noise(), "mask")
    g.scalar("roughness", 0.85)
    return g.finish("FWowSurface S = WowRoofThings(Pw, Pdx, Pdy, Nw, VRgb, noise_tex, roughness);")


def corniche():
    g = Town("M_TownCorniche", two_sided=True)
    g.world()
    g.vertex_colour()
    white = unreal.load_asset(cm.WHITE)
    g.picture("pavers", white, "colour")
    g.picture("grain", white, "colour")
    g.colour("means", (0.472, 0.191, 0.331, 0.091), "RGBA")
    for n, v in (("pavers_scale", 0.45), ("grain_scale", 0.35), ("roughness", 0.85)):
        g.scalar(n, v)
    return g.finish("FWowSurface S = WowCorniche(Pw, Pdx, Pdy, Nw, VRgb, pavers, grain, means.xy, means.zw, pavers_scale, grain_scale, roughness);")


def roof_skin():
    g = Town("M_TownRoofSkin")
    g.world()
    g.vertex_colour()
    g.picture("texture_albedo", unreal.load_asset(cm.WHITE), "colour")
    g.colour("tint")
    g.scalar("scale", 0.2)
    g.scalar("roughness", 1.0)
    return g.finish("FWowSurface S = WowRoofSkin(Pw, Pdx, Pdy, Nw, VRgb, texture_albedo, tint, scale, roughness);")


def glass():
    g = Town("M_TownGlass")
    g.world(eye=True)
    g.vertex_colour()
    for n, v in (("glass_col", (0.004, 0.009, 0.012, 1)), ("spandrel_col", (0.018, 0.027, 0.033, 1)), ("frame_col", (0.15, 0.17, 0.2, 1)), ("roof_col", (0.27, 0.26, 0.24, 1)),
                 ("room_col", (1.0, 0.64, 0.26, 1))):
        g.colour(n, v)
    for n, v in (("panel_w", 1.5), ("floor_h", 3.6), ("spandrel", 0.9), ("mullion", 0.08), ("lit_share", 0.35)):
        g.scalar(n, v)
    g.night()
    return g.finish("FWowSurface S = WowGlassTower(Pw, Pdx, Pdy, Nw, Eye, VRgb, glass_col, spandrel_col, frame_col, roof_col, room_col, panel_w, floor_h, spandrel, mullion, lit_share, Night);")


def seafront():
    g = Town("M_TownSeafront", two_sided=True)
    g.world()
    g.vertex_colour()
    white, flat = unreal.load_asset(cm.WHITE), unreal.load_asset(cm.FLAT)
    for n in ("paving", "stone", "rock", "wood"):
        g.picture(n + "_tex", white, "colour")
        g.picture(n + "_nor", flat, "normal")
    g.picture("leaves_tex", white, "colour")
    for n, v in (("metres", (1.5, 2.2, 2.0, 1.2)), ("contrast", (2.6, 1.3, 1.15, 1.3)), ("tone", (2.5, 2.3, 2.45, 2.5))):
        g.colour(n, v, "RGBA")
    for n, v in (("paving_mean", (0.266, 0.236, 0.162, 1)), ("stone_mean", (0.289, 0.235, 0.139, 1)), ("rock_mean", (0.226, 0.141, 0.081, 1)), ("wood_mean", (0.121, 0.09, 0.062, 1)),
                 ("leaves_mean", (0.06, 0.116, 0.02, 1))):
        g.colour(n, v)
    g.scalar("chroma", 0.35)
    return g.finish("FWowSurface S = WowSeafront(Pw, Pdx, Pdy, Nw, float4(VRgb, VA), paving_tex, paving_nor, stone_tex, stone_nor, rock_tex, rock_nor, wood_tex, wood_nor, leaves_tex, "
                    "metres, contrast, tone, paving_mean, stone_mean, rock_mean, wood_mean, leaves_mean, chroma);")


def terrain():
    g = Town("M_TownTerrain")
    g.world()
    white, flat = unreal.load_asset(cm.WHITE), unreal.load_asset(cm.FLAT)
    for n in ("albedo", "town", "rock"):
        g.picture(n + "_tex", white, "colour")
        g.picture(n + "_nor", flat, "normal")
    g.picture("rough_tex", noise(), "mask")
    g.picture("noise_tex", noise(), "mask")
    g.scalar("town_radius", 0.0)
    g.scalar("tile", 2.5)
    return g.finish("FWowSurface S = WowTerrain(Pw, Pdx, Pdy, Nw, albedo_tex, albedo_nor, rough_tex, town_tex, town_nor, rock_tex, rock_nor, noise_tex, town_radius, tile);")


def tree():
    g = Town("M_TownTree", blend_mode=unreal.BlendMode.BLEND_MASKED, two_sided=True, opacity_mask_clip_value=0.45, shading_model=unreal.MaterialShadingModel.MSM_TWO_SIDED_FOLIAGE)
    g.uv()
    g.uv("Shade", 1, slope=False)
    g.add("Nw", g.node(unreal.MaterialExpressionVertexNormalWS))
    g.add("Any", g.node(unreal.MaterialExpressionPerInstanceRandom))
    g.picture("picture", unreal.load_asset(cm.WHITE), "colour")
    through = MEL.create_material_expression(g.m, unreal.MaterialExpressionConstant3Vector, -300, 500)
    through.set_editor_property("constant", unreal.LinearColor(0.10, 0.14, 0.03, 1))
    MEL.connect_material_property(through, "", P.MP_SUBSURFACE_COLOR)
    sway(g)
    return g.finish("""FWowSurface S = (FWowSurface)0;
float4 A = picture.SampleGrad(WOW_CLAMP, Uv, Uvx, Uvy);
bool bLeaf = Uv.x < 0.5 || Uv.y < 0.5;
float2 Dx = Uvx * 1024.0, Dy = Uvy * 1024.0;
float Level = max(0.0, 0.5 * log2(max(max(dot(Dx, Dx), dot(Dy, Dy)), 1e-6)));
S.Color = A.rgb * (0.86 + 0.26 * Any) * lerp(0.42, 1.0, Shade.x) * (bLeaf ? float3(0.72, 0.74, 0.8) : float3(0.58, 0.55, 0.52));
S.Normal = Nw; S.Rough = bLeaf ? 0.6 : 0.92; S.Spec = 0.25; S.AO = lerp(0.6, 1.0, Shade.x);
OutMask = A.a * (1.0 + Level * 0.28);""", mask=True)


def paint():
    """Paint on the road: rubbed away where the wheels go, cracked with the asphalt under it, grey with rubber."""
    g = Town("M_TownPaint", blend_mode=unreal.BlendMode.BLEND_MASKED, opacity_mask_clip_value=0.5)
    g.world()
    g.picture("noise_tex", noise(), "mask")
    g.colour("tint")
    return g.finish("FWowSurface S = WowRoadPaint(Pw, Pdx, Pdy, Nw, noise_tex, tint, OutMask);", mask=True)


def plain_look(index, spec, repo, export, folder):
    """The look of a thing the export has as one plain colour: road paint, and what is coloured by its
    corners (kerbs, ledges, tanks). None: it is neither."""
    p = spec["params"]
    if spec["textures"] or p["transparency"] or p["unlit"] > 0.5 or p["metallic"] > 0.1:
        return None
    r, g, b = p["albedo"][:3]
    if p["vertex_colour"] < 0.5 and not spec.get("name"):
        if 0.55 < p["roughness"] < 0.75 and min(r, g, b) > 0.75:
            return cm.dressed(index, "standard", folder, lazy("paint", paint), {}, {"tint": (linear([r, g, b]),)}, {}, repo, export)
    if p["vertex_colour"] > 0.5 and p["roughness"] >= 0.75 and min(r, g, b) > 0.95:
        return cm.dressed(index, "standard", folder, lazy("roof_things", roof_things), {"roughness": p["roughness"]}, {}, {}, repo, export)
    return None


def sway(g):
    """The crown in the wind, most at the leaves (the second places' v)."""
    c = MEL.create_material_expression(g.m, unreal.MaterialExpressionCustom, -300, 700)
    ins = []
    for n in ("At", "Loose", "T"):
        i = unreal.CustomInput()
        i.set_editor_property("input_name", n)
        ins.append(i)
    c.set_editor_property("inputs", ins)
    c.set_editor_property("output_type", cm.F3)
    c.set_editor_property("code", "float3 W = At * 0.01; float Gust = 0.6 + 0.4 * sin(T * 0.45 + W.y * 0.05);\n"
                          "return float3(cos(T * 1.1 + W.x * 0.7), sin(T * 1.3 + W.y * 0.6 + W.z * 0.8), 0.4 * sin(T * 2.1 + W.x * 1.1)) * 9.0 * Loose.y * Loose.y * Gust;")
    where = g.node(unreal.MaterialExpressionWorldPosition, world_position_shader_offset=unreal.WorldPositionIncludedOffsets.WPT_EXCLUDE_ALL_SHADER_OFFSETS)
    for n, node in (("At", where), ("Loose", g.node(unreal.MaterialExpressionTextureCoordinate, coordinate_index=1)), ("T", g.node(unreal.MaterialExpressionTime))):
        MEL.connect_material_expressions(node, "", c, n)
    MEL.connect_material_property(c, "", P.MP_WORLD_POSITION_OFFSET)


def water():
    """Single layer water: seen into, mirrored, lit through. (Not a Nanite mesh: Fill leaves it out.)"""
    path = cm.MASTERS + "/M_TownWater"
    m = EAL.load_asset(path) if EAL.does_asset_exist(path) else cm.TOOLS.create_asset("M_TownWater", cm.MASTERS, unreal.Material, unreal.MaterialFactoryNew())
    m.set_editor_property("shading_model", unreal.MaterialShadingModel.MSM_DEFAULT_LIT)
    MEL.delete_all_material_expressions(m)
    m.set_editor_property("tangent_space_normal", False)
    y = [-700]

    def node(cls, x=-1000, **props):
        y[0] += 90
        n = MEL.create_material_expression(m, cls, x, y[0])
        for k, v in props.items():
            n.set_editor_property(k, v)
        return n

    where = node(unreal.MaterialExpressionWorldPosition)
    dx, dy = node(unreal.MaterialExpressionDDX, -800), node(unreal.MaterialExpressionDDY, -800)
    MEL.connect_material_expressions(where, "", dx, "")
    MEL.connect_material_expressions(where, "", dy, "")
    mask = unreal.MaterialSamplerType.SAMPLERTYPE_MASKS
    white = noise()
    pins = [("Pw", where, ""), ("Pdx", dx, ""), ("Pdy", dy, ""), ("T", node(unreal.MaterialExpressionTime), ""),
            ("ripples", node(unreal.MaterialExpressionTextureObjectParameter, parameter_name="ripples", texture=white, sampler_type=mask), ""),
            ("shore_tex", node(unreal.MaterialExpressionTextureObjectParameter, parameter_name="shore_tex", texture=white, sampler_type=mask), ""),
            ("shore_rect", node(unreal.MaterialExpressionVectorParameter, parameter_name="shore_rect", default_value=unreal.LinearColor(0, 0, 0, 0)), "RGBA"),
            ("shore_reach", node(unreal.MaterialExpressionScalarParameter, parameter_name="shore_reach", default_value=24.0), ""),
            ("deep", node(unreal.MaterialExpressionVectorParameter, parameter_name="deep", default_value=unreal.LinearColor(0.03, 0.12, 0.15, 1)), ""),
            ("bank", node(unreal.MaterialExpressionVectorParameter, parameter_name="bank", default_value=unreal.LinearColor(0.2, 0.36, 0.33, 1)), ""),
            ("ripple_scale", node(unreal.MaterialExpressionScalarParameter, parameter_name="ripple_scale", default_value=0.22), ""),
            ("ripple_strength", node(unreal.MaterialExpressionScalarParameter, parameter_name="ripple_strength", default_value=0.45), "")]

    def custom(code, wires, kind, outs=(), at=0):
        c = MEL.create_material_expression(m, unreal.MaterialExpressionCustom, -300, at)
        c.set_editor_property("output_type", kind)
        c.set_editor_property("include_file_paths", [TOWN])
        ins = []
        for n, _, _ in wires:
            i = unreal.CustomInput()
            i.set_editor_property("input_name", n)
            ins.append(i)
        c.set_editor_property("inputs", ins)
        made = []
        for n, k in outs:
            o = unreal.CustomOutput()
            o.set_editor_property("output_name", n)
            o.set_editor_property("output_type", k)
            made.append(o)
        c.set_editor_property("additional_outputs", made)
        c.set_editor_property("code", code)
        for n, src, pin in wires:
            if not MEL.connect_material_expressions(src, pin, c, n):
                unreal.log_error("[town] water: %s not connected" % n)
        return c

    c = custom("FWowWater W = WowWaterAt(Pw, Pdx, Pdy, Eye, T, ripples, shore_tex, shore_rect, shore_reach, deep, bank, ripple_scale, ripple_strength);\n"
               "OutScatter = W.Scatter; OutAbsorb = W.Absorb; OutFoam = W.Foam; OutRough = lerp(W.Rough, 0.8, W.Foam); return W.Normal;",
               pins + [("Eye", node(unreal.MaterialExpressionCameraPositionWS), "")], cm.F3, (("OutScatter", cm.F3), ("OutAbsorb", cm.F3), ("OutFoam", cm.F1), ("OutRough", cm.F1)))
    MEL.connect_material_property(c, "return", P.MP_NORMAL)
    MEL.connect_material_property(c, "OutRough", P.MP_ROUGHNESS)
    MEL.connect_material_property(c, "OutFoam", P.MP_OPACITY)
    white3 = MEL.create_material_expression(m, unreal.MaterialExpressionConstant3Vector, -300, 420)
    white3.set_editor_property("constant", unreal.LinearColor(0.72, 0.75, 0.72, 1))
    MEL.connect_material_property(white3, "", P.MP_BASE_COLOR)
    spec = MEL.create_material_expression(m, unreal.MaterialExpressionConstant, -300, 520)
    spec.set_editor_property("r", 0.255)
    MEL.connect_material_property(spec, "", P.MP_SPECULAR)
    out = MEL.create_material_expression(m, unreal.MaterialExpressionSingleLayerWaterMaterialOutput, 0, 600)
    MEL.connect_material_expressions(c, "OutScatter", out, "ScatteringCoefficients")
    MEL.connect_material_expressions(c, "OutAbsorb", out, "AbsorptionCoefficients")
    g = MEL.create_material_expression(m, unreal.MaterialExpressionConstant, -300, 700)
    g.set_editor_property("r", 0.35)
    MEL.connect_material_expressions(g, "", out, "PhaseG")
    # Off the bank the surface stands a hand higher than the flat ground under it.
    vc = node(unreal.MaterialExpressionVertexColor)
    lift = custom("float D = WowShore(shore_tex, WowPoint(Pw).xz, shore_rect, shore_reach);\nreturn float3(0, 0, VRgb.r > 0.5 ? 100.0 * rise * smoothstep(0.0, ramp, D) : 0.0);",
                  [("Pw", node(unreal.MaterialExpressionWorldPosition, world_position_shader_offset=unreal.WorldPositionIncludedOffsets.WPT_EXCLUDE_ALL_SHADER_OFFSETS), ""), ("VRgb", vc, "")] + pins[5:8]
                  + [("rise", node(unreal.MaterialExpressionScalarParameter, parameter_name="rise", default_value=0.26), ""),
                     ("ramp", node(unreal.MaterialExpressionScalarParameter, parameter_name="ramp", default_value=6.0), "")], cm.F3, at=900)
    MEL.connect_material_property(lift, "", P.MP_WORLD_POSITION_OFFSET)
    # (Last: without its output node the shading model does not compile.)
    m.set_editor_property("shading_model", unreal.MaterialShadingModel.MSM_SINGLE_LAYER_WATER)
    for e in MEL.recompile_material(m) or []:
        unreal.log_error("[town] water: %s" % e)
    EAL.save_loaded_asset(m)
    return m


def linear(v):
    return [x / 12.92 if x <= 0.04045 else ((x + 0.055) / 1.055) ** 2.4 for x in v[:3]] + [1.0]


def dress(index, spec, repo, export, folder):
    """The instance for one of KINDS."""
    kind, p, t = spec["kind"], spec["params"], dict(spec["textures"])
    scalars, vectors = {}, {}
    if kind == "gulf_glass":
        parent = lazy("glass", glass)
        vectors = {n: linear(p[n]) for n in ("glass_col", "spandrel_col", "frame_col", "roof_col", "room_col") if n in p}
        scalars = {n: p[n] for n in ("panel_w", "floor_h", "spandrel", "mullion", "lit_share") if n in p}
    elif kind == "city_water":
        parent = lazy("water", water)
        deep, bank, _ = city_looks.WATER.get(os.path.basename(os.path.normpath(export)), (None, None, None))
        vectors = {"deep": linear(deep or p["deep"]), "bank": linear(bank or p["bank"]), "shore_rect": p["shore_rect"] if t.get("shore_tex") else [0, 0, 0, 0]}
        scalars = {n: p[n] for n in ("shore_reach", "ripple_scale", "ripple_strength", "rise", "ramp") if n in p}
    elif kind == "roof_props":
        parent = lazy("roof_things", roof_things)
        scalars = {"roughness": p.get("roughness", 0.85)}
    elif kind == "corniche":
        parent = lazy("corniche", corniche)
        vectors = {"means": list(p["pavers_mean"]) + list(p["grain_mean"])}
        scalars = {n: p[n] for n in ("pavers_scale", "grain_scale", "roughness") if n in p}
    elif kind == "roof_skin":
        parent = lazy("roof_skin", roof_skin)
        vectors = {"tint": p.get("albedo", [1, 1, 1, 1])}
        scalars = {"scale": p["uv1_scale"][0], "roughness": p.get("roughness", 1.0)}
    elif kind == "maghrebi_seafront":
        parent = lazy("seafront", seafront)
        vectors = {n: p[n] for n in ("metres", "contrast", "tone") if n in p}
        vectors.update({n: list(p[n])[:3] + [1.0] for n in ("paving_mean", "stone_mean", "rock_mean", "wood_mean", "leaves_mean") if n in p})
        scalars = {"chroma": p.get("chroma", 0.35)}
    elif kind == "terrain":
        parent = lazy("terrain", terrain)
        scalars = {n: p[n] for n in ("town_radius", "tile")}
        t = {"albedo_tex": t.get("albedo_tex"), "albedo_nor": t.get("normal_tex"), "rough_tex": t.get("rough_tex"), "town_tex": t.get("town_albedo"), "town_nor": t.get("town_normal"),
             "rock_tex": t.get("rock_albedo"), "rock_nor": t.get("rock_normal")}
        t = {k: v for k, v in t.items() if v}
    elif kind == "own_tree":
        parent = lazy("tree", tree)
    else:
        both = kind == "souq_shops"
        if kind == "baghdadi_floor":
            t, p = {"texture_albedo": t.get("tiles")}, {"roughness": 0.45}
        parent = lazy("plain%d" % both, lambda: plain(both))
        rough = t.get("texture_roughness")
        t = {"albedo_tex": t.get("texture_albedo"), "normal_tex": t.get("texture_normal"), "rough_tex": rough}
        scalars = {"linear_vc": 0.0 if both else 1.0, "relief": p.get("normal_scale", 1.0) if t["normal_tex"] else 0.0, "roughness": p.get("roughness", 0.85), "metallic": p.get("metallic", 0.0),
                   "has_rough": 1.0 if rough else 0.0}
    return cm.dressed(index, kind, folder, parent, scalars, {k: (v, "raw") for k, v in vectors.items()}, t, repo, export)
