"""The city's materials in Unreal, from what Tools/godot/export_city_raw.gd wrote of them.
A few master materials (their code: Shaders/WowCity.ush), and one instance for each of the district's
materials, with its own textures and numbers. Used by import_city.py, inside the editor."""

import json
import os

import unreal

MEL = unreal.MaterialEditingLibrary
EAL = unreal.EditorAssetLibrary
TOOLS = unreal.AssetToolsHelpers.get_asset_tools()
MASTERS = "/Game/Cities/Materials"
TEXTURES = "/Game/Cities/Textures"
F1, F2, F3, F4 = (unreal.CustomMaterialOutputType.CMOT_FLOAT1, unreal.CustomMaterialOutputType.CMOT_FLOAT2,
                  unreal.CustomMaterialOutputType.CMOT_FLOAT3, unreal.CustomMaterialOutputType.CMOT_FLOAT4)
P = unreal.MaterialProperty
NORMALS = ("nor_gl", "_nor_", "normal")
MASKS = ("_rough_", "_ao_", "_arm_", "_mre_", "made_00", "shop_depth", "made_03", "made_04")


def role(path):
    name = os.path.basename(path).lower()
    if any(k in name for k in NORMALS):
        return "normal"
    return "mask" if any(k in name for k in MASKS) else "colour"


SLOT_MASKS = ("noise_tex", "wear_tex", "shop_depth", "ripples", "shore_tex")


def texture(path, repo, export, slot=""):
    """The picture as an asset (made once): normals and masks are not colours. One the export drew
    (not the game's own file) is its district's, and what it is goes by where it is used."""
    own = not path.startswith("res://")
    source = os.path.join(export, path) if own else os.path.join(repo, path[6:])
    town = os.path.basename(os.path.normpath(export))
    name = "T_" + (town + "_" if own and town != "riyadh" else "") + os.path.splitext(os.path.basename(source))[0].replace("-", "_")
    asset = "%s/%s" % (TEXTURES, name)
    if EAL.does_asset_exist(asset):
        return EAL.load_asset(asset)
    if not os.path.exists(source):
        unreal.log_warning("[city] no picture %s" % source)
        return None
    task = unreal.AssetImportTask()
    for k, v in dict(filename=source, destination_path=TEXTURES, destination_name=name, automated=True, replace_existing=True, save=False).items():
        task.set_editor_property(k, v)
    TOOLS.import_asset_tasks([task])
    t = EAL.load_asset(asset)
    if t is None:
        return None
    kind = role(source)
    if own and town != "riyadh":
        kind = "mask" if slot in SLOT_MASKS or "rough" in slot else "colour"
    if kind == "normal":
        t.set_editor_property("compression_settings", unreal.TextureCompressionSettings.TC_NORMALMAP)
        t.set_editor_property("srgb", False)
    elif kind == "mask":
        t.set_editor_property("compression_settings", unreal.TextureCompressionSettings.TC_MASKS)
        t.set_editor_property("srgb", False)
    if "shop_depth" in asset or slot == "shop_depth":
        t.set_editor_property("filter", unreal.TextureFilter.TF_NEAREST)
    t.set_editor_property("virtual_texture_streaming", False)
    EAL.save_loaded_asset(t)
    return t


def night():
    """How far on the night is, 0 to 1: set by the game's clock (UWowFxSubsystem::StepSun)."""
    path = MASTERS + "/MPC_City"
    if EAL.does_asset_exist(path):
        return EAL.load_asset(path)
    c = TOOLS.create_asset("MPC_City", MASTERS, unreal.MaterialParameterCollection, unreal.MaterialParameterCollectionFactoryNew())
    p = unreal.CollectionScalarParameter()
    p.set_editor_property("parameter_name", "Night")
    p.set_editor_property("default_value", 0.0)
    c.set_editor_property("scalar_parameters", [p])
    EAL.save_loaded_asset(c)
    return c


def weather():
    """How wet it is, how hard it rains (made by import_fx.py, set by UWowFxSubsystem::StepRain)."""
    path = "/Game/Fx/MPC_Weather"
    if EAL.does_asset_exist(path):
        return EAL.load_asset(path)
    unreal.log_warning("[city] no %s: the rain will not wet the city (run import_fx.py first)" % path)
    return None


