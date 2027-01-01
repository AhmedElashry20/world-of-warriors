"""The city's materials in Unreal, from what Tools/godot/export_city_raw.gd wrote of them.
A few master materials (their code: Shaders/WowCity.ush, WowWalls.ush and WowPaving.ush), and one instance for each of the district's
materials, with its own textures and numbers, and with what city_looks.py says its city is made of.
Used by import_city.py, inside the editor."""

import json
import math
import os

import unreal

import city_map
import city_looks

HERE = os.path.dirname(os.path.abspath(__file__))
REPO = os.path.dirname(os.path.dirname(HERE))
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
    # (The shops behind the glass are drawn again for this engine: Tools/make_indoors.py.)
    drawn = {"T_shop_rooms_2k": "shop_rooms.jpg", "T_shop_depth": "shop_depth.png"}.get(name)
    if drawn and os.path.exists(os.path.join(HERE, "streets", "pictures", drawn)):
        source = os.path.join(HERE, "streets", "pictures", drawn)
    kind = role(source)
    if own and town != "riyadh":
        kind = "mask" if slot in SLOT_MASKS or "rough" in slot else "colour"
    return bring(source, asset, kind, "shop_depth" in asset or slot == "shop_depth")


def bring(source, asset, kind, nearest=False):
    """A picture as the asset `asset`, in the place of what was there."""
    folder, name = asset.rsplit("/", 1)
    task = unreal.AssetImportTask()
    for k, v in dict(filename=source, destination_path=folder, destination_name=name, automated=True, replace_existing=True, save=False).items():
        task.set_editor_property(k, v)
    TOOLS.import_asset_tasks([task])
    t = EAL.load_asset(asset)
    if t is None:
        return None
    if kind == "normal":
        t.set_editor_property("compression_settings", unreal.TextureCompressionSettings.TC_NORMALMAP)
        t.set_editor_property("srgb", False)
    elif kind == "mask":
        t.set_editor_property("compression_settings", unreal.TextureCompressionSettings.TC_MASKS)
        t.set_editor_property("srgb", False)
    elif kind == "plain":
        # (Numbers that no packing may touch: four to a point, as they are.)
        t.set_editor_property("compression_settings", unreal.TextureCompressionSettings.TC_VECTOR_DISPLACEMENTMAP)
        t.set_editor_property("srgb", False)
        t.set_editor_property("mip_gen_settings", unreal.TextureMipGenSettings.TMGS_NO_MIPMAPS)
        t.set_editor_property("filter", unreal.TextureFilter.TF_DEFAULT)
    if nearest:
        t.set_editor_property("filter", unreal.TextureFilter.TF_NEAREST)
    t.set_editor_property("virtual_texture_streaming", False)
    EAL.save_loaded_asset(t)
    return t


def weather():
    """The clouds, cracks and grain every weathered surface reads (Tools/make_look_textures.py)."""
    path = TEXTURES + "/T_weather"
    source = os.path.join(unreal.Paths.convert_relative_path_to_full(unreal.Paths.project_dir()), "Import", "Look", "weather.png")
    if not os.path.exists(source):
        import make_look_textures
        make_look_textures.main()
    if EAL.does_asset_exist(path):
        return EAL.load_asset(path)
    task = unreal.AssetImportTask()
    for k, v in dict(filename=source, destination_path=TEXTURES, destination_name="T_weather", automated=True, replace_existing=True, save=False).items():
        task.set_editor_property(k, v)
    TOOLS.import_asset_tasks([task])
    t = EAL.load_asset(path)
    t.set_editor_property("compression_settings", unreal.TextureCompressionSettings.TC_BC7)
    t.set_editor_property("srgb", False)
    t.set_editor_property("virtual_texture_streaming", False)
    EAL.save_loaded_asset(t)
    return t


PLANS = {}


def plan(export, repo):
    """The district drawn from above (UWowLookLibrary::DrawPlan): its picture, and where that lies in the
    map's metres: corner x, corner z, 1 / its side, 1. (None, nought): a town with no plan."""
    name = os.path.basename(os.path.normpath(export))
    if name not in PLANS:
        source = city_map.path_of(repo, name)
        PLANS[name] = (None, [0.0, 0.0, 0.0, 0.0])
        if os.path.exists(source):
            with open(os.path.join(export, "city.json"), encoding="utf-8") as f:
                city = json.load(f)
            (cx, cz), (hx, hz) = city["play"]["centre"], city["play"]["half"]
            half = math.ceil(max(min(hx, city["size"][0] / 2.0), min(hz, city["size"][1] / 2.0)) + 70.0)
            t = unreal.WowLookLibrary.draw_plan(source, "/Game/Cities/%s/Look" % name, "T_plan_" + name, cx, cz, half, 2048)
            if t:
                PLANS[name] = (t, [cx - half, cz - half, 0.5 / half, 1.0])
    return PLANS[name]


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


