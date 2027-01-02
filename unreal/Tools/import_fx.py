"""The effects' pictures, shapes, sounds and materials in Unreal, and the set the game draws with
(UWowFxSet, /Game/Fx/WowFxSet). First, outside the editor (needs numpy, scipy, Pillow):
    python3 unreal/Tools/make_fx.py                 the pictures, shapes and sounds, into Import/Fx
    python3 unreal/Tools/make_surfaces.py riyadh    what the district's walls are made of
then:
    UnrealEditor-Cmd WorldOfWarriors.uproject -run=pythonscript -script="Tools/import_fx.py" -AllowCommandletRendering
Options: any of pictures shapes sounds looks marks (part of looks) surfaces set (none: all). The materials' code is
Shaders/WowFx.ush; what each is told, Fx/WowFxCards.cpp and Fx/WowFxSubsystem's parts."""

import json
import os
import sys

import unreal

HERE = os.path.dirname(os.path.abspath(__file__))
ROOT = os.path.dirname(HERE)
SOURCE = os.path.join(ROOT, "Import", "Fx")
HOME = "/Game/Fx"
MEL = unreal.MaterialEditingLibrary
EAL = unreal.EditorAssetLibrary
TOOLS = unreal.AssetToolsHelpers.get_asset_tools()
F = {1: unreal.CustomMaterialOutputType.CMOT_FLOAT1, 2: unreal.CustomMaterialOutputType.CMOT_FLOAT2,
     3: unreal.CustomMaterialOutputType.CMOT_FLOAT3, 4: unreal.CustomMaterialOutputType.CMOT_FLOAT4}
P = unreal.MaterialProperty
D = unreal.MaterialDomain
B = unreal.BlendMode
T = unreal.TranslucencyLightingMode


def say(text):
    unreal.log_warning("[fx] " + text)


def bring(file, name=None, folder=HOME):
    task = unreal.AssetImportTask()
    for k, v in dict(filename=os.path.join(SOURCE, file), destination_path=folder, destination_name=name or os.path.splitext(file)[0], automated=True, replace_existing=True, save=False).items():
        task.set_editor_property(k, v)
    TOOLS.import_asset_tasks([task])


# ---- Pictures: which hold colour, and how each is kept

PICTURES = {"T_FxFire": "BC7", "T_FxBlast": "BC7", "T_FxBlastHeat": "BC7", "T_FxPuff": "BC7", "T_FxWisp": "BC7", "T_FxBits": "BC7", "T_FxHoles": "COLOUR",
            "T_FxHolesShape": "BC7", "T_FxBlood": "GREY", "T_FxGush": "MASKS", "T_FxDust": "MASKS", "T_FxScorch": "BC7", "T_FxFlash": "GREY", "T_FxScreen": "MASKS"}


def pictures():
    kinds = {"BC7": unreal.TextureCompressionSettings.TC_BC7, "MASKS": unreal.TextureCompressionSettings.TC_MASKS, "GREY": unreal.TextureCompressionSettings.TC_GRAYSCALE,
             "COLOUR": unreal.TextureCompressionSettings.TC_BC7}
    drawn = [n for n in PICTURES if os.path.exists(os.path.join(SOURCE, n + ".png"))]      # (what was not drawn again stays as it is)
    for name in drawn:
        kind = PICTURES[name]
        bring(name + ".png")
        t = EAL.load_asset("%s/%s" % (HOME, name))
        t.set_editor_property("compression_settings", kinds[kind])
        t.set_editor_property("srgb", kind == "COLOUR")
        t.set_editor_property("virtual_texture_streaming", False)
        t.set_editor_property("lod_group", unreal.TextureGroup.TEXTUREGROUP_EFFECTS)     # (smaller on phones: Tools/phone_pictures.py)
        t.set_editor_property("never_stream", True)     # (an effect lasts less than a picture takes to stream in)
        EAL.save_loaded_asset(t)
    say("pictures brought in: " + ", ".join(drawn))
    if not os.path.exists(os.path.join(SOURCE, "T_FxNoiseFlat.png")):
        return
    # The noise that fills space: its 64 slices lie side by side on one sheet.
    bring("T_FxNoiseFlat.png", "T_FxNoiseFlat")
    flat = EAL.load_asset(HOME + "/T_FxNoiseFlat")
    for k, v in (("srgb", False), ("compression_settings", unreal.TextureCompressionSettings.TC_VECTOR_DISPLACEMENTMAP), ("mip_gen_settings", unreal.TextureMipGenSettings.TMGS_NO_MIPMAPS), ("never_stream", True)):
        flat.set_editor_property(k, v)
    EAL.save_loaded_asset(flat)
    path = HOME + "/VT_FxNoise"
    vt = EAL.load_asset(path) if EAL.does_asset_exist(path) else TOOLS.create_asset("VT_FxNoise", HOME, unreal.VolumeTexture, unreal.VolumeTextureFactory())
    vt.set_editor_property("source2d_texture", flat)
    vt.set_editor_property("source2d_tile_size_x", 64)
    vt.set_editor_property("source2d_tile_size_y", 64)
    vt.set_editor_property("srgb", False)
    vt.set_editor_property("compression_settings", unreal.TextureCompressionSettings.TC_VECTOR_DISPLACEMENTMAP)
    vt.set_editor_property("mip_gen_settings", unreal.TextureMipGenSettings.TMGS_NO_MIPMAPS)
    EAL.save_loaded_asset(vt)
    say("%d pictures; the noise is %s" % (len(PICTURES), vt.get_path_name()))


