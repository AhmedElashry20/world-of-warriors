"""The materials of the streets' things (Shaders/WowStreets.ush), under /Game/Streets. Used by import_streets.py,
inside the editor; built the way the city's are (city_materials.Graph)."""

import os
import sys

import unreal

sys.path.insert(0, os.path.join(os.path.dirname(os.path.abspath(__file__)), "streets"))
import city_materials as cm  # noqa: E402
from looks import LAYERS, LOOKS  # noqa: E402

MEL, EAL, P = unreal.MaterialEditingLibrary, unreal.EditorAssetLibrary, unreal.MaterialProperty
HOME = "/Game/Streets/Materials"
TEXTURES = "/Game/Streets/Textures"
LIB = unreal.WowStreetLibrary
F1, F3 = cm.F1, cm.F3
GRAIN, RELIEF, BLOT = "Grain", "Relief", LAYERS.index("blot")
AIR = "float4(Wet, Rain, Dust, Laid)"


class Graph(cm.Graph):
    INCLUDE = "/Project/WowStreets.ush"

    def __init__(self, name, **props):
        was, cm.MASTERS = cm.MASTERS, HOME      # (the city's own graphs put theirs in its folder)
        try:
            super().__init__(name, **props)
        finally:
            cm.MASTERS = was

    def array(self, name, asset, normals=False):
        t = unreal.MaterialSamplerType.SAMPLERTYPE_NORMAL if normals else unreal.MaterialSamplerType.SAMPLERTYPE_LINEAR_COLOR
        return self.add(name, self.node(unreal.MaterialExpressionTextureObjectParameter, parameter_name=name, texture=asset, sampler_type=t))

    def paint(self):
        self.add("Inst", self.node(unreal.MaterialExpressionPerInstanceCustomData3Vector, data_index=0, const_default_value=unreal.LinearColor(1, 1, 1, 1)))
        self.any()

    def any(self):
        self.add("Any", self.node(unreal.MaterialExpressionPerInstanceRandom))

    def side(self):
        self.add("Nw", self.node(unreal.MaterialExpressionVertexNormalWS))

    def time(self):
        self.add("T", self.node(unreal.MaterialExpressionTime))

    def eye(self):
        self.add("Eye", self.node(unreal.MaterialExpressionCameraPositionWS))

    def sky(self, name):
        """One of the weather's numbers (/Game/Fx/MPC_Weather: import_fx.py makes it, UWowFxSubsystem::StepRain sets it)."""
        c = cm.air()
        n = self.node(unreal.MaterialExpressionCollectionParameter, collection=c) if c else self.node(unreal.MaterialExpressionConstant4Vector if name == "Wind" else unreal.MaterialExpressionConstant)
        if c:
            n.set_editor_property("parameter_name", name)
        return n

    def weather(self):
        """`AIR` in the code: how wet, how hard it rains, the sand in the air, the sand that has lain down."""
        for name in ("Wet", "Rain", "Dust", "Laid"):
            self.add(name, self.sky(name))

    def number(self, name, value):
        self.add(name, self.node(unreal.MaterialExpressionConstant, r=value))

    def custom(self, name, code, inputs, prop, kind=F3):
        """A second Custom node, straight to one of the material's outputs."""
        c = MEL.create_material_expression(self.m, unreal.MaterialExpressionCustom, -300, 700)
        ins = []
        for n, _ in inputs:
            i = unreal.CustomInput()
            i.set_editor_property("input_name", n)
            ins.append(i)
        c.set_editor_property("inputs", ins)
        c.set_editor_property("output_type", kind)
        c.set_editor_property("description", name)
        c.set_editor_property("include_file_paths", [self.INCLUDE])
        c.set_editor_property("code", code)
        for n, node in inputs:
            node, pin = node if isinstance(node, tuple) else (node, "")
            if not MEL.connect_material_expressions(node, pin, c, n):
                unreal.log_error("[streets] %s: %s not connected" % (self.m.get_name(), n))
        if not MEL.connect_material_property(c, "", prop):
            unreal.log_error("[streets] %s: %s goes nowhere" % (self.m.get_name(), name))
        return c

    def wind(self):
        """Its points moved by the wind, as far as their second UV says."""
        at = self.node(unreal.MaterialExpressionWorldPosition, world_position_shader_offset=unreal.WorldPositionIncludedOffsets.WPT_EXCLUDE_ALL_SHADER_OFFSETS)
        self.custom("wind", "return WowStreetWind(At, N, Alpha, Share.y, T, Wind.xyz, Wet);", [("At", at), ("N", self.node(unreal.MaterialExpressionVertexNormalWS)),
                    ("Alpha", (self.node(unreal.MaterialExpressionVertexColor), "A")), ("Share", self.node(unreal.MaterialExpressionTextureCoordinate, coordinate_index=1)),
                    ("T", self.node(unreal.MaterialExpressionTime)), ("Wind", self.sky("Wind")), ("Wet", self.sky("Wet"))], P.MP_WORLD_POSITION_OFFSET)