def air():
    """How wet it is, how hard it rains (made by import_fx.py, set by UWowFxSubsystem::StepRain)."""
    path = "/Game/Fx/MPC_Weather"
    if EAL.does_asset_exist(path):
        return EAL.load_asset(path)
    unreal.log_warning("[city] no %s: the rain will not wet the city (run import_fx.py first)" % path)
    return None


class Graph:
    """One master material: a Custom node that calls into WowCity.ush, its inputs, its outputs."""

    INCLUDE = "/Project/WowCity.ush"
    # Where a corner's lift is kept, of a district that stands on a slope (WowCityLibrary.cpp LiftUv). What is given the
    # world's place (`world`) gets it as it was on the flat district, so that a wall's foot is a wall's foot anywhere.
    # (The walls and the openings have it in a number of their own: WowRelief.ush WowWallLift, WowOpeningLift.)
    LIFT_UV = 2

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
        t = {"normal": unreal.MaterialSamplerType.SAMPLERTYPE_NORMAL, "mask": unreal.MaterialSamplerType.SAMPLERTYPE_MASKS,
             "plain": unreal.MaterialSamplerType.SAMPLERTYPE_LINEAR_COLOR}.get(kind, unreal.MaterialSamplerType.SAMPLERTYPE_COLOR)
        return self.add(name, self.node(unreal.MaterialExpressionTextureObjectParameter, parameter_name=name, texture=default, sampler_type=t))

    def slope(self, name, source, pin=""):
        """Its change across and down the screen, worked out by the material compiler (Nanite needs that)."""
        for axis, cls in (("x", unreal.MaterialExpressionDDX), ("y", unreal.MaterialExpressionDDY)):
            d = self.node(cls)
            MEL.connect_material_expressions(source, pin, d, "")
            self.add(name + axis, d)

    def world(self, normal=True, eye=False):
        p = self.add("Pw", self.node(unreal.MaterialExpressionWorldPosition))
        self.add("Lw", self.node(unreal.MaterialExpressionTextureCoordinate, coordinate_index=self.LIFT_UV))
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

    def fours(self, values):
        """A colour or four numbers for each of `values`."""
        for name, value in values.items():
            self.colour(name, value, "RGBA")

    def uv(self, name="Uv", index=0, slope=True):
        n = self.add(name, self.node(unreal.MaterialExpressionTextureCoordinate, coordinate_index=index))
        if slope:
            self.slope(name, n)

    def night(self):
        n = self.node(unreal.MaterialExpressionCollectionParameter, collection=night())
        n.set_editor_property("parameter_name", "Night")
        self.add("Night", n)

    def weather(self):
        c = air()
        for name in ("Wet", "Rain"):
            n = self.node(unreal.MaterialExpressionCollectionParameter, collection=c) if c else self.node(unreal.MaterialExpressionConstant, r=0.0)
            if c:
                n.set_editor_property("parameter_name", name)
            self.add(name, n)

    def finish(self, code, tangent=False, mask=False, metal=True, spec=True, more=()):
        c = MEL.create_material_expression(self.m, unreal.MaterialExpressionCustom, -300, 0)
        c.set_editor_property("output_type", F3)
        c.set_editor_property("description", self.m.get_name())
        c.set_editor_property("include_file_paths", [self.INCLUDE, "/Project/WowRelief.ush"])
        ins = []
        for name, _, _ in self.inputs:
            i = unreal.CustomInput()
            i.set_editor_property("input_name", name)
            ins.append(i)
        c.set_editor_property("inputs", ins)
        outs = []
        for name, kind in (("OutNormal", F3), ("OutGlow", F3), ("OutRough", F1), ("OutMetal", F1), ("OutSpec", F1), ("OutAO", F1), ("OutMask", F1)) + tuple((n, F1) for n in more):
            o = unreal.CustomOutput()
            o.set_editor_property("output_name", name)
            o.set_editor_property("output_type", kind)
            outs.append(o)
        c.set_editor_property("additional_outputs", outs)
        given = [name for name, _, _ in self.inputs]
        flat = "".join("%s = WowFlat(%s, Lw);\n" % (n, n) for n in ("Pw", "Eye") if n in given and "Lw" in given)
        c.set_editor_property("code", "OutMask = 1;\n" + flat + code + "\nOutNormal = S.Normal; OutGlow = S.Glow; OutRough = S.Rough; OutMetal = S.Metal; OutSpec = S.Spec; OutAO = S.AO;\nreturn S.Color;")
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