# ---- Shapes and sounds

SHAPES = ("CaseRifle", "CasePistol", "CaseShotgun", "Rain", "Box")


def shapes():
    for name in SHAPES:
        new = HOME + "/New"
        path = "%s/SM_Fx%s" % (HOME, name)
        bring("SM_Fx%s.gltf" % name, folder=new)
        made = [EAL.load_asset(a) for a in EAL.list_assets(new, recursive=True)]
        made = [a for a in made if isinstance(a, unreal.StaticMesh)]
        if len(made) != 1:
            unreal.log_error("[fx] %s: %d meshes came in" % (name, len(made)))
            continue
        if EAL.does_asset_exist(path):
            EAL.consolidate_assets(made[0], [EAL.load_asset(path)])
            EAL.delete_asset(path)
        EAL.rename_loaded_asset(made[0], path)
        EAL.delete_directory(new)
        m = EAL.load_asset(path)
        n = m.get_editor_property("nanite_settings")
        n.set_editor_property("enabled", False)
        m.set_editor_property("nanite_settings", n)
        # (The rain's places are numbers, not pictures: kept whole. And nothing of these casts a field.)
        unreal.WowFxLibrary.keep_whole(m)
        EAL.save_loaded_asset(m)
        b = m.get_bounding_box()
        say("%s: %s to %s" % (name, b.min, b.max))


SOUNDS = {"thunder_1": False, "thunder_2": False, "thunder_3": False, "sandstorm": True, "drips": True, "train": True}


def sounds():
    for name, loops in SOUNDS.items():
        bring(name + ".wav", name, HOME + "/Sounds")
        s = EAL.load_asset("%s/Sounds/%s" % (HOME, name))
        s.set_editor_property("looping", loops)
        EAL.save_loaded_asset(s)


# ---- Materials

def weather():
    """What the weather tells every material (UWowFxSubsystem::StepRain): how wet, how hard it rains,
    how much sand is in the air, how much of it has lain down since the last rain, the wind (m/s)."""
    path = HOME + "/MPC_Weather"
    if EAL.does_asset_exist(path):
        c = EAL.load_asset(path)
        numbers = list(c.get_editor_property("scalar_parameters"))
        if "Laid" not in [str(p.get_editor_property("parameter_name")) for p in numbers]:
            p = unreal.CollectionScalarParameter()
            p.set_editor_property("parameter_name", "Laid")
            p.set_editor_property("default_value", 0.0)
            c.set_editor_property("scalar_parameters", numbers + [p])
            EAL.save_loaded_asset(c)
        return c
    c = TOOLS.create_asset("MPC_Weather", HOME, unreal.MaterialParameterCollection, unreal.MaterialParameterCollectionFactoryNew())
    numbers = []
    for name in ("Wet", "Rain", "Dust", "Laid"):
        p = unreal.CollectionScalarParameter()
        p.set_editor_property("parameter_name", name)
        p.set_editor_property("default_value", 0.0)
        numbers.append(p)
    c.set_editor_property("scalar_parameters", numbers)
    w = unreal.CollectionVectorParameter()
    w.set_editor_property("parameter_name", "Wind")
    w.set_editor_property("default_value", unreal.LinearColor(0, 0, 0, 0))
    c.set_editor_property("vector_parameters", [w])
    EAL.save_loaded_asset(c)
    return c