def picture(name, source, kind):
    """A printed sheet or a car's picture as an asset (made again when the file is newer)."""
    asset = "%s/%s" % (TEXTURES, name)
    task = unreal.AssetImportTask()
    for k, v in dict(filename=source, destination_path=TEXTURES, destination_name=name, automated=True, replace_existing=True, save=False).items():
        task.set_editor_property(k, v)
    cm.TOOLS.import_asset_tasks([task])
    t = EAL.load_asset(asset)
    if t is None:
        unreal.log_error("[streets] %s did not come in" % source)
        return None
    setting = {"normal": unreal.TextureCompressionSettings.TC_NORMALMAP, "mask": unreal.TextureCompressionSettings.TC_MASKS}.get(kind, unreal.TextureCompressionSettings.TC_BC7)
    t.set_editor_property("compression_settings", setting)
    t.set_editor_property("srgb", kind == "colour")
    if kind == "normal":
        t.set_editor_property("flip_green_channel", True)      # (Godot's green goes up)
    EAL.save_loaded_asset(t)
    return t


def surfaces(folder):
    """The two arrays every look is taken from."""
    files = lambda kind: [os.path.join(folder, "%s_%s.png" % (kind, n)) for n in LAYERS]  # noqa: E731
    for name, kind, normals in (("T_StreetGrain", "grain", False), ("T_StreetRelief", "relief", True)):
        if not LIB.make_array(files(kind), "%s/%s" % (TEXTURES, name), normals):
            unreal.log_error("[streets] %s was not made" % name)
    return EAL.load_asset(TEXTURES + "/T_StreetGrain"), EAL.load_asset(TEXTURES + "/T_StreetRelief")


def table():
    """The looks' numbers as the shader reads them, by the number in the colour's fourth byte."""
    a = ", ".join("float4(%d, %.4f, %.3f, %.3f)" % (LAYERS.index(v[0]), 1.0 / v[1], v[2], v[3]) for v in LOOKS.values())
    b = ", ".join("float4(%.3f, %.3f, %.3f, %.3f)" % (v[4], v[5], v[6], v[7]) for v in LOOKS.values())
    n = len(LOOKS)
    return "static const float4 LookA[%d] = {%s};\nstatic const float4 LookB[%d] = {%s};\nint Look = clamp(WowLookOf(VA), 0, %d);\n" % (n, a, n, b, n - 1)


SOLID = "FWowSurface S = WowStreet(Nw, float4(VRgb, VA), Uv, Uvx, Uvy, Share, Inst, Any, Grain, Relief, LookA[Look], LookB[Look], %d, %d, Pw, Eye, %s, T);" % (BLOT, LAYERS.index("plaster"), AIR)


def solid(grain, relief, name="M_Street", more="", **props):
    """What nearly everything solid in a street is drawn with (`more`: code after it, a mask)."""
    g = Graph(name, **props)
    g.vertex_colour()
    g.uv()
    g.side()
    g.uv("Share", 1, slope=False)
    g.paint()
    g.array("Grain", grain)
    g.array("Relief", relief, True)
    g.add("Pw", g.node(unreal.MaterialExpressionWorldPosition))
    g.eye()
    g.time()
    g.weather()
    return g.finish(table() + SOLID + more, tangent=True, mask=bool(more))