class Graph:
    """One master material: a Custom node that calls into WowCity.ush, its inputs, its outputs."""

    INCLUDE = "/Project/WowCity.ush"

    def __init__(self, name, **props):
        path = "%s/%s" % (MASTERS, name)
        self.m = EAL.load_asset(path) if EAL.does_asset_exist(path) else TOOLS.create_asset(name, MASTERS, unreal.Material, unreal.MaterialFactoryNew())
        MEL.delete_all_material_expressions(self.m)
        for k, v in props.items():
            self.m.set_editor_property(k, v)
        self.y = -600
        self.inputs = []

    def node(self, cls, **props):
        self.y += 90
        n = MEL.create_material_expression(self.m, cls, -900, self.y)
        for k, v in props.items():
            n.set_editor_property(k, v)
        return n

    def add(self, name, node, pin=""):
        self.inputs.append((name, node, pin))
        return node

    def scalar(self, name, value):
        return self.add(name, self.node(unreal.MaterialExpressionScalarParameter, parameter_name=name, default_value=value))

    def colour(self, name, value=(1, 1, 1, 1), pin=""):
        return self.add(name, self.node(unreal.MaterialExpressionVectorParameter, parameter_name=name, default_value=unreal.LinearColor(*value)), pin)

    def picture(self, name, default, kind):
        t = {"normal": unreal.MaterialSamplerType.SAMPLERTYPE_NORMAL, "mask": unreal.MaterialSamplerType.SAMPLERTYPE_MASKS}.get(kind, unreal.MaterialSamplerType.SAMPLERTYPE_COLOR)
        return self.add(name, self.node(unreal.MaterialExpressionTextureObjectParameter, parameter_name=name, texture=default, sampler_type=t))

    def slope(self, name, source, pin=""):
        """Its change across and down the screen, worked out by the material compiler (Nanite needs that)."""
        for axis, cls in (("x", unreal.MaterialExpressionDDX), ("y", unreal.MaterialExpressionDDY)):
            d = self.node(cls)
            MEL.connect_material_expressions(source, pin, d, "")
            self.add(name + axis, d)

    def world(self, normal=True, eye=False):
        p = self.add("Pw", self.node(unreal.MaterialExpressionWorldPosition))
        self.slope("Pd", p)
        if normal:
            self.add("Nw", self.node(unreal.MaterialExpressionVertexNormalWS))
        if eye:
            self.add("Eye", self.node(unreal.MaterialExpressionCameraPositionWS))

    def vertex_colour(self, slope=False):
        n = self.node(unreal.MaterialExpressionVertexColor)
        self.add("VRgb", n)
        self.add("VA", n, "A")
        if slope:
            self.slope("Vd", n)

    def uv(self, name="Uv", index=0, slope=True):
        n = self.add(name, self.node(unreal.MaterialExpressionTextureCoordinate, coordinate_index=index))
        if slope:
            self.slope(name, n)

    def night(self):
        n = self.node(unreal.MaterialExpressionCollectionParameter, collection=night())
        n.set_editor_property("parameter_name", "Night")
        self.add("Night", n)

    def weather(self):
        c = weather()
        for name in ("Wet", "Rain"):
            n = self.node(unreal.MaterialExpressionCollectionParameter, collection=c) if c else self.node(unreal.MaterialExpressionConstant, r=0.0)
            if c:
                n.set_editor_property("parameter_name", name)
            self.add(name, n)

    def finish(self, code, tangent=False, mask=False, metal=True, spec=True):
        c = MEL.create_material_expression(self.m, unreal.MaterialExpressionCustom, -300, 0)
        c.set_editor_property("output_type", F3)
        c.set_editor_property("description", self.m.get_name())
        c.set_editor_property("include_file_paths", [self.INCLUDE])
        ins = []
        for name, _, _ in self.inputs:
            i = unreal.CustomInput()
            i.set_editor_property("input_name", name)
            ins.append(i)
        c.set_editor_property("inputs", ins)
        outs = []
        for name, kind in (("OutNormal", F3), ("OutGlow", F3), ("OutRough", F1), ("OutMetal", F1), ("OutSpec", F1), ("OutAO", F1), ("OutMask", F1)):
            o = unreal.CustomOutput()
            o.set_editor_property("output_name", name)
            o.set_editor_property("output_type", kind)
            outs.append(o)
        c.set_editor_property("additional_outputs", outs)
        c.set_editor_property("code", "OutMask = 1;\n" + code + "\nOutNormal = S.Normal; OutGlow = S.Glow; OutRough = S.Rough; OutMetal = S.Metal; OutSpec = S.Spec; OutAO = S.AO;\nreturn S.Color;")
        for name, node, pin in self.inputs:
            if not MEL.connect_material_expressions(node, pin, c, name):
                unreal.log_error("[city] %s: input %s not connected" % (self.m.get_name(), name))
        self.m.set_editor_property("tangent_space_normal", tangent)
        wires = [("return", P.MP_BASE_COLOR), ("OutNormal", P.MP_NORMAL), ("OutGlow", P.MP_EMISSIVE_COLOR), ("OutRough", P.MP_ROUGHNESS), ("OutMetal", P.MP_METALLIC),
                 ("OutSpec", P.MP_SPECULAR), ("OutAO", P.MP_AMBIENT_OCCLUSION)]
        if mask:
            wires.append(("OutMask", P.MP_OPACITY_MASK))
        for pin, prop in wires:
            if not MEL.connect_material_property(c, pin, prop):
                unreal.log_error("[city] %s: output %s not connected" % (self.m.get_name(), pin))
        for usage in (unreal.MaterialUsage.MATUSAGE_NANITE, unreal.MaterialUsage.MATUSAGE_INSTANCED_STATIC_MESHES):
            MEL.set_base_material_usage(self.m, usage, True)
        errors = MEL.recompile_material(self.m)
        for e in errors or []:
            unreal.log_error("[city] %s: %s" % (self.m.get_name(), e))
        EAL.save_loaded_asset(self.m)
        return self.m