class Look:
    """One material: a Custom node that calls into WowFx.ush, what goes in, where its answers go."""

    def __init__(self, name, **props):
        path = "%s/M_Fx%s" % (HOME, name)
        self.m = EAL.load_asset(path) if EAL.does_asset_exist(path) else TOOLS.create_asset("M_Fx" + name, HOME, unreal.Material, unreal.MaterialFactoryNew())
        MEL.delete_all_material_expressions(self.m)
        for k, v in props.items():
            self.m.set_editor_property(k, v)
        self.y = -600
        self.inputs = []

    def node(self, cls, **props):
        self.y += 90
        n = MEL.create_material_expression(self.m, getattr(unreal, "MaterialExpression" + cls), -900, self.y)
        for k, v in props.items():
            n.set_editor_property(k, v)
        return n

    def add(self, name, node, pin=""):
        self.inputs.append((name, node, pin))
        return node

    def wire(self, a, pin, b, to):
        if not MEL.connect_material_expressions(a, pin, b, to):
            unreal.log_error("[fx] %s: %s not connected" % (self.m.get_name(), to))

    def uv(self, *which):
        for k in which:
            self.add("Uv%d" % k, self.node("TextureCoordinate", coordinate_index=k))

    def colour(self):
        n = self.node("VertexColor")
        self.add("Rgb", n)
        self.add("A", n, "A")

    def number(self, name, value=0.0):
        self.add(name, self.node("ScalarParameter", parameter_name=name, default_value=value))

    def vector(self, name, value=(0, 0, 0, 0)):
        n = self.node("VectorParameter", parameter_name=name, default_value=unreal.LinearColor(*value))
        both = self.node("AppendVector")
        self.wire(n, "", both, "A")
        self.wire(n, "A", both, "B")
        self.add(name, both)

    def picture(self, name, asset, kind="COLOR", parameter=False):
        t = EAL.load_asset(asset if asset.startswith("/") else "%s/%s" % (HOME, asset))
        kinds = {"COLOR": unreal.MaterialSamplerType.SAMPLERTYPE_COLOR, "LINEAR": unreal.MaterialSamplerType.SAMPLERTYPE_LINEAR_COLOR, "MASKS": unreal.MaterialSamplerType.SAMPLERTYPE_MASKS,
                 "GREY": unreal.MaterialSamplerType.SAMPLERTYPE_LINEAR_GRAYSCALE}
        props = dict(texture=t, sampler_type=kinds[kind])
        if parameter:
            props["parameter_name"] = name
        self.add(name, self.node("TextureObjectParameter" if parameter else "TextureObject", **props))

    def eye(self, depth=True):
        self.add("Eye", self.node("CameraPositionWS"))
        self.add("At", self.node("WorldPosition"))
        if depth:
            self.add("Depth", self.node("SceneDepth"))

    def custom(self, code, returns, outs=(), what="", inputs=None, vertex=False):
        c = MEL.create_material_expression(self.m, unreal.MaterialExpressionCustom, -300, 200 if vertex else 0)
        c.set_editor_property("output_type", F[returns])
        c.set_editor_property("description", what or self.m.get_name())
        c.set_editor_property("include_file_paths", ["/Project/WowFx.ush"])
        ins = []
        for name, _, _ in (self.inputs if inputs is None else inputs):
            i = unreal.CustomInput()
            i.set_editor_property("input_name", name)
            ins.append(i)
        c.set_editor_property("inputs", ins)
        more = []
        for name, n in outs:
            o = unreal.CustomOutput()
            o.set_editor_property("output_name", name)
            o.set_editor_property("output_type", F[n])
            more.append(o)
        c.set_editor_property("additional_outputs", more)
        c.set_editor_property("code", code)
        for name, node, pin in (self.inputs if inputs is None else inputs):
            self.wire(node, pin, c, name)
        return c

    def to(self, node, pin, where):
        if not MEL.connect_material_property(node, pin, where):
            unreal.log_error("[fx] %s: %s not connected" % (self.m.get_name(), where))

    def done(self, usage=()):
        for u in usage:
            MEL.set_base_material_usage(self.m, u, True)
        errors = MEL.recompile_material(self.m)
        for e in errors or []:
            unreal.log_error("[fx] %s: %s" % (self.m.get_name(), e))
        EAL.save_loaded_asset(self.m)
        return self.m