class Walls(Graph):
    INCLUDE = "/Project/WowWalls.ush"


class Streets(Graph):
    INCLUDE = "/Project/WowPaving.ush"


class Far(Graph):
    INCLUDE = "/Project/WowFar.ush"


def skyline_look(name, win):
    """The numbers of a district's far houses: (scalars, vectors)."""
    looks = city_looks.row(name)
    vectors = {"dust": (city_looks.linear(looks["dust"]) + [1.0],)}
    tones = looks["horizon"].get("colours", ["#c9b99c", "#b9a98c", "#d6cbb2"])
    vectors.update({"tone_" + k: ([0.85 * v for v in city_looks.linear(tones[i % len(tones)])] + [1.0],) for i, k in enumerate("abc")})
    if win:
        vectors["win"] = win
    return {"lit_share": looks["night"]["lit"], "cold": looks["night"]["led"]}, vectors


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
    c = air()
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


def shop_sheet(slot):
    """The sheets of the shops behind the glass (Tools/make_indoors.py), by the name a material has for them."""
    name = {"shop_rooms": "T_shop_rooms_2k", "shop_bare": "T_shop_bare", "shop_depth": "T_shop_depth"}.get(slot)
    path = "%s/%s" % (TEXTURES, name)
    return EAL.load_asset(path) if name and EAL.does_asset_exist(path) else None


def openings(pick):
    """Windows, doors and the shops' fronts."""
    g = Graph("M_CityOpenings")
    g.world(eye=True)
    g.vertex_colour(slope=True)
    g.uv(slope=False)
    g.uv("Size", 1, slope=False)
    g.uv("Own", 2, slope=False)
    for n, k in (("wood_tex", "colour"), ("wood_rough", "mask"), ("noise_tex", "mask"), ("door_tex", "colour"), ("door_rough", "mask"), ("door_ao", "mask"),
                 ("shutter_tex", "colour"), ("shutter_rough", "mask"), ("shutter_ao", "mask"), ("details", "colour"), ("shop_rooms", "colour"), ("shop_bare", "colour"), ("shop_depth", "plain")):
        g.picture(n, shop_sheet(n) or pick("openings", n), k)
    g.night()
    g.weather()
    g.fours(city_looks.woods(""))
    return g.finish("WowOpeningLift(Pw, Eye, Own);\nfloat4 Woods[4] = { wood0, wood1, wood2, wood3 };\n"
                               "FWowSurface S = WowOpening(Pw, Pdx, Pdy, Nw, Eye, float4(VRgb, VA), float4(Vdx.xy, Vdy.xy), Uv, Size, Own, Woods, craft.xyz, wood_tex, wood_rough, noise_tex, door_tex, door_rough, door_ao, "
                               "shutter_tex, shutter_rough, shutter_ao, details, shop_rooms, shop_bare, shop_depth, Night);\n// (Under a rain cloud the eye opens to a third of the light: lamps left as by day would burn the shops white.)\nS.Glow *= lerp(1.0, 0.42, saturate(Wet) * (1.0 - saturate(Night)));\nWowRained(S, Nw, Wet, VA < 0.37 ? 0.0 : 0.5);")


def wares(pick):
    """The souq's goods and its open fronts."""
    g = Graph("M_CityWares")
    g.world(eye=True)
    g.vertex_colour()
    g.uv()
    g.uv("Shade", 1, slope=False)
    for n, k in (("wares", "colour"), ("shop_rooms", "colour"), ("shop_bare", "colour"), ("shop_depth", "plain")):
        g.picture(n, shop_sheet(n) or pick("own_wares", n), k)
    g.night()
    g.weather()
    return g.finish("FWowSurface S = WowWares(Pw, Pdx, Pdy, Nw, Eye, float4(VRgb, VA), Uv, Uvx, Uvy, Shade, wares, shop_rooms, shop_bare, shop_depth);\n// (As the openings' shops: under a rain cloud the eye opens, and lamps left as by day would burn white.)\nS.Glow *= lerp(1.0, 0.3, saturate(Wet) * (1.0 - saturate(Night)));")