def make(folder, repo, held=False):
    """Everything, from what Tools/make_streets.py wrote: {the shapes' material name: material}. `held`: the grains, the
    carpets and the cars' pictures as they are (77 MB that need not be sent again when only a shader's inputs changed)."""
    kept = lambda n: EAL.load_asset("%s/%s" % (TEXTURES, n))  # noqa: E731
    grain, relief = (kept("T_StreetGrain"), kept("T_StreetRelief")) if held else surfaces(folder)
    sheet = picture("T_StreetPrint", os.path.join(folder, "print.png"), "colour")
    rugs = kept("T_StreetCarpets") if held else picture("T_StreetCarpets", os.path.join(folder, "carpet.png"), "colour")
    out = {}

    def begin(name, uv=True, **props):
        g = Graph(name, **props)
        g.vertex_colour()
        if uv:
            g.uv()
        return g

    out["street"] = solid(grain, relief)

    thin = dict(two_sided=True, shading_model=unreal.MaterialShadingModel.MSM_TWO_SIDED_FOLIAGE)
    g = begin("M_StreetCloth", **thin)
    g.uv("Share", 1, slope=False)
    g.paint()
    g.array("Grain", grain)
    g.array("Relief", relief, True)
    g.weather()
    g.wind()
    out["cloth"] = lit_through(g, "float3 Through; FWowSurface S = WowStreetCloth(float4(VRgb, VA), Uv, Uvx, Uvy, Share, Inst, Any, Grain, Relief, %d, %d, %s, Through); S.Glow = Through;" % (LAYERS.index("weave"), BLOT, AIR))

    form = picture("T_StreetForm", os.path.join(folder, "form.png"), "mask")
    for name, mask in (("M_StreetPrint", False), ("M_StreetMural", True)):
        g = begin(name, **(dict(blend_mode=unreal.BlendMode.BLEND_MASKED) if mask else {}))
        g.side()
        g.any()
        g.picture("Sheet", sheet, "colour")
        g.picture("Form", form, "mask")
        g.array("Grain", grain)
        g.add("Pw", g.node(unreal.MaterialExpressionWorldPosition))
        g.eye()
        g.time()
        g.night()
        g.weather()
        out["mural" if mask else "print"] = g.finish("float Mask; FWowSurface S = WowStreetPrint(Nw, float4(VRgb, VA), Uv, Uvx, Uvy, Any, Sheet, Form, Grain, %d, %d, Pw, Eye, %s, Night, T, Mask); OutMask = Mask;" % (BLOT, LAYERS.index("rust"), AIR), tangent=True, mask=mask)

    # Carpets and lettered banners: a picture woven or painted on cloth.
    g = begin("M_StreetRug", **thin)
    g.any()
    g.picture("Sheet", rugs, "colour")
    g.array("Relief", relief, True)
    g.wind()
    out["rug"] = lit_through(g, """FWowSurface S = (FWowSurface)0;
S.Color = Sheet.SampleGrad(WOW_CLAMP, Uv, Uvx, Uvy).rgb * WowLinear(VRgb) * (0.9 + 0.2 * Any);
S.Rough = 0.97; S.Spec = 0.12; S.AO = 1.0;
S.Normal = WowReliefAt(Relief, float3(Uv * 90.0, %d), Uvx * 90.0, Uvy * 90.0, 0.5);
S.Glow = S.Color * 0.18;""" % LAYERS.index("weave"))
    path = HOME + "/MI_StreetBanner"
    banner = EAL.load_asset(path) if EAL.does_asset_exist(path) else cm.TOOLS.create_asset("MI_StreetBanner", HOME, unreal.MaterialInstanceConstant, unreal.MaterialInstanceConstantFactoryNew())
    MEL.set_material_instance_parent(banner, out["rug"])
    MEL.set_material_instance_texture_parameter_value(banner, "Sheet", sheet)
    MEL.update_material_instance(banner)
    EAL.save_loaded_asset(banner)
    out["banner"] = banner

    g = begin("M_StreetGlow", uv=False)
    g.any()
    g.night()
    g.time()
    out["glow"] = g.finish("FWowSurface S = WowStreetGlow(float4(VRgb, VA), Any, Night, T);", tangent=True)

    # A fountain's water: still in its basin but for rings; where it falls, streaks of it.
    g = begin("M_StreetWater")
    g.array("Relief", relief, True)
    g.time()
    out["water"] = g.finish("""FWowSurface S = (FWowSurface)0;
float2 A = Uv * 0.9 + T * float2(0.05, 0.03), B = Uv * 1.7 - T * float2(0.04, 0.07);
float2 W = Relief.SampleGrad(WOW_WRAP, float3(A, %d), Uvx * 0.9, Uvy * 0.9).rg + Relief.SampleGrad(WOW_WRAP, float3(B, %d), Uvx * 1.7, Uvy * 1.7).rg - 1.0;
float Ring = sin(length(Uv) * 26.0 - T * 6.0) * 0.05 / (0.6 + length(Uv));
S.Color = WowLinear(VRgb) * 0.35; S.Rough = 0.05; S.Spec = 0.6; S.AO = 1.0;
S.Normal = normalize(float3(W * 0.5 + Ring * normalize(Uv + 0.001), 1.0));""" % (LAYERS.index("dirt"), LAYERS.index("dirt")), tangent=True)
    g = begin("M_StreetFall", blend_mode=unreal.BlendMode.BLEND_MASKED, two_sided=True)
    g.array("Grain", grain)
    g.time()
    out["fall"] = g.finish("""FWowSurface S = (FWowSurface)0;
float2 At = float2(Uv.x * 0.35, Uv.y * 0.3 - T * 0.85);
float K = Grain.SampleLevel(WOW_WRAP, float3(At, %d), 1.0).b * 0.65 + Grain.SampleLevel(WOW_WRAP, float3(At * float2(3.1, 2.0), %d), 1.0).r * 0.35;
S.Color = 0.55 + 0.35 * K; S.Rough = 0.12; S.Spec = 0.6; S.AO = 1.0; S.Normal = normalize(float3(K - 0.5, 0.2 * K, 1.0));
OutMask = K * (1.15 - 0.55 * Uv.y);""" % (BLOT, BLOT), tangent=True, mask=True)

    # The cars' paint, by the instance.
    for name in ("sedan", "classic", "minibus", "pickup"):
        base = os.path.join(repo, "assets", "vehicles", "own", name, name)
        pictures = {k: kept("T_Street_%s_%s" % (name, k)) if held else picture("T_Street_%s_%s" % (name, k), "%s_%s.png" % (base, f), kind) for k, f, kind in (("diff", "diff_2k", "colour"), ("mre", "mre_1k", "mask"), ("nor", "nor_1k", "normal"))}
        if "car" not in out:
            out["car"] = car_paint(pictures, grain)
        path = "%s/MI_StreetCar_%s" % (HOME, name)
        m = EAL.load_asset(path) if EAL.does_asset_exist(path) else cm.TOOLS.create_asset("MI_StreetCar_" + name, HOME, unreal.MaterialInstanceConstant, unreal.MaterialInstanceConstantFactoryNew())
        MEL.set_material_instance_parent(m, out["car"])
        for k, t in pictures.items():
            MEL.set_material_instance_texture_parameter_value(m, k, t)
        MEL.update_material_instance(m)
        EAL.save_loaded_asset(m)
        out["car_" + name] = m
    out["steam"] = steam(grain)
    out.update(harm(grain, relief))
    return out