# A card melts before it fills the eye, and where it meets a wall (over Uv3.x).
NEAR = "float Near = saturate((length(At - Eye) - 12.0) / 45.0) * saturate((Behind - Parameters.ScreenPosition.w) / max(Uv3.x, 0.5)); "


def card(name, soft=False, **props):
    g = Look(name, two_sided=True, **props)
    g.uv(0, 1, 2, 3)
    g.colour()
    g.add("Eye", g.node("CameraPositionWS"))
    g.add("At", g.node("WorldPosition"))
    if soft:
        g.add("Behind", g.node("SceneDepth"))
    return g


def smoke_card(name, sheet, blast=False):
    g = card(name, True, material_domain=D.MD_SURFACE, blend_mode=B.BLEND_TRANSLUCENT, shading_model=unreal.MaterialShadingModel.MSM_DEFAULT_LIT,
             translucency_lighting_mode=T.TLM_VOLUMETRIC_DIRECTIONAL, translucency_directional_lighting_intensity=1.5)
    g.picture("Sheet", sheet, "LINEAR")
    if blast:
        g.picture("Heat", "T_FxBlastHeat", "LINEAR")
    code = NEAR + "float3 N; float4 S = FxSmoke(Sheet, SheetSampler, Uv0, Uv1, Uv2.x, Rgb, A, 0.65, N); Normal = N; Cover = S.a * Near;\n"
    if blast:
        code += """float2 H = lerp(Heat.Sample(HeatSampler, Uv0).rg, Heat.Sample(HeatSampler, Uv1).rg, Uv2.x);
float Hot = H.r * 1.5 * Uv2.y;
Glow = FxHeat(Hot) * 58.0 * A;
S.rgb = lerp(S.rgb, float3(0.035, 0.031, 0.028) * (0.6 + 0.7 * lerp(Sheet.Sample(SheetSampler, Uv0).b, Sheet.Sample(SheetSampler, Uv1).b, Uv2.x)), saturate(H.g * 1.15));"""
    else:
        code += "Glow = 0;"
    c = g.custom(code + "\nreturn S.rgb;", 3, (("Normal", 3), ("Cover", 1), ("Glow", 3)))
    g.to(c, "return", P.MP_BASE_COLOR)
    g.to(c, "Normal", P.MP_NORMAL)
    if blast:
        g.to(c, "Glow", P.MP_EMISSIVE_COLOR)
    one = g.node("Constant", r=1.0)
    g.to(one, "", P.MP_ROUGHNESS)
    g.to(c, "Cover", P.MP_OPACITY)
    return g.done()


def glow_card(name, code, sheet=None):
    g = card(name, True, material_domain=D.MD_SURFACE, blend_mode=B.BLEND_ADDITIVE, shading_model=unreal.MaterialShadingModel.MSM_UNLIT, enable_responsive_aa=True)
    if sheet:
        g.picture("Sheet", sheet, "GREY")
    c = g.custom(NEAR + code, 3)
    g.to(c, "", P.MP_EMISSIVE_COLOR)
    return g.done()