def masters(pick):
    """`pick(kind, name)`: a district texture to stand in the master (every instance sets its own)."""
    flat, white = unreal.load_asset(FLAT), unreal.load_asset(WHITE)   # (the engine's own)
    out = {}

    clouds = weather()
    g = Walls("M_CityWall")
    g.world(eye=True)
    g.vertex_colour()
    g.uv("Uv")
    g.uv("House", 1, slope=False)
    g.uv("Floors", 2, slope=False)
    g.uv("Ends", 3, slope=False)
    for n, k in (("albedo_tex", "colour"), ("normal_tex", "normal"), ("sand_tex", "colour"), ("brick_tex", "colour"), ("brick_normal_tex", "normal")):
        g.picture(n, pick("building", n), k)
    g.picture("weather_tex", clouds, "plain")
    g.picture("plan_tex", clouds, "plain")
    g.colour("tint")
    for n, v in (("metres", 2.2), ("worn", 0.0), ("whitewash", 0.0), ("streaks", 0.3), ("sand_settle", 1.0), ("relief", 1.4), ("ashlar", 0.0), ("second_look", 0.8)):
        g.scalar(n, v)
    g.night()
    g.weather()
    g.colour("roof_tint")
    g.colour("brick_tint", (0.88, 0.88, 0.88, 1))
    g.fours({"plan_rect": (0, 0, 0, 0), "blank0": (0, 0, 0, 0), "blank1": (0, 0, 0, 0), "blank2": (0, 0, 0, 0), "blank3": (0, 0, 0, 0)})
    g.fours(city_looks.walls("", None, "gulf"))
    out["building"] = g.finish("""WowWallLift(Pw, Uv, Ends);
FWowTown T;
T.Paint[0] = paint0; T.Paint[1] = paint1; T.Paint[2] = paint2; T.Paint[3] = paint3; T.Paint[4] = paint4; T.Paint[5] = paint5;
T.StoneA = stone_a; T.StoneB = stone_b; T.Stripe = stripe; T.Clay = clay; T.Mortar = mortar; T.Share = share; T.Age = age; T.DustC = dust; T.Win = win;
T.FootA = foot_a; T.FootB = foot_b; T.RoofA = roof_a; T.RoofB = roof_b; T.RoofC = roof_c; T.More = more;
FWowSurface S = WowWalls(Pw, Pdx, Pdy, Nw, float4(VRgb, VA), Uv, Uvx, Uvy, House, Floors, Ends, albedo_tex, normal_tex, sand_tex, brick_tex, brick_normal_tex, weather_tex, plan_tex, plan_rect,
	tint, metres, worn, whitewash, streaks, sand_settle, relief, ashlar, roof_tint, brick_tint, second_look, T);
float4 Blank[4] = {blank0, blank1, blank2, blank3};
WowTowerOver(S, Pw, Pdx, Pdy, Nw, Eye, float4(VRgb, VA), Uv, House, Floors, Ends, T, Blank, Night);
WowRained(S, Nw, Wet, 1.0);""")

    g = Streets("M_CityGround")
    g.world(eye=True)
    g.vertex_colour()
    for n, k in (("albedo_tex", "colour"), ("normal_tex", "normal"), ("rough_tex", "mask"), ("sand_tex", "colour"), ("noise_tex", "mask")):
        g.picture(n, pick("ground", n), k)
    g.picture("earth_tex", texture("res://assets/textures/dirt/dirt_diff_2k.jpg", REPO, ""), "colour")
    g.picture("earth_normal_tex", texture("res://assets/textures/dirt/dirt_nor_gl_2k.jpg", REPO, ""), "normal")
    g.picture("weather_tex", clouds, "plain")
    g.picture("plan_tex", clouds, "plain")
    # (What is under the paving, where a slope or an old hill was never paved: WowRelief.ush.)
    for n, scan in (("bare", "dry_ground_rocks"), ("rock", "rock_face_03")):
        for slot, what, k in (("tex", "diff", "colour"), ("normal", "nor_gl", "normal")):
            g.picture("%s_%s" % (n, slot), texture("res://assets/textures/%s/%s_%s_2k.jpg" % (scan, scan, what), REPO, ""), k)
    g.colour("tint")
    for n, v in (("metres", 2.0), ("sand_amount", 0.0), ("stain_amount", 0.0), ("variety", 0.0), ("desert", 0.0), ("pale", 0.0), ("streets", 0.0)):
        g.scalar(n, v)
    g.weather()
    g.fours({"plan_rect": (0, 0, 0, 0), "earth_c": (0.33, 0.24, 0.14, 0.4), "stone_c": (0.4, 0.36, 0.3, 0.2), "kind": (1, 0, 0, 0)})
    # (`streets`: laid as city_looks.py says; without it a picture on the ground, as the lawns and the sea wall are.)
    out["ground"] = g.finish("""FWowSurface S;
if (streets > 0.5)
{
	S = WowStreet(Pw, Pdx, Pdy, Eye, albedo_tex, normal_tex, rough_tex, sand_tex, noise_tex, earth_tex, earth_normal_tex, weather_tex, plan_tex, plan_rect,
		tint, metres, sand_amount, stain_amount, desert, pale, earth_c, stone_c, kind.xy);
}
else
{
	S = WowGround(Pw, Pdx, Pdy, Eye, albedo_tex, normal_tex, rough_tex, sand_tex, noise_tex, tint, metres, sand_amount, stain_amount, variety, desert, pale);
}
S = WowOnSlope(S, Pw, Pdx, Pdy, Nw, Lw, VA, Eye, bare_tex, bare_normal, rock_tex, rock_normal, noise_tex);
float2 Pm = WowPoint(Pw).xz;
float Low = Wet > 0.001 ? noise_tex.SampleLevel(WOW_WRAP, Pm / 11.0 + 0.23, 0).r * 0.72 + noise_tex.SampleLevel(WOW_WRAP, Pm / 2.7 + 0.61, 0).r * 0.28 : 0.0;
Low *= smoothstep(0.985, 0.998, abs(Nw.z));      // (no pool stands on a slope)
WowRainedGround(S, Pw, Eye, Wet, Rain, View.GameTime, Low, 1.0 - saturate(desert + sand_amount * 0.6));""")

    out["openings"], out["own_wares"] = openings(pick), wares(pick)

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

    g = Far("M_CitySkyline")
    g.world()
    g.vertex_colour()
    g.uv()
    g.picture("weather_tex", clouds, "plain")
    g.colour("win", (0.25, 0.75, 0.3, 0.75), "RGBA")
    g.colour("dust", (0.4, 0.3, 0.19, 1))
    for k in "abc":
        g.colour("tone_" + k, (0.45, 0.38, 0.28, 1))
    g.scalar("lit_share", 0.3)
    g.scalar("cold", 0.3)
    g.night()
    out["skyline"] = g.finish("FWowSurface S = WowFarHouse(Pw, Pdx, Pdy, Nw, float4(VRgb, VA), Uv, Uvx, Uvy, win, weather_tex, dust, tone_a, tone_b, tone_c, lit_share, cold, Night);")

    out["M_CityLamp"] = lamp()

    g = Graph("M_CityLitWindow")
    g.world(eye=True)
    g.vertex_colour()
    g.uv()
    g.night()
    out["lit_windows"] = g.finish("FWowSurface S = WowLitWindow(Pw, Pdx, Pdy, Nw, Eye, float4(VRgb, VA), Uv, Uvx, Uvy, Night);")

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