def car_paint(pictures, grain):
    """A car's skin: its picture's colour and the instance's paint, flakes of metal in it, and lacquer over it (a clear
    coat) that shows the street and the sky; dust on what looks up, thin on most, thick on a few that stand long."""
    g = Graph("M_StreetCar", shading_model=unreal.MaterialShadingModel.MSM_CLEAR_COAT)
    g.vertex_colour()
    g.uv()
    g.side()
    g.paint()
    for k, kind in (("diff", "colour"), ("mre", "mask"), ("nor", "normal")):
        g.picture(k, pictures[k], kind)
    g.array("Grain", grain)
    g.weather()
    m = g.finish("float Coat, CoatRough; FWowSurface S = WowCarPaint(diff, mre, nor, Grain, %d, Uv, Uvx, Uvy, Nw, Inst, Any, %s, Coat, CoatRough); OutMask = Coat; S.Glow = 0;\nOutCoatRough = CoatRough;" % (BLOT, AIR),
                 tangent=True, more=("OutCoatRough",))
    c = MEL.get_material_property_input_node(m, P.MP_BASE_COLOR)
    for pin, prop in (("OutMask", P.MP_CUSTOM_DATA0), ("OutCoatRough", P.MP_CUSTOM_DATA1)):
        if not MEL.connect_material_property(c, pin, prop):
            unreal.log_error("[streets] M_StreetCar: %s goes nowhere" % pin)
    done(m)
    return m