def mark(name, sheets, code, shine=None, lies=True):
    """A decal; `shine`: how much it mirrors, where that is not the usual. `lies`: only on what faces it (a kerb's side, a
    post standing in it, would draw it out in streaks)."""
    g = Look(name, material_domain=D.MD_DEFERRED_DECAL, blend_mode=B.BLEND_TRANSLUCENT)
    g.uv(0)
    g.add("Mark", g.node("DecalColor"), "RGBA")
    g.add("Life", g.node("DecalLifetimeOpacity"))
    for n, asset, kind in sheets:
        g.picture(n, asset, kind)
    if lies:
        g.add("At", g.node("WorldPosition"))
        g.add("Faces", g.node("ObjectOrientation"))
        code = code.replace("return ", "float3 C = ") + " Cover *= FxLies(At, Faces); return C;"
    c = g.custom(code, 3, (("Normal", 3), ("Rough", 1), ("Metal", 1), ("Cover", 1)))
    for pin, where in (("return", P.MP_BASE_COLOR), ("Normal", P.MP_NORMAL), ("Rough", P.MP_ROUGHNESS), ("Metal", P.MP_METALLIC), ("Cover", P.MP_OPACITY)):
        g.to(c, pin, where)
    if shine is not None:
        g.to(g.node("Constant", r=shine), "", P.MP_SPECULAR)
    return g.done()


def marks():
    """What bullets, blood and blasts leave on walls, ground and clothes."""
    mark("Hole", (("Tone", "T_FxHoles", "COLOR"), ("Shape", "T_FxHolesShape", "LINEAR")), "return FxHole(Tone, Shape, Uv0, Mark, Life, Normal, Rough, Metal, Cover);")
    mark("Blood", (("Sheet", "T_FxBlood", "GREY"),), "Metal = 0; return FxBlood(Sheet, Uv0, Mark, Life, 0.0, Normal, Rough, Cover);", 0.3)
    mark("BloodCloth", (("Sheet", "T_FxBlood", "GREY"),), "Metal = 0; return FxBlood(Sheet, Uv0, Mark, Life, 1.0, Normal, Rough, Cover);", 0.25, False)
    mark("Scorch", (("Sheet", "T_FxScorch", "LINEAR"),), "Metal = 0; return FxScorch(Sheet, Uv0, Mark, Life, Normal, Rough, Cover);")