FLAT = "/Engine/EngineMaterials/DefaultNormal"
WHITE = "/Engine/EngineResources/WhiteSquareTexture"


def is_lamp(spec):
    """The street lamps' and lanterns' material (city_map.gd _lamp_material): plain, with a glow of its own colour."""
    glow = spec["params"].get("emission") or [0]
    return spec["kind"] == "standard" and max(glow[:3]) > 0.5 and "made_0" in str(spec["textures"].get("albedo_tex")) and "metal_tex" in spec["textures"]


def lamp():
    g = Graph("M_CityLamp")
    g.uv(slope=False)
    g.colour("flame", (9.0, 5.4, 2.7, 1.0))
    g.night()
    return g.finish("FWowSurface S = WowLamp(Uv, float3(0, 0, 1), flame, Night);", tangent=True)


def lamp_looks(name, repo):
    """The lamps' material by itself, for a district already imported."""
    export = os.path.join(repo, "unreal", "Import", "Cities", name)
    with open(os.path.join(export, "city.json"), encoding="utf-8") as f:
        looks = json.load(f)["materials"]
    made = {"M_CityLamp": lamp()}
    return [instance(i, m, made, repo, export, "/Game/Cities/%s/Materials" % name) for i, m in enumerate(looks) if is_lamp(m)]


MASTER_NAMES = {"building": "M_CityWall", "ground": "M_CityGround", "openings": "M_CityOpenings", "own_wares": "M_CityWares", "own_car": "M_CityCar", "skyline": "M_CitySkyline",
                "lit_windows": "M_CityLitWindow", "haven": "M_CityHaven", "grass": "M_CityPlant", "M_CityLamp": "M_CityLamp", "M_CityBox": "M_CityBox",
                "M_CityProp": "M_CityProp", "M_CityCut": "M_CityCut", "M_CityLeaf": "M_CityLeaf", "M_CityPatch": "M_CityPatch"}


def made_before():
    """The masters as they are, made with Al-Dirah's (None: not made yet)."""
    out = {k: EAL.load_asset("%s/%s" % (MASTERS, n)) for k, n in MASTER_NAMES.items() if EAL.does_asset_exist("%s/%s" % (MASTERS, n))}
    return out if len(out) == len(MASTER_NAMES) else None


def leaves_in_wind(g):
    """Fronds bent by a storm's wind, the tips most (the game lets them move only then: UWowFxSubsystem::StepPalms)."""
    c = weather()
    if c is None:
        return
    wind = g.node(unreal.MaterialExpressionCollectionParameter, collection=c)
    wind.set_editor_property("parameter_name", "Wind")
    bend = MEL.create_material_expression(g.m, unreal.MaterialExpressionCustom, -300, 700)
    parts = (("Mine", g.node(unreal.MaterialExpressionLocalPosition)), ("At", g.node(unreal.MaterialExpressionWorldPosition, world_position_shader_offset=unreal.WorldPositionIncludedOffsets.WPT_EXCLUDE_ALL_SHADER_OFFSETS)),
             ("Wind", wind), ("T", g.node(unreal.MaterialExpressionTime)))
    ins = []
    for n, _ in parts:
        i = unreal.CustomInput()
        i.set_editor_property("input_name", n)
        ins.append(i)
    bend.set_editor_property("inputs", ins)
    bend.set_editor_property("output_type", F3)
    bend.set_editor_property("include_file_paths", ["/Project/WowCity.ush"])
    bend.set_editor_property("code", "return WowFrond(Mine, At, Wind.xy, T);")
    for n, node in parts:
        if not MEL.connect_material_expressions(node, "", bend, n):
            unreal.log_error("[city] M_CityLeaf: %s not connected" % n)
    MEL.connect_material_property(bend, "", P.MP_WORLD_POSITION_OFFSET)