def harm(grain, relief):
    """What a car and a stall are made of once they have been hit, and a fire (UWowStreetHarm puts them on)."""
    from looks import NUMBER
    out = {}
    # A stall as it was, but for the fruit that lay on it.
    out["bare"] = solid(grain, relief, "M_StreetBare", "\nOutMask = WowLeftOnStall(float4(VRgb, VA), %d);" % NUMBER["skin"], blend_mode=unreal.BlendMode.BLEND_MASKED)

    g = Graph("M_StreetBurnt", blend_mode=unreal.BlendMode.BLEND_MASKED, two_sided=True)
    g.vertex_colour()
    g.side()
    g.any()
    g.time()
    g.add("Heat", g.node(unreal.MaterialExpressionScalarParameter, parameter_name="Heat", default_value=0.0, use_custom_primitive_data=True, primitive_data_index=0))
    # (In the car's own space, whichever way it stands.)
    def local(cls):
        n = g.node(cls)
        return n
    place = local(unreal.MaterialExpressionLocalPosition)
    g.add("Pl", place)
    out["burnt"] = g.finish("float Mask; FWowSurface S = WowBurnt(Nw, float4(VRgb, VA), Pl, Any, Heat, T, %d, %d, false, Mask); OutMask = Mask;" % (NUMBER["glass"], NUMBER["rubber"]), tangent=True, mask=True)
    g.custom("buckled", "return WowBuckled(Pl, N, Any);", [("Pl", place), ("N", g.node(unreal.MaterialExpressionVertexNormalWS)), ("Any", g.node(unreal.MaterialExpressionPerInstanceRandom))], P.MP_WORLD_POSITION_OFFSET)
    done(g.m)

    g = Graph("M_StreetFire", blend_mode=unreal.BlendMode.BLEND_ADDITIVE, two_sided=True, shading_model=unreal.MaterialShadingModel.MSM_UNLIT)
    g.uv(slope=False)
    g.uv("Share", 1, slope=False)
    g.time()
    heat = g.node(unreal.MaterialExpressionScalarParameter, parameter_name="Burns", default_value=1.0, use_custom_primitive_data=True, primitive_data_index=0)
    g.add("Burns", heat)
    zero = g.node(unreal.MaterialExpressionConstant3Vector)
    origin = g.node(unreal.MaterialExpressionTransformPosition, transform_source_type=unreal.MaterialPositionTransformSource.TRANSFORMPOSSOURCE_INSTANCE,
                    transform_type=unreal.MaterialPositionTransformSource.TRANSFORMPOSSOURCE_WORLD)
    MEL.connect_material_expressions(zero, "", origin, "")
    at = g.node(unreal.MaterialExpressionWorldPosition, world_position_shader_offset=unreal.WorldPositionIncludedOffsets.WPT_EXCLUDE_ALL_SHADER_OFFSETS)
    out["fire"] = g.finish("FWowSurface S = (FWowSurface)0; S.Normal = float3(0, 0, 1); S.Glow = WowFlame(Uv, Share, Burns, T) * 2.2;", tangent=True)
    g.custom("stands", "return WowFlameStands(At, O, Eye, Uv, Share, 1.0, Burns, T);", [("At", at), ("O", origin), ("Eye", g.node(unreal.MaterialExpressionCameraPositionWS)),
             ("Uv", g.node(unreal.MaterialExpressionTextureCoordinate)), ("Share", g.node(unreal.MaterialExpressionTextureCoordinate, coordinate_index=1)), ("Burns", heat),
             ("T", g.node(unreal.MaterialExpressionTime))], P.MP_WORLD_POSITION_OFFSET)
    done(g.m)
    return out