def looks():
    weather()
    for name, sheet in (("Puff", "T_FxPuff"), ("Wisp", "T_FxWisp")):
        smoke_card(name, sheet)
    smoke_card("Blast", "T_FxBlast", True)

    # Dust and grit struck out of a wall.
    g = card("Struck", True, material_domain=D.MD_SURFACE, blend_mode=B.BLEND_TRANSLUCENT, shading_model=unreal.MaterialShadingModel.MSM_DEFAULT_LIT,
             translucency_lighting_mode=T.TLM_VOLUMETRIC_DIRECTIONAL, translucency_directional_lighting_intensity=1.3)
    g.picture("Sheet", "T_FxDust", "MASKS")
    g.picture("Noise", "VT_FxNoise", "LINEAR")
    c = g.custom(NEAR + "float3 C = FxStruck(Sheet, SheetSampler, Noise, Uv0, Uv1, Uv2.x, Uv3.y, Rgb, A, Normal, Cover); Cover *= Near; return C;", 3, (("Normal", 3), ("Cover", 1)))
    for pin, where in (("return", P.MP_BASE_COLOR), ("Normal", P.MP_NORMAL), ("Cover", P.MP_OPACITY)):
        g.to(c, pin, where)
    g.to(g.node("Constant", r=1.0), "", P.MP_ROUGHNESS)
    g.done()
    g = card("Flash", True, material_domain=D.MD_SURFACE, blend_mode=B.BLEND_ALPHA_COMPOSITE, shading_model=unreal.MaterialShadingModel.MSM_UNLIT, enable_responsive_aa=True)
    g.picture("Sheet", "T_FxFlash", "GREY")
    c = g.custom(NEAR + "float3 C = FxFlash(Sheet, SheetSampler, Uv0, Rgb, A, Uv2.y, Cover) * Near; Cover *= Near; return C;", 3, (("Cover", 1),))
    g.to(c, "return", P.MP_EMISSIVE_COLOR)
    g.to(c, "Cover", P.MP_OPACITY)
    g.done()
    glow_card("Streak", "return FxStreak(float2(1.0 - Uv0.y, Uv0.x), Rgb, A, Uv2.y) * Near;")
    glow_card("Glow", "return FxGlow(Uv0, Rgb, A, Uv2.y) * Near;")

    # A flame: light laid over what is behind it, and a little of that hidden.
    g = card("Fire", True, material_domain=D.MD_SURFACE, blend_mode=B.BLEND_ALPHA_COMPOSITE, shading_model=unreal.MaterialShadingModel.MSM_UNLIT, enable_responsive_aa=True)
    g.picture("Sheet", "T_FxFire", "LINEAR")
    g.picture("Noise", "VT_FxNoise", "LINEAR")
    c = g.custom(NEAR + "float3 C = FxFire(Sheet, SheetSampler, Noise, Uv0, Uv1, Uv2.x, Uv3.y, Rgb, A, Uv2.y, Cover) * Near; Cover *= Near; return C;", 3, (("Cover", 1),))
    g.to(c, "return", P.MP_EMISSIVE_COLOR)
    g.to(c, "Cover", P.MP_OPACITY)
    g.done()

    # Chips and drops: small, lit as solid things are.
    g = card("Bits", material_domain=D.MD_SURFACE, blend_mode=B.BLEND_TRANSLUCENT, shading_model=unreal.MaterialShadingModel.MSM_DEFAULT_LIT,
             translucency_lighting_mode=T.TLM_SURFACE_PER_PIXEL_LIGHTING, enable_responsive_aa=True)
    g.picture("Sheet", "T_FxBits", "LINEAR")
    c = g.custom("""float4 S = Sheet.Sample(SheetSampler, Uv0); float2 N = S.rg * 2.0 - 1.0;
Normal = normalize(float3(N, sqrt(saturate(1.0 - dot(N, N))) + 0.05)); Rough = lerp(0.95, 0.12, Uv2.y); Cover = S.a * A;
return FxCardColour(Rgb) * (0.35 + 0.75 * S.b);""", 3, (("Normal", 3), ("Rough", 1), ("Cover", 1)))
    for pin, where in (("return", P.MP_BASE_COLOR), ("Normal", P.MP_NORMAL), ("Rough", P.MP_ROUGHNESS), ("Cover", P.MP_OPACITY)):
        g.to(c, pin, where)
    g.done()

    # Blood in the air.
    g = card("Gush", True, material_domain=D.MD_SURFACE, blend_mode=B.BLEND_TRANSLUCENT, shading_model=unreal.MaterialShadingModel.MSM_DEFAULT_LIT,
             translucency_lighting_mode=T.TLM_SURFACE_PER_PIXEL_LIGHTING, enable_responsive_aa=True)
    g.picture("Sheet", "T_FxGush", "MASKS")
    c = g.custom(NEAR + "float3 C = FxGush(Sheet, SheetSampler, Uv0, Uv1, Uv2.x, Rgb, A, Normal, Cover); Cover *= Near; return C;", 3, (("Normal", 3), ("Cover", 1)))
    for pin, where in (("return", P.MP_BASE_COLOR), ("Normal", P.MP_NORMAL), ("Cover", P.MP_OPACITY)):
        g.to(c, pin, where)
    g.to(g.node("Constant", r=0.3), "", P.MP_ROUGHNESS)
    g.done()

    g = card("Splash", material_domain=D.MD_SURFACE, blend_mode=B.BLEND_TRANSLUCENT, shading_model=unreal.MaterialShadingModel.MSM_UNLIT, enable_responsive_aa=True)
    c = g.custom("float4 S = FxSplash(Uv0, Uv3.y, Uv2.x, A); Cover = S.a; return S.rgb;", 3, (("Cover", 1),))
    g.to(c, "return", P.MP_EMISSIVE_COLOR)
    g.to(c, "Cover", P.MP_OPACITY)
    g.done()

    marks()

    # Spent cases: brass, dark within, a shell's red plastic.
    g = Look("Case", material_domain=D.MD_SURFACE, blend_mode=B.BLEND_OPAQUE, shading_model=unreal.MaterialShadingModel.MSM_DEFAULT_LIT)
    g.uv(0)
    c = g.custom("""float Part = floor(Uv0.x + 0.5);
Rough = Part < 0.5 ? 0.24 + 0.1 * FxHash(floor(Uv0 * float2(1.0, 9.0))) : Part < 1.5 ? 0.9 : 0.42; Metal = Part < 0.5 ? 1.0 : 0.0;
return Part < 0.5 ? float3(0.83, 0.57, 0.23) : Part < 1.5 ? float3(0.03, 0.026, 0.02) : float3(0.42, 0.018, 0.014);""", 3, (("Rough", 1), ("Metal", 1)))
    for pin, where in (("return", P.MP_BASE_COLOR), ("Rough", P.MP_ROUGHNESS), ("Metal", P.MP_METALLIC)):
        g.to(c, pin, where)
    g.done()

    # The rain: each card's own place is in its second coordinate and its colour; the vertices do the work.
    g = Look("Rain", material_domain=D.MD_SURFACE, blend_mode=B.BLEND_TRANSLUCENT, shading_model=unreal.MaterialShadingModel.MSM_UNLIT, two_sided=True, enable_responsive_aa=True)
    g.uv(0, 1)
    v = g.node("VertexColor")
    g.add("Rgb", v)
    g.add("Eye", g.node("CameraPositionWS"))
    g.add("At", g.node("WorldPosition", world_position_shader_offset=unreal.WorldPositionIncludedOffsets.WPT_EXCLUDE_ALL_SHADER_OFFSETS))
    g.vector("Fallen")
    g.vector("Fall", (0, 0, -950, 0))
    g.number("Amount", 1.0)
    g.picture("Roof", "/Engine/EngineResources/Black", "COLOR", True)
    where = g.custom("float3 W = FxRain(float3(Uv1, Rgb.r), Rgb.b, Uv0, Eye, Fallen.xyz, Fall.xyz, Amount, Roof, 96.0, 50.0, Shown); return W - At;", 3, (("Shown", 1),), "RainPlace")
    g.to(where, "return", P.MP_WORLD_POSITION_OFFSET)
    carried = g.node("VertexInterpolator")
    g.wire(where, "Shown", carried, "")
    seen = g.node("WorldPosition")
    c = g.custom("float4 S = FxRainLook(Uv0, Shown, Seen, Eye); Cover = S.a; return S.rgb;", 3, (("Cover", 1),), "RainLook",
                 [i for i in g.inputs if i[0] in ("Uv0", "Eye")] + [("Shown", carried, ""), ("Seen", seen, "")])
    g.to(c, "return", P.MP_EMISSIVE_COLOR)
    g.to(c, "Cover", P.MP_OPACITY)
    g.done()

    marched = dict(material_domain=D.MD_SURFACE, blend_mode=B.BLEND_TRANSLUCENT, shading_model=unreal.MaterialShadingModel.MSM_UNLIT, disable_depth_test=True, two_sided=False,
                   use_translucency_vertex_fog=False)
    g = Look("Cloud", **marched)
    g.eye()
    g.picture("Noise", "VT_FxNoise", "LINEAR")
    g.vector("Ball", (0, 0, 0, 320))
    g.vector("Drift")
    g.vector("Lee", (0.6, 0.8, 1.6, 0))
    g.vector("Tint", (0.74, 0.745, 0.75, 1))
    g.number("Seed")
    g.number("Thin", 1.0)
    c = g.custom("""float4 S = FxCloud(Noise, Eye, At, Depth, View.ViewForward, Ball, Lee.xyz, Drift.xyz, Seed, Thin, Tint.rgb, Parameters.SvPosition.xy);
Cover = S.a; return S.rgb;""", 3, (("Cover", 1),))
    g.to(c, "return", P.MP_EMISSIVE_COLOR)
    g.to(c, "Cover", P.MP_OPACITY)
    g.done()

    g = Look("Haboob", **marched)
    g.eye()
    g.picture("Noise", "VT_FxNoise", "LINEAR")
    g.vector("Way", (1, 0, 1000, 0))
    g.vector("Roll")
    g.number("Amount", 1.0)
    c = g.custom("""float4 S = FxHaboob(Noise, Eye, At, Depth, View.ViewForward, Way.xy, Way.z, Roll.xyz, Amount, Parameters.SvPosition.xy);
Cover = S.a; return S.rgb;""", 3, (("Cover", 1),))
    g.to(c, "return", P.MP_EMISSIVE_COLOR)
    g.to(c, "Cover", P.MP_OPACITY)
    g.done()

    g = Look("View", material_domain=D.MD_POST_PROCESS, blendable_location=unreal.BlendableLocation.BL_SCENE_COLOR_AFTER_TONEMAPPING)
    scene = g.node("SceneTexture", scene_texture_id=unreal.SceneTextureId.PPI_POST_PROCESS_INPUT0)
    g.add("Scene", scene, "Color")
    g.add("Uv", g.node("ScreenPosition"), "ViewportUV")
    g.picture("Sheet", "T_FxScreen", "MASKS")
    g.add("Far", g.node("SceneTexture", scene_texture_id=unreal.SceneTextureId.PPI_SCENE_DEPTH), "Color")
    g.vector("Hurt")
    g.vector("State")
    g.vector("Lens")
    c = g.custom("return FxView(Uv, Sheet, Far.r, Hurt, State, Lens);", 3)
    g.to(c, "", P.MP_EMISSIVE_COLOR)
    g.done()
    say("materials made")