def masters(pick):
    """`pick(kind, name)`: a district texture to stand in the master (every instance sets its own)."""
    flat, white = unreal.load_asset(FLAT), unreal.load_asset(WHITE)   # (the engine's own)
    out = {}

    g = Graph("M_CityWall")
    g.world()
    g.vertex_colour()
    for n, k in (("albedo_tex", "colour"), ("normal_tex", "normal"), ("rough_tex", "mask"), ("ao_tex", "mask"), ("sand_tex", "colour"),
                 ("brick_tex", "colour"), ("brick_normal_tex", "normal"), ("wear_tex", "mask")):
        g.picture(n, pick("building", n), k)
    g.colour("tint")
    for n, v in (("metres", 2.2), ("worn", 0.0), ("whitewash", 0.0), ("streaks", 0.3), ("chroma_sun", 1.0), ("sand_settle", 1.0), ("relief", 1.4), ("ashlar", 0.0), ("patch_shift", 0.0),
                 ("second_look", 0.8), ("wear_metres", 11.0)):
        g.scalar(n, v)
    g.weather()
    g.colour("roof_tint")
    g.colour("brick_tint", (0.88, 0.88, 0.88, 1))
    out["building"] = g.finish("FWowSurface S = WowWall(Pw, Pdx, Pdy, Nw, float4(VRgb, VA), albedo_tex, normal_tex, rough_tex, ao_tex, sand_tex, brick_tex, brick_normal_tex, wear_tex, "
                               "tint, metres, worn, whitewash, streaks, chroma_sun, sand_settle, relief, ashlar, roof_tint, brick_tint, patch_shift, second_look, wear_metres);\nWowRained(S, Nw, Wet, 1.0);")

    g = Graph("M_CityGround")
    g.world(normal=False, eye=True)
    for n, k in (("albedo_tex", "colour"), ("normal_tex", "normal"), ("rough_tex", "mask"), ("sand_tex", "colour"), ("noise_tex", "mask")):
        g.picture(n, pick("ground", n), k)
    g.colour("tint")
    for n, v in (("metres", 2.0), ("sand_amount", 0.0), ("stain_amount", 0.0), ("variety", 0.0), ("desert", 0.0), ("pale", 0.0)):
        g.scalar(n, v)
    g.weather()
    out["ground"] = g.finish("FWowSurface S = WowGround(Pw, Pdx, Pdy, Eye, albedo_tex, normal_tex, rough_tex, sand_tex, noise_tex, tint, metres, sand_amount, stain_amount, variety, desert, pale);\n"
                             "float2 Pm = WowPoint(Pw).xz;\n"
                             "float Low = Wet > 0.001 ? noise_tex.SampleLevel(WOW_WRAP, Pm / 11.0 + 0.23, 0).r * 0.72 + noise_tex.SampleLevel(WOW_WRAP, Pm / 2.7 + 0.61, 0).r * 0.28 : 0.0;\n"
                             "WowRainedGround(S, Pw, Eye, Wet, Rain, View.GameTime, Low, 1.0 - saturate(desert + sand_amount * 0.6));")

    g = Graph("M_CityOpenings")
    g.world(eye=True)
    g.vertex_colour(slope=True)
    g.uv(slope=False)
    g.uv("Size", 1, slope=False)
    for n, k in (("wood_tex", "colour"), ("wood_rough", "mask"), ("noise_tex", "mask"), ("door_tex", "colour"), ("door_rough", "mask"), ("door_ao", "mask"),
                 ("shutter_tex", "colour"), ("shutter_rough", "mask"), ("shutter_ao", "mask"), ("details", "colour"), ("shop_rooms", "colour"), ("shop_depth", "mask")):
        g.picture(n, pick("openings", n), k)
    g.night()
    g.weather()
    out["openings"] = g.finish("FWowSurface S = WowOpening(Pw, Pdx, Pdy, Nw, Eye, float4(VRgb, VA), float4(Vdx.xy, Vdy.xy), Uv, Size, wood_tex, wood_rough, noise_tex, door_tex, door_rough, door_ao, "
                               "shutter_tex, shutter_rough, shutter_ao, details, shop_rooms, shop_depth, Night);\nWowRained(S, Nw, Wet, VA < 0.37 ? 0.0 : 0.5);")

    g = Graph("M_CityWares")
    g.world(eye=True)
    g.vertex_colour()
    g.uv()
    g.uv("Shade", 1, slope=False)
    for n, k in (("wares", "colour"), ("shop_rooms", "colour"), ("shop_depth", "mask")):
        g.picture(n, pick("own_wares", n), k)
    out["own_wares"] = g.finish("FWowSurface S = WowWares(Pw, Pdx, Pdy, Nw, Eye, float4(VRgb, VA), Uv, Uvx, Uvy, Shade, wares, shop_rooms, shop_depth);")

    # The plain props: a picture on their own places, solid, cut out, or thinning at the edge.
    body = """FWowSurface S = (FWowSurface)0;
float2 At = Uv * uv_scale; float2 Gx = Uvx * uv_scale, Gy = Uvy * uv_scale;
float4 A = albedo_tex.SampleGrad(WOW_WRAP, At, Gx, Gy);
float3 V = float3(VRgb) * Inst;
S.Color = A.rgb * tint * lerp(1.0, WowLinear(V), vertex_colour);
float2 B = normal_tex.SampleGrad(WOW_WRAP, At, Gx, Gy).rg * 2.0 - 1.0; B.y = -B.y;
S.Normal = float3(B, sqrt(saturate(1.0 - dot(B, B))));
float3 R = rough_tex.SampleGrad(WOW_WRAP, At, Gx, Gy).rgb;
S.Rough = lerp(roughness, lerp(R.r, R.g, is_arm), has_rough);
S.Metal = lerp(metallic, R.b, is_arm * has_rough);
S.AO = lerp(1.0, R.r, is_arm * has_rough);
S.Spec = specular;
S.Glow = S.Color * glow;
"""
    kinds = {
        "M_CityProp": ({}, ""),
        "M_CityCut": (dict(blend_mode=unreal.BlendMode.BLEND_MASKED, two_sided=True, opacity_mask_clip_value=0.4), "OutMask = A.a;"),
        "M_CityLeaf": (dict(blend_mode=unreal.BlendMode.BLEND_MASKED, two_sided=True, opacity_mask_clip_value=0.4, shading_model=unreal.MaterialShadingModel.MSM_TWO_SIDED_FOLIAGE), "OutMask = A.a;"),
        # (Patches of sand and dirt lying on the ground: their edges broken up, which reads better than faded.)
        "M_CityPatch": (dict(blend_mode=unreal.BlendMode.BLEND_MASKED, opacity_mask_clip_value=0.5), "OutMask = VA * A.a * lerp(0.6, 1.6, WowHash(floor(Uv * 97.0)));"),
    }
    for name, (props, extra) in kinds.items():
        g = Graph(name, **props)
        g.vertex_colour()
        g.uv()
        inst = g.node(unreal.MaterialExpressionPerInstanceCustomData3Vector, data_index=0, const_default_value=unreal.LinearColor(1, 1, 1, 1))
        g.add("Inst", inst)
        g.picture("albedo_tex", white, "colour")
        g.picture("normal_tex", flat, "normal")
        g.picture("rough_tex", pick("standard", "rough_tex"), "mask")
        g.colour("tint")
        for n, v in (("uv_scale", 1.0), ("vertex_colour", 0.0), ("roughness", 0.8), ("metallic", 0.0), ("has_rough", 0.0), ("is_arm", 0.0), ("specular", 0.4), ("glow", 0.0)):
            g.scalar(n, v)
        if name == "M_CityLeaf":
            # Sunlight through the fronds.
            through = MEL.create_material_expression(g.m, unreal.MaterialExpressionConstant3Vector, -300, 500)
            through.set_editor_property("constant", unreal.LinearColor(0.12, 0.17, 0.03, 1))
            MEL.connect_material_property(through, "", P.MP_SUBSURFACE_COLOR)
            leaves_in_wind(g)
        g.weather()
        out[name] = g.finish(body + "WowRained(S, float3(0, 0, 0.35), Wet, lerp(0.7, 0.2, max(metallic, S.Metal)));\n" + extra, tangent=True, mask=bool(extra))

    g = Graph("M_CityBox")
    g.world()
    g.picture("albedo_tex", pick("standard", "albedo_tex"), "colour")
    g.picture("normal_tex", flat, "normal")
    g.picture("rough_tex", pick("standard", "rough_tex"), "mask")
    g.colour("tint")
    g.scalar("scale", 0.5)
    g.scalar("relief", 1.0)
    g.weather()
    out["M_CityBox"] = g.finish("FWowSurface S = WowBox(Pw, Pdx, Pdy, Nw, albedo_tex, normal_tex, rough_tex, tint, scale, relief);\nWowRained(S, Nw, Wet, 0.8);")

    g = Graph("M_CityCar")
    g.uv()
    g.uv("Shade", 1, slope=False)
    g.add("Nw", g.node(unreal.MaterialExpressionVertexNormalWS))
    g.add("Inst", g.node(unreal.MaterialExpressionPerInstanceCustomData3Vector, data_index=0, const_default_value=unreal.LinearColor(.8, .8, .8, 1)))
    g.add("Any", g.node(unreal.MaterialExpressionPerInstanceRandom))
    for n, k in (("diff", "colour"), ("mre", "mask"), ("nor", "normal")):
        g.picture(n, pick("own_car", n), k)
    g.weather()
    out["own_car"] = g.finish("""FWowSurface S = (FWowSurface)0;
float4 D = diff.SampleGrad(WOW_CLAMP, Uv, Uvx, Uvy);
float3 M = mre.SampleGrad(WOW_CLAMP, Uv, Uvx, Uvy).rgb;
float Film = saturate(pow(saturate(Nw.z), 2.0) * 0.35 * (0.3 + 1.1 * Any)) * Shade.x;
Film *= 1.0 - Wet;   // (the rain washes the dust off)
S.Color = lerp(D.rgb * lerp(1.0, WowLinear(Inst), D.a), float3(0.27, 0.196, 0.119), Film);
S.Rough = lerp(M.g, 0.9, Film);
S.Metal = M.b * (1.0 - Film);
S.Spec = 0.5; S.AO = Shade.x;
float2 B = nor.SampleGrad(WOW_CLAMP, Uv, Uvx, Uvy).rg * 2.0 - 1.0; B.y = -B.y;
S.Normal = float3(B, sqrt(saturate(1.0 - dot(B, B))));
WowRained(S, Nw, Wet, 0.0);""", tangent=True)

    g = Graph("M_CitySkyline")
    g.add("Nw", g.node(unreal.MaterialExpressionVertexNormalWS))
    g.vertex_colour()
    g.uv()
    g.colour("win", (0.25, 0.75, 0.3, 0.75), "RGBA")
    g.night()
    out["skyline"] = g.finish("FWowSurface S = WowSkyline(Nw, float4(VRgb, VA), Uv, Uvx, Uvy, win, Night);")

    out["M_CityLamp"] = lamp()

    g = Graph("M_CityLitWindow")
    g.add("Nw", g.node(unreal.MaterialExpressionVertexNormalWS))
    g.vertex_colour()
    g.uv(slope=False)
    g.night()
    out["lit_windows"] = g.finish("FWowSurface S = WowLitWindow(Nw, float4(VRgb, VA), Uv, Night);")

    g = Graph("M_CityHaven", two_sided=True)
    g.world()
    g.vertex_colour()
    g.uv()
    for n, k in (("door_tex", "colour"), ("band_tex", "colour"), ("noise_tex", "mask")):
        g.picture(n, pick("haven", n), k)
    g.scalar("lit", 1.0)
    g.night()
    g.weather()
    out["haven"] = g.finish("FWowSurface S = WowHaven(Pw, Nw, float4(VRgb, VA), Uv, Uvx, Uvy, door_tex, band_tex, noise_tex, lit, Night);\nWowRained(S, Nw, Wet, 0.8);")

    # The open ground's plants: four pictures on one sheet, which one in the instance's fourth number.
    g = Graph("M_CityPlant", blend_mode=unreal.BlendMode.BLEND_MASKED, two_sided=True, opacity_mask_clip_value=0.45, shading_model=unreal.MaterialShadingModel.MSM_TWO_SIDED_FOLIAGE)
    g.uv()
    g.add("Nw", g.node(unreal.MaterialExpressionVertexNormalWS))
    g.add("Inst", g.node(unreal.MaterialExpressionPerInstanceCustomData3Vector, data_index=0, const_default_value=unreal.LinearColor(1, 1, 1, 1)))
    which = g.add("Which", g.node(unreal.MaterialExpressionPerInstanceCustomData, data_index=3, const_default_value=1.0))
    g.picture("plants", pick("grass", "plants"), "colour")
    g.colour("tint")
    through = MEL.create_material_expression(g.m, unreal.MaterialExpressionConstant3Vector, -300, 500)
    through.set_editor_property("constant", unreal.LinearColor(0.09, 0.085, 0.045, 1))
    MEL.connect_material_property(through, "", P.MP_SUBSURFACE_COLOR)
    # A little sway in the wind, most at the tip, the woody ones stiffer.
    sway = MEL.create_material_expression(g.m, unreal.MaterialExpressionCustom, -300, 700)
    ins = []
    for n in ("At", "Uv", "T", "Which"):
        i = unreal.CustomInput()
        i.set_editor_property("input_name", n)
        ins.append(i)
    sway.set_editor_property("inputs", ins)
    sway.set_editor_property("output_type", F3)
    sway.set_editor_property("code", "float Kind = floor((1 - Which) * 4 + 0.5); float Up = 1 - Uv.y; float3 W = At * 0.01;\n"
                             "float Bend = 6 * Up * Up * (Kind == 1 || Kind == 2 ? 0.45 : 1);\n"
                             "return float3(cos(T * 1.3 + W.x * 0.3) * 0.6, sin(T * 1.7 + W.y * 0.35 + W.x * 0.2), 0) * Bend;")
    where = g.node(unreal.MaterialExpressionWorldPosition, world_position_shader_offset=unreal.WorldPositionIncludedOffsets.WPT_EXCLUDE_ALL_SHADER_OFFSETS)
    for n, node in (("At", where), ("Uv", g.node(unreal.MaterialExpressionTextureCoordinate)), ("T", g.node(unreal.MaterialExpressionTime)), ("Which", which)):
        if not MEL.connect_material_expressions(node, "", sway, n):
            unreal.log_error("[city] M_CityPlant: %s not connected" % n)
    MEL.connect_material_property(sway, "", P.MP_WORLD_POSITION_OFFSET)
    out["grass"] = g.finish("""FWowSurface S = (FWowSurface)0;
float Kind = floor((1.0 - Which) * 4.0 + 0.5);
float2 At = (clamp(Uv, 0.004, 0.996) + float2(fmod(Kind, 2.0), floor(Kind * 0.5))) * 0.5;
float4 A = plants.SampleGrad(WOW_CLAMP, At, Uvx * 0.5, Uvy * 0.5);
float2 Dx = Uvx * 512.0, Dy = Uvy * 512.0;
float Level = max(0.0, 0.5 * log2(max(max(dot(Dx, Dx), dot(Dy, Dy)), 1e-6)));
S.Color = A.rgb * tint * WowLinear(Inst) * (0.62 + 0.38 * smoothstep(0.0, 0.4, 1.0 - Uv.y));
S.Normal = Nw; S.Rough = 0.95; S.Spec = 0.2; S.AO = 1.0;
OutMask = A.a * (1.0 + Level * 0.16);""", mask=True)
    return out