def done(m):
    """Compiled again after something was joined to it, and kept."""
    for e in MEL.recompile_material(m) or []:
        unreal.log_error("[streets] %s: %s" % (m.get_name(), e))
    EAL.save_loaded_asset(m)


def lit_through(g, code):
    """Finishes a thin material. What `S.Glow` holds is the light that passes through it: it goes to the
    subsurface colour, and the thing itself does not glow."""
    m = g.finish(code, tangent=True)
    c = MEL.get_material_property_input_node(m, P.MP_BASE_COLOR)
    black = MEL.create_material_expression(m, unreal.MaterialExpressionConstant3Vector, -300, 500)
    if not (MEL.connect_material_property(c, "OutGlow", P.MP_SUBSURFACE_COLOR) and MEL.connect_material_property(black, "", P.MP_EMISSIVE_COLOR)):
        unreal.log_error("[streets] %s: its light goes nowhere" % m.get_name())
    for e in MEL.recompile_material(m) or []:
        unreal.log_error("[streets] %s: %s" % (m.get_name(), e))
    EAL.save_loaded_asset(m)
    return m


def steam(grain):
    """Steam from a pot, smoke from a grill: soft cards that rise, widen and thin out, turned to the eye."""
    g = Graph("M_StreetSteam", blend_mode=unreal.BlendMode.BLEND_TRANSLUCENT, two_sided=True, translucency_lighting_mode=unreal.TranslucencyLightingMode.TLM_VOLUMETRIC_NON_DIRECTIONAL)
    g.uv()
    g.uv("Share", 1, slope=False)
    g.time()
    g.array("Grain", grain)
    zero = g.node(unreal.MaterialExpressionConstant3Vector)
    origin = g.node(unreal.MaterialExpressionTransformPosition, transform_source_type=unreal.MaterialPositionTransformSource.TRANSFORMPOSSOURCE_INSTANCE,
                    transform_type=unreal.MaterialPositionTransformSource.TRANSFORMPOSSOURCE_WORLD)
    MEL.connect_material_expressions(zero, "", origin, "")
    at = g.node(unreal.MaterialExpressionWorldPosition, world_position_shader_offset=unreal.WorldPositionIncludedOffsets.WPT_EXCLUDE_ALL_SHADER_OFFSETS)
    g.custom("rise", "return WowSteamRise(At, O, Eye, Uv, Share, T);", [("At", at), ("O", origin), ("Eye", g.node(unreal.MaterialExpressionCameraPositionWS)), ("Uv", g.node(unreal.MaterialExpressionTextureCoordinate)),
             ("Share", g.node(unreal.MaterialExpressionTextureCoordinate, coordinate_index=1)), ("T", g.node(unreal.MaterialExpressionTime))], P.MP_WORLD_POSITION_OFFSET)
    m = g.finish("FWowSurface S = (FWowSurface)0; S.Normal = float3(0, 0, 1); S.Rough = 1.0; S.AO = 1.0; S.Color = Share.y > 0.5 ? 0.4 : 0.85;\nOutMask = WowSteamThick(Uv, Uvx, Uvy, Share, T, Grain, %d);" % BLOT, tangent=True)
    if not MEL.connect_material_property(MEL.get_material_property_input_node(m, P.MP_BASE_COLOR), "OutMask", P.MP_OPACITY):
        unreal.log_error("[streets] M_StreetSteam: no opacity")
    for e in MEL.recompile_material(m) or []:
        unreal.log_error("[streets] M_StreetSteam: %s" % e)
    EAL.save_loaded_asset(m)
    return m