# ---- The set

def surfaces():
    for f in sorted(os.listdir(SOURCE)):
        if not f.startswith("surfaces_"):
            continue
        city = os.path.splitext(f)[0][9:].capitalize()
        name = "Surfaces_" + city
        path = "%s/%s" % (HOME, name)
        a = EAL.load_asset(path) if EAL.does_asset_exist(path) else made("WowFxSurfaces", name)
        if not a.read(os.path.join(SOURCE, f)):
            unreal.log_error("[fx] %s could not be read" % f)
            continue
        a.modify()
        EAL.save_loaded_asset(a, False)
        say("%s: what %s is made of" % (path, city))


def made(cls, name):
    f = unreal.DataAssetFactory()
    f.set_editor_property("data_asset_class", unreal.load_class(None, "/Script/WorldOfWarriors." + cls))
    return TOOLS.create_asset(name, HOME, None, f)


LOOKS = ("Struck", "Puff", "Wisp", "Blast", "Flash", "Streak", "Glow", "Bits", "Splash", "Gush", "Fire", "Hole", "Blood", "BloodCloth", "Scorch", "Case", "Cloud", "Haboob", "Rain", "View")


def effect_set():
    path = HOME + "/WowFxSet"
    s = EAL.load_asset(path) if EAL.does_asset_exist(path) else made("WowFxSet", "WowFxSet")
    s.set_editor_property("looks", {n: EAL.load_asset("%s/M_Fx%s" % (HOME, n)) for n in LOOKS})
    kinds = {n: EAL.load_asset("%s/SM_Fx%s" % (HOME, n)) for n in SHAPES}
    case = EAL.load_asset(HOME + "/M_FxCase")
    for n, m in kinds.items():
        if n.startswith("Case"):
            m.set_material(0, case)
            EAL.save_loaded_asset(m)
    s.set_editor_property("shapes", kinds)
    heard = {n: EAL.load_asset("%s/Sounds/%s" % (HOME, n)) for n in SOUNDS}
    for n, a in (("rain", "/Game/Audio/Ambience/rain"), ("heartbeat", "/Game/Audio/World/heartbeat")):
        if EAL.does_asset_exist(a):
            heard[n] = EAL.load_asset(a)
    s.set_editor_property("sounds", heard)
    # Where each barrel ends: written by the soldier's export, in the glTF's own axes (metres; the engine
    # reads them as x, z, y).
    with open(os.path.join(HERE, "fx", "muzzles.json"), encoding="utf-8") as f:
        ends = json.load(f)
    s.set_editor_property("muzzles", {n: unreal.Vector(p[0] * 100, p[2] * 100, p[1] * 100) for n, p in ends.items()})
    s.set_editor_property("weather", weather())
    EAL.save_loaded_asset(s)
    say("the set: %d looks, %d shapes, %d sounds" % (len(LOOKS), len(kinds), len(heard)))
    for n in ends:
        path = "/Game/Soldier/Meshes/SM_Gun_%s" % n
        g = EAL.load_asset(path) if EAL.does_asset_exist(path) else None
        if g:
            b = g.get_bounding_box()
            say("%s: %s to %s, muzzle %s" % (n, b.min, b.max, s.get_editor_property("muzzles")[n]))


PARTS = {"pictures": pictures, "shapes": shapes, "sounds": sounds, "looks": looks, "marks": marks, "surfaces": surfaces, "set": effect_set}

if __name__ == "__main__":
    for part in [a for a in sys.argv[1:] if a in PARTS] or [p for p in PARTS if p != "marks"]:
        PARTS[part]()