def instance(index, spec, made, repo, export, folder):
    """The Unreal material of one of the district's (None: not drawn here)."""
    kind, p, t = spec["kind"], spec["params"], spec["textures"]
    if kind in town_materials.KINDS:
        return town_materials.dress(index, spec, repo, export, folder)
    scalars, vectors, pictures = {}, {}, dict(t)
    if kind in ("building", "ground"):
        parent = made[kind]
        vectors["tint"] = p.get("tint", [1, 1, 1, 1])
        names = ("metres", "worn", "whitewash", "streaks", "chroma_sun", "sand_settle", "patch_shift", "second_look", "wear_metres") if kind == "building" else ("metres", "sand_amount", "stain_amount", "variety", "desert")
        scalars = {n: p[n] for n in names if n in p}
        if kind == "ground":
            najd = os.path.basename(os.path.normpath(export)) == "riyadh"
            scalars["pale"] = 0.0 if najd else 0.75
            if "asphalt" in str(t.get("albedo_tex")):
                # (Grey under its dust: half the sand, a cooler stone.)
                scalars["sand_amount"] = 0.5 * scalars.get("sand_amount", 0.0)
                vectors["tint"] = [c * k for c, k in zip(vectors["tint"], (0.93, 0.97, 1.03, 1.0))]
            elif not najd:
                scalars["sand_amount"] = 0.7 * scalars.get("sand_amount", 0.0)
        if kind == "building":
            vectors.update({n: (list(p[n])[:3] + [1.0],) for n in ("roof_tint", "brick_tint") if n in p})
        if kind == "building" and "large_sandstone_blocks" in str(t.get("albedo_tex")):
            # Riyadh's limestone, cut and laid by the shader (WowAshlar); its grain is the plaster scan's
            # (the sandstone scan is a damp, lichened wall: green and dark in this light).
            for n in [n for n in pictures if n in ("albedo_tex", "normal_tex", "rough_tex", "ao_tex")]:
                pictures[n] = pictures[n].replace("large_sandstone_blocks_01", "grey_plaster_03")
            if os.path.basename(os.path.normpath(export)) == "riyadh":
                vectors["tint"] = [1, 1, 1, 1]
            scalars["ashlar"] = 0.34
    elif kind in ("openings", "own_wares", "own_car"):
        parent = made[kind]
    elif kind.startswith("skyline"):
        parent = made["skyline"]
        vectors["win"] = p.get("win", [0.25, 0.75, 0.3, 0.75])
    elif kind == "own_car_glass":
        parent = made["M_CityProp"]
        pictures = {}
        vectors["tint"] = [0.012, 0.014, 0.016, 1]
        scalars = {"roughness": 0.04, "specular": 0.8}
    elif kind == "lit_windows":
        parent = made[kind]
    elif kind == "haven":
        parent = made[kind]
        scalars["lit"] = p.get("lit", 1.0)
    elif kind == "grass":
        parent = made[kind]
        vectors["tint"] = p.get("tint", [1, 1, 1, 1])
    elif kind == "street_names":
        parent = made["M_CityProp"]
        scalars = {"roughness": 0.45}
    elif kind == "shop_signs":
        parent = made["M_CityProp"]
        pictures = {"albedo_tex": t["texture_albedo"]}
        # (Bur Dubai's and Deira's are lit boxes: a little light of their own in the souk's shade.)
        scalars = {"roughness": 0.5, "glow": 0.35 * p.get("glow", 0.0)}
    elif kind == "own_fronts":
        parent = made["M_CityCut"]
        pictures = {"albedo_tex": t["sheet"]}
        scalars = {"vertex_colour": 1.0, "roughness": 0.7}
    elif kind in ("furniture", "cloth"):
        parent = made["M_CityProp"]
        pictures = {"albedo_tex": t["weave"]} if t.get("weave") else {}
        scalars = {"vertex_colour": 1.0, "roughness": 0.95}
    elif kind == "standard":
        clear = p["transparency"]
        made_up = town_materials.plain_look(index, spec, repo, export, folder)
        if made_up:
            return made_up
        if is_lamp(spec):
            return dressed(index, kind, folder, made["M_CityLamp"], {}, {}, {}, repo, export)
        if p["unlit"] > 0.5 and clear > 0:
            return None      # painted halos: the light itself does that here
        if p["triplanar"] > 0.5 and clear == 0:
            parent = made["M_CityBox"]
            scalars["scale"] = p["uv_scale"][0]
        elif clear == 2:
            parent = made["M_CityLeaf" if "leaves" in spec.get("name", "") else "M_CityCut"]
        elif clear == 1:
            parent = made["M_CityPatch"]
            scalars["uv_scale"] = p["uv_scale"][0]
        else:
            parent = made["M_CityProp"]
            scalars["uv_scale"] = p["uv_scale"][0]
        vectors["tint"] = p["albedo"]
        rough = t.get("rough_tex", "")
        scalars.update(vertex_colour=p["vertex_colour"], roughness=p["roughness"], metallic=p["metallic"], has_rough=1.0 if rough else 0.0, is_arm=1.0 if "_arm" in rough else 0.0)
        if p["unlit"] > 0.5:
            scalars["glow"] = 1.0
        pictures.pop("metal_tex", None)
        pictures.pop("ao_tex", None)
        if any("made_0" in str(x) for x in pictures.values()):
            pictures = {k: v for k, v in pictures.items() if k == "albedo_tex"}
            scalars["has_rough"] = 0.0
    else:
        return None
    return dressed(index, kind, folder, parent, scalars, vectors, pictures, repo, export)