STYLES = {}
COURSED = ("ashlar", "sandstone_blocks", "brick")      # pictures with courses of their own (WowWalls.ush)


def style_of(export):
    if export not in STYLES:
        with open(os.path.join(export, "city.json"), encoding="utf-8") as f:
            STYLES[export] = json.load(f).get("style")
    return STYLES[export]


def blank_towers(export):
    """The four nearest towers over 40 m whose walls have no window in the drawn city: (x, z, half its width, half its depth) of
    each. (A tower that stands in its podium's outline: the test bed cut no windows in it, and it stood there as a bare block.)"""
    path = os.path.join(export, "fronts.json")
    if not os.path.exists(path):
        return []
    with open(path, encoding="utf-8") as f:
        houses = json.load(f)["buildings"]
    out = []
    for b in houses:
        if b["height"] > 40 and not b["openings"] and not b.get("curtain") and b["kind"] not in ("mosque", "worship", "fort"):
            xs, zs = [q[0] for q in b["poly"]], [q[1] for q in b["poly"]]
            out.append(((min(xs) + max(xs)) / 2, (min(zs) + max(zs)) / 2, (max(xs) - min(xs)) / 2 + 0.6, (max(zs) - min(zs)) / 2 + 0.6))
    return sorted(out, key=lambda k: math.hypot(k[0], k[1]))[:4]