def dressed(index, kind, folder, parent, scalars, vectors, pictures, repo, export):
    """The instance itself, made or made again."""
    name = "MI_%02d_%s" % (index, kind)
    path = "%s/%s" % (folder, name)
    m = EAL.load_asset(path) if EAL.does_asset_exist(path) else TOOLS.create_asset(name, folder, unreal.MaterialInstanceConstant, unreal.MaterialInstanceConstantFactoryNew())
    MEL.set_material_instance_parent(m, parent)
    for k, v in scalars.items():
        MEL.set_material_instance_scalar_parameter_value(m, k, v)
    for k, v in vectors.items():
        # (Godot's colours in the manifest are sRGB; the shaders' vectors are plain numbers.)
        if isinstance(v, tuple):     # (already as the shader wants it)
            MEL.set_material_instance_vector_parameter_value(m, k, unreal.LinearColor(*v[0]))
            continue
        c = [x / 12.92 if x <= 0.04045 else ((x + 0.055) / 1.055) ** 2.4 for x in v[:3]] + [1.0] if k == "tint" and kind != "own_car_glass" else v
        MEL.set_material_instance_vector_parameter_value(m, k, unreal.LinearColor(*c))
    for k, v in pictures.items():
        a = texture(v, repo, export, k) if v else None
        if a:
            MEL.set_material_instance_texture_parameter_value(m, k, a)
    MEL.update_material_instance(m)
    EAL.save_loaded_asset(m)
    return m


import town_materials  # noqa: E402 (it builds on this module)