def instance(index, spec, made, repo, export, folder):
    """The Unreal material of one of the district's (None: not drawn here)."""
    kind, p, t = spec["kind"], spec["params"], spec["textures"]
    if kind in town_materials.KINDS:
        return town_materials.dress(index, spec, repo, export, folder)
    if kind in modern_materials.KINDS:
        return modern_materials.dress(index, spec, repo, export, folder)
    scalars, vectors, pictures = {}, {}, dict(t)
    town = os.path.basename(os.path.normpath(export))
    if kind in ("building", "ground"):
        parent = made[kind]
        vectors["tint"] = p.get("tint", [1, 1, 1, 1])
        names = ("metres", "worn", "whitewash", "streaks", "sand_settle", "second_look") if kind == "building" else ("metres", "sand_amount", "stain_amount", "variety", "desert")
        scalars = {n: p[n] for n in names if n in p}
        if kind == "ground":
            najd = town == "riyadh"
            scalars["pale"] = 0.0 if najd else 0.75
            if "asphalt" in str(t.get("albedo_tex")):
                # (Grey under its dust: half the sand, a cooler stone.)
                scalars["sand_amount"] = 0.5 * scalars.get("sand_amount", 0.0)
                vectors["tint"] = [c * k for c, k in zip(vectors["tint"], (0.93, 0.97, 1.03, 1.0))]
            elif not najd:
                scalars["sand_amount"] = 0.7 * scalars.get("sand_amount", 0.0)
            laid = city_looks.street(town, spec, index)
            scalars["streets"] = 1.0 if laid else 0.0
            if laid:
                vectors.update({k: (v,) for k, v in laid.items()})
                kind_of, with_what = laid["kind"][:2]
                if with_what == 2.0 and kind_of in (1.0, 2.0):
                    # (Interlocking blocks, off the scan Al-Dirah's lanes have.)
                    for slot, end in (("albedo_tex", "diff"), ("normal_tex", "nor_gl"), ("rough_tex", "rough")):
                        pictures[slot] = "res://assets/textures/PavingStones071/PavingStones071_%s_1k.jpg" % end
                    scalars["metres"] = 0.9 if kind_of == 1.0 else 0.6
        if kind == "building":
            if any(k in str(t.get("albedo_tex")) for k in COURSED):
                scalars["second_look"] = 0.0
            vectors.update({n: (list(p[n])[:3] + [1.0],) for n in ("roof_tint", "brick_tint") if n in p})
            pictures = {k: v for k, v in pictures.items() if k not in ("rough_tex", "ao_tex", "wear_tex")}
            vectors.update({k: (v,) for k, v in city_looks.walls(town, city_looks.role(spec), style_of(export)).items()})
        if kind == "building" and "large_sandstone_blocks" in str(t.get("albedo_tex")):
            # Riyadh's limestone, cut and laid by the shader (WowWalls.ush, WowStone); its grain is the plaster scan's
            # (the sandstone scan is a damp, lichened wall: green and dark in this light).
            for n in [n for n in pictures if n in ("albedo_tex", "normal_tex")]:
                pictures[n] = pictures[n].replace("large_sandstone_blocks_01", "grey_plaster_03")
            vectors["tint"] = [1, 1, 1, 1]
            scalars["ashlar"] = city_looks.row(town)["course"]
        if kind == "building":
            vectors.update({"blank%d" % i: (box,) for i, box in enumerate(blank_towers(export))})
        drawn, where = plan(export, repo)
        if drawn:
            vectors["plan_rect"] = (where,)
            pictures["plan_tex"] = drawn
    elif kind in ("openings", "own_wares", "own_car"):
        parent = made[kind]
        if kind == "openings":
            vectors.update({k: (v,) for k, v in city_looks.woods(town).items()})
    elif kind == "skyline_far":
        return None          # (the test bed drew the far towers pulled in; here they stand where they are: import_look.py)
    elif kind.startswith("skyline"):
        parent = made["skyline"]
        scalars, vectors = skyline_look(town, p.get("win", [0.25, 0.75, 0.3, 0.75]))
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
        a = (texture(v, repo, export, k) if isinstance(v, str) else v) if v else None
        if a:
            MEL.set_material_instance_texture_parameter_value(m, k, a)
    MEL.update_material_instance(m)
    EAL.save_loaded_asset(m)
    return m


import town_materials  # noqa: E402 (it builds on this module)
import modern_materials  # noqa: E402 (and so does this one)
