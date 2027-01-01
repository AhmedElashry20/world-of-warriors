"""Brings in what a combat operation is drawn with, and fills the set the game reads
(/Game/Op/WowOpSet; World/WowOpSet.h): the transport, its hold and the strip, the parachute, the things on
the ground, the closing circle's wall, their materials (Shaders/WowOp.ush), and the body's poses for the
plane and the air, made on the look set's own skeleton. After
    python3 unreal/Tools/make_plane.py && python3 unreal/Tools/make_chute.py && python3 unreal/Tools/make_gear.py
in the editor's Python, the soldier (import_soldier.py) already there:
    UnrealEditor-Cmd WorldOfWarriors.uproject -run=pythonscript -script="Tools/import_plane.py" -AllowCommandletRendering
With `looks`, `meshes` or `clips` after it, only that part is made again."""

import os
import sys

import unreal

HERE = os.path.dirname(os.path.abspath(__file__))
sys.path.insert(0, HERE)
import city_materials as cm  # noqa: E402

EAL = unreal.EditorAssetLibrary
MEL = unreal.MaterialEditingLibrary
P = unreal.MaterialProperty
SOURCE = os.path.join(os.path.dirname(HERE), "Import", "Op")
HOME = "/Game/Op"
F1, F3, F4 = cm.F1, cm.F3, cm.F4
OPAQUE, MASKED, CLEAR = unreal.BlendMode.BLEND_OPAQUE, unreal.BlendMode.BLEND_MASKED, unreal.BlendMode.BLEND_TRANSLUCENT


def say(text):
    unreal.log_warning("[op] " + text)


def wrong(text):
    unreal.log_error("[op] " + text)


# ---- Materials --------------------------------------------------------------------------------

class Look(cm.Graph):
    """A master of ours: a Custom node over Shaders/WowOp.ush for the surface, another for what bends it."""

    def __init__(self, name, **props):
        path = "%s/Materials/%s" % (HOME, name)
        self.m = EAL.load_asset(path) if EAL.does_asset_exist(path) else cm.TOOLS.create_asset(name, HOME + "/Materials", unreal.Material, unreal.MaterialFactoryNew())
        MEL.delete_all_material_expressions(self.m)
        for k, v in props.items():
            self.m.set_editor_property(k, v)
        self.y = -600
        self.inputs = []
        self.tangent = True     # (what comes out as Normal lies on the surface; else in the world)

    def mark(self):
        n = self.node(unreal.MaterialExpressionVertexColor)
        self.add("MarkRgb", n)
        self.add("MarkA", n, "A")

    def local(self):
        """The place and the way the surface faces, in the mesh's own space (cm)."""
        n = self.node(unreal.MaterialExpressionLocalPosition)
        self.add("Local", n)
        t = self.node(unreal.MaterialExpressionTransform, transform_source_type=unreal.MaterialVectorCoordTransformSource.TRANSFORMSOURCE_WORLD, transform_type=unreal.MaterialVectorCoordTransform.TRANSFORM_LOCAL)
        MEL.connect_material_expressions(self.node(unreal.MaterialExpressionVertexNormalWS), "", t, "")
        self.add("Facing", t)

    def time(self):
        self.add("Time", self.node(unreal.MaterialExpressionTime))

    def into(self, name, source, place):
        """A place or a way of the world's, in the mesh's own space."""
        if place:
            t = self.node(unreal.MaterialExpressionTransformPosition, transform_source_type=unreal.MaterialPositionTransformSource.TRANSFORMPOSSOURCE_WORLD, transform_type=unreal.MaterialPositionTransformSource.TRANSFORMPOSSOURCE_LOCAL)
        else:
            t = self.node(unreal.MaterialExpressionTransform, transform_source_type=unreal.MaterialVectorCoordTransformSource.TRANSFORMSOURCE_WORLD, transform_type=unreal.MaterialVectorCoordTransform.TRANSFORM_LOCAL)
        MEL.connect_material_expressions(source, "", t, "")
        self.add(name, t)

    def sample(self, name, default, kind, pin="RGB"):
        self.add(name, self.node(unreal.MaterialExpressionTextureSampleParameter2D, parameter_name=name, texture=unreal.load_asset(default), sampler_type=kind), pin)

    def own(self, name, first, default=(1, 1, 1, 1)):
        """A colour set on the component itself (custom primitive data from `first`)."""
        return self.add(name, self.node(unreal.MaterialExpressionVectorParameter, parameter_name=name, default_value=unreal.LinearColor(*default), use_custom_primitive_data=True, primitive_data_index=first))

    def custom(self, code, kind, outs, y):
        c = MEL.create_material_expression(self.m, unreal.MaterialExpressionCustom, -300, y)
        c.set_editor_property("output_type", kind)
        c.set_editor_property("description", self.m.get_name())
        c.set_editor_property("include_file_paths", ["/Project/WowOp.ush"])
        ins = []
        for name, _, _ in self.inputs:
            i = unreal.CustomInput()
            i.set_editor_property("input_name", name)
            ins.append(i)
        c.set_editor_property("inputs", ins)
        extra = []
        for name, k in outs:
            o = unreal.CustomOutput()
            o.set_editor_property("output_name", name)
            o.set_editor_property("output_type", k)
            extra.append(o)
        c.set_editor_property("additional_outputs", extra)
        c.set_editor_property("code", code)
        for name, node, pin in self.inputs:
            if not MEL.connect_material_expressions(node, pin, c, name):
                wrong("%s: input %s not connected" % (self.m.get_name(), name))
        return c

    def bend(self, code):
        """Moves the corners by what `code` returns (cm, the mesh's own space). Its inputs are read here alone."""
        c = self.custom(code, F3, [], 700)
        t = MEL.create_material_expression(self.m, unreal.MaterialExpressionTransform, -80, 700)
        t.set_editor_property("transform_source_type", unreal.MaterialVectorCoordTransformSource.TRANSFORMSOURCE_LOCAL)
        t.set_editor_property("transform_type", unreal.MaterialVectorCoordTransform.TRANSFORM_WORLD)
        MEL.connect_material_expressions(c, "", t, "")
        MEL.connect_material_property(t, "", P.MP_WORLD_POSITION_OFFSET)
        self.inputs = []

    def surface(self, code, wires):
        """`code` fills an FOpSurface S; `wires`: which of its fields go to which of the material's."""
        kinds = dict(Normal=F3, Glow=F3, Through=F3, Rough=F1, Metal=F1, Spec=F1, AO=F1, Opacity=F1)
        outs = [("Out" + n, kinds[n]) for n in wires if n != "Color"]
        c = self.custom(code + "\n" + " ".join("Out%s = S.%s;" % (n, n) for n in wires if n != "Color") + "\nreturn S.Color;", F3, outs, 0)
        for n, prop in wires.items():
            if not MEL.connect_material_property(c, "return" if n == "Color" and outs else ("" if n == "Color" else "Out" + n), prop):
                wrong("%s: %s not connected" % (self.m.get_name(), n))
        return self.done()

    def done(self, nanite=True):
        self.m.set_editor_property("tangent_space_normal", self.tangent)
        for usage in ((unreal.MaterialUsage.MATUSAGE_NANITE,) if nanite and self.m.get_editor_property("blend_mode") == OPAQUE else ()) + (unreal.MaterialUsage.MATUSAGE_INSTANCED_STATIC_MESHES,):
            MEL.set_base_material_usage(self.m, usage, True)
        for e in MEL.recompile_material(self.m) or []:
            wrong("%s: %s" % (self.m.get_name(), e))
        EAL.save_loaded_asset(self.m)
        return self.m


SOLID = dict(Color=P.MP_BASE_COLOR, Normal=P.MP_NORMAL, Rough=P.MP_ROUGHNESS, Metal=P.MP_METALLIC, Spec=P.MP_SPECULAR, AO=P.MP_AMBIENT_OCCLUSION)
FLEX = """float K = max(0, (abs(Local.y) - 215.0) / (2020.0 - 215.0));
return float3(0, 0, Flex * K * K);"""      # (WowPlane.cpp: Lift)
MARK = "float4 Mark = float4(MarkRgb, MarkA);\n"


def masters():
    out = {}

    def flex(g):
        g.add("Local", g.node(unreal.MaterialExpressionLocalPosition))
        g.scalar("Flex", 0.0)
        g.bend(FLEX)

    g = Look("M_OpSkin")
    flex(g)
    g.uv()
    g.mark()
    g.local()
    for n, c in (("Sand", (0.43, 0.345, 0.235)), ("Earth", (0.235, 0.165, 0.105)), ("Belly", (0.40, 0.41, 0.40)), ("Band", (0.10, 0.10, 0.10))):
        g.colour(n, c + (1,))
    out["skin"] = g.surface(MARK + "FOpSurface S = OpSkin(Uv, Uvx, Uvy, Local, Facing, Mark, Sand, Earth, Belly, Band);", SOLID)

    for name, bends in (("hard", False), ("wing", True)):
        g = Look("M_OpHard" if not bends else "M_OpHardWing")
        if bends:
            flex(g)
        g.uv()
        g.mark()
        g.colour("Paint", (0.4, 0.4, 0.4, 1))
        for n, v in (("Bare", 0.0), ("Rough", 0.5), ("Wear", 0.3), ("Grit", 0.0)):
            g.scalar(n, v)
        out[name] = g.surface(MARK + "FOpSurface S = OpHard(Uv, Uvx, Uvy, Mark, Paint, Bare, Rough, Wear, Grit);", SOLID)

    g = Look("M_OpCloth")
    g.uv()
    g.mark()
    g.colour("Dye", (0.2, 0.2, 0.15, 1))
    for n, v in (("Weave", 420.0), ("Quilt", 0.0), ("Shine", 0.2)):
        g.scalar(n, v)
    out["cloth"] = g.surface(MARK + "FOpSurface S = OpCloth(Uv, Uvx, Uvy, Mark, Dye, Weave, Quilt, Shine);", SOLID)

    g = Look("M_OpGround")
    g.uv()
    g.mark()
    g.colour("Sand", (0.52, 0.375, 0.235, 1))
    g.colour("Hard", (0.34, 0.27, 0.195, 1))
    g.scalar("Packed", 0.0)
    out["ground"] = g.surface(MARK + "FOpSurface S = OpGround(Uv, Uvx, Uvy, Mark, Sand, Hard, Packed);", SOLID)

    g = Look("M_OpLamp")
    flex(g)
    g.colour("Hue", (1, 0.8, 0.5, 1))
    for n, v in (("Power", 12.0), ("On", 1.0)):
        g.scalar(n, v)
    out["lamp"] = g.surface("FOpSurface S = OpPlain(Hue * 0.22 + 0.02, 0.15); S.Glow = Hue * Power * On;", dict(Color=P.MP_BASE_COLOR, Rough=P.MP_ROUGHNESS, Glow=P.MP_EMISSIVE_COLOR))

    # The cloth overhead: bent by the brakes and the wind, the sun through it, dithered away at its end.
    g = Look("M_OpCanopy", blend_mode=MASKED, two_sided=False, shading_model=unreal.MaterialShadingModel.MSM_TWO_SIDED_FOLIAGE, opacity_mask_clip_value=0.5)
    bend = [("Flutter", 0.35), ("BrakeL", 0.0), ("BrakeR", 0.0), ("Crumple", 0.0)]
    g.tangent = False
    g.add("Local", g.node(unreal.MaterialExpressionLocalPosition))
    g.uv(slope=False)
    g.mark()
    g.time()
    for n, v in bend:
        g.scalar(n, v)
    g.bend(MARK + "return OpCanopyBend(Local, Uv, Mark, Time, Flutter, BrakeL, BrakeR, Crumple);")
    g.uv()
    g.mark()
    g.time()
    g.colour("Dye", (0.255, 0.225, 0.125, 1))
    g.colour("Second", (0.10, 0.105, 0.065, 1))
    for n, v in (("Flutter", 0.35), ("Crumple", 0.0), ("Seen", 1.0), ("Own", 0.0)):
        g.scalar(n, v)
    # (The jumper's own canopy: four colours and how they lie, Player/WowOutfit.cpp.)
    for n in ("Dye0", "Dye1", "Dye2", "Dye3", "Turns0", "Turns1", "Turns2", "Lay"):
        g.colour(n, (0, 0, 0, 1))
    out["canopy"] = g.surface(MARK + """if (Own > 0.5f) { Dye = OpCanopyOwn(Uv, Dye0, Dye1, Dye2, Dye3, Turns0, Turns1, Turns2, Lay); Second = Dye; }
FOpSurface S = OpCanopy(Uv, Uvx, Uvy, Mark, Dye, Second, Time, Flutter, Crumple);
S.Normal = normalize(mul(S.Normal, Parameters.TangentToWorld));
if (Crumple > 0)
{
	// Lying in folds: they face where the folds do, and are dark at their feet.
	float Laid = smoothstep(0.45, 1.0, Crumple);
	float3 Folded = normalize(TransformLocalVectorToWorld(Parameters, OpFoldFacing(Uv, max(length(Uvx) * 7.4, length(Uvy) * 2.7))));
	S.Normal = normalize(lerp(S.Normal, Folded, Laid));
	float Deep = saturate(OpFolds(OpClothMetres(Uv)) / 24.0);
	S.AO *= lerp(1, 0.35 + 0.65 * Deep, Laid);
	S.Color *= lerp(1, 0.62 + 0.42 * Deep, Laid);
	S.Through *= lerp(1, 0.22, Laid);
}
S.Opacity = 0.51 + Seen - InterleavedGradientNoise(Parameters.SvPosition.xy, View.StateFrameIndexMod8);""",
        dict(Color=P.MP_BASE_COLOR, Normal=P.MP_NORMAL, Rough=P.MP_ROUGHNESS, Spec=P.MP_SPECULAR, AO=P.MP_AMBIENT_OCCLUSION, Through=P.MP_SUBSURFACE_COLOR, Opacity=P.MP_OPACITY_MASK))

    lit = dict(blend_mode=CLEAR, translucency_lighting_mode=unreal.TranslucencyLightingMode.TLM_VOLUMETRIC_NON_DIRECTIONAL)
    thin = dict(Color=P.MP_BASE_COLOR, Rough=P.MP_ROUGHNESS, Opacity=P.MP_OPACITY)
    glow = dict(blend_mode=CLEAR, shading_model=unreal.MaterialShadingModel.MSM_UNLIT)

    # The blades' blur: fuller at the root, a warning band at the tip, a sweep or two of light in it.
    g = Look("M_OpBlur", two_sided=True, **lit)
    g.uv(slope=False)
    out["blur"] = g.surface("""float2 D = Uv * 2 - 1; float R = length(D), A = atan2(D.y, D.x);
FOpSurface S = OpPlain(lerp(float3(0.055, 0.055, 0.06), float3(0.42, 0.30, 0.06), 0.55 * smoothstep(0.90, 0.95, R)), 0.5);
float Sweep = pow(0.5 + 0.5 * cos(A * 4 + R * 0.7), 3) + 0.5 * pow(0.5 + 0.5 * cos(A * 4 + 1.3), 8);
S.Opacity = smoothstep(1.0, 0.95, R) * smoothstep(0.10, 0.2, R) * (0.07 + 0.19 * Sweep) * lerp(1.3, 0.55, R * R);""", thin)

    # Behind the pipes: thin brown smoke, wavering.
    g = Look("M_OpHeat", two_sided=True, **lit)
    g.uv(slope=False)
    g.time()
    f = g.node(unreal.MaterialExpressionFresnel, exponent=1.0, base_reflect_fraction=0.0)
    g.add("Rim", f)
    out["heat"] = g.surface("""FOpSurface S = OpPlain(float3(0.05, 0.045, 0.04), 1);
float N = OpNoise(float2(Uv.x * 5, Uv.y * 7 - Time * 9)) * 0.6 + OpNoise(float2(Uv.x * 11, Uv.y * 17 - Time * 15)) * 0.4;
S.Opacity = pow(saturate(1 - Rim), 2.2) * smoothstep(0.0, 0.05, Uv.y) * pow(saturate(1 - Uv.y), 1.7) * N * 0.34;""", thin)

    # Cloud, walked through inside its ball (WowOp.ush): drawn from the ball's far side, so the eye may be in
    # it, over what stands in it, and thinned by that itself.
    g = Look("M_OpCloud", two_sided=False, disable_depth_test=True, compute_fog_per_pixel=False, **glow)
    g.into("Eye", g.node(unreal.MaterialExpressionCameraPositionWS), True)
    g.add("Local", g.node(unreal.MaterialExpressionLocalPosition))
    g.into("ToSun", g.node(unreal.MaterialExpressionSkyAtmosphereLightDirection), False)
    g.add("Sky", g.node(unreal.MaterialExpressionSkyAtmosphereDistantLightScatteredLuminance))
    dye = g.own("Dye", 0)          # (the component's own: its colour and how thick; which cloud it is)
    g.add("Dense", dye, "A")
    g.own("Seed", 4, (3.7, 11.3, 23.9, 0))
    g.add("Deep", g.node(unreal.MaterialExpressionPixelDepth))
    g.add("Behind", g.node(unreal.MaterialExpressionSceneDepth))
    out["cloud"] = g.surface("""float3 Sun = View.AtmosphereLightIlluminanceOnGroundPostTransmittance[0].rgb * 0.30;
float4 C = OpCloud(Eye * 0.01, Local * 0.01, Behind / max(Deep, 1.0), Seed, normalize(ToSun + 1e-5), Sun, Sky * 1.5, InterleavedGradientNoise(Parameters.SvPosition.xy, View.StateFrameIndexMod8));
FOpSurface S = OpPlain(0, 1);
S.Glow = C.rgb * Dye; S.Opacity = saturate(C.a * Dense);""", dict(Glow=P.MP_EMISSIVE_COLOR, Opacity=P.MP_OPACITY))

    g = Look("M_OpFar")
    g.uv()
    g.colour("Sand", (0.42, 0.285, 0.185, 1))
    g.colour("Stone", (0.255, 0.185, 0.135, 1))
    out["far"] = g.surface("FOpSurface S = OpFar(Uv, Uvx, Uvy, Sand, Stone);", dict(Color=P.MP_BASE_COLOR, Rough=P.MP_ROUGHNESS, Spec=P.MP_SPECULAR))

    # The soldier's own helmet and plates, off him: his pictures (made his by import_soldier.py), dyed.
    g = Look("M_OpWorn")
    g.uv(slope=False)
    kind = unreal.MaterialSamplerType
    white, flat = "/Engine/EngineResources/WhiteSquareTexture", "/Engine/EngineMaterials/DefaultNormal"
    g.sample("Picture", white, kind.SAMPLERTYPE_COLOR)
    g.sample("Bump", flat, kind.SAMPLERTYPE_NORMAL)
    g.sample("Roughness", "/Game/Soldier/Textures/T_stand_in", kind.SAMPLERTYPE_MASKS, "G")
    g.sample("Shade", "/Game/Soldier/Textures/T_stand_in", kind.SAMPLERTYPE_MASKS, "R")
    g.colour("Dye", (1, 1, 1, 1))
    g.scalar("Keep", 0.4)
    out["worn"] = g.surface("""float L = dot(Picture, float3(0.3, 0.6, 0.1));
FOpSurface S = OpPlain(lerp(L.xxx, Picture, Keep) * Dye, saturate(Roughness));
// (Dust in its seams and low places.)
S.Color = lerp(S.Color, float3(0.27, 0.205, 0.135), 0.35 * saturate(1.15 - Shade) + 0.10 * OpNoise(Uv * 14.0));
S.Normal = Bump; S.AO = Shade; S.Spec = 0.4;""", dict(Color=P.MP_BASE_COLOR, Normal=P.MP_NORMAL, Rough=P.MP_ROUGHNESS, Spec=P.MP_SPECULAR, AO=P.MP_AMBIENT_OCCLUSION))

    # The air rushing by: hair-thin lines, more the faster one falls.
    g = Look("M_OpStreak", two_sided=True, **glow)
    g.uv(slope=False)
    g.mark()
    g.time()
    g.scalar("Strength", 0.0)
    g.colour("Hue", (0.75, 0.82, 0.92, 1))
    out["streak"] = g.surface("""FOpSurface S = OpPlain(0, 1);
S.Glow = Hue * 1.1;
float Own = OpHash(float2(floor(MarkRgb.r * 255), 3)), Run = frac(Uv.y * 0.5 - Time * (1.6 + 1.2 * Own) + Own * 7);
S.Opacity = Strength * step(Own, 0.25 + 0.75 * Strength) * smoothstep(0.0, 0.3, Run) * smoothstep(1.0, 0.6, Run) * (1 - abs(Uv.x * 2 - 1)) * 0.20;""", dict(Glow=P.MP_EMISSIVE_COLOR, Opacity=P.MP_OPACITY))

    # The ring round a thing on the ground, its colour the component's own.
    g = Look("M_OpRing", **glow)
    g.uv(slope=False)
    g.time()
    g.own("Hue", 0, (1, 0.78, 0.35, 1))
    out["ring"] = g.surface("""float R = length(Uv);
FOpSurface S = OpPlain(0, 1);
float Beat = 0.5 + 0.5 * sin(Time * 2.4);
float Line = smoothstep(0.030, 0.008, abs(R - 0.86));
float Arc = 0.55 + 0.45 * smoothstep(-0.2, 0.2, sin(atan2(Uv.y, Uv.x) * 3 + Time * 0.8));
S.Glow = Hue.rgb * (1.2 + 0.5 * Beat) * 1.5;
S.Opacity = saturate(Line * Arc * (0.42 + 0.16 * Beat) + 0.09 * smoothstep(0.55, 0.88, R) * step(R, 0.86) + 0.05 * smoothstep(0.86, 0.2, R));""", dict(Glow=P.MP_EMISSIVE_COLOR, Opacity=P.MP_OPACITY))

    g = Look("M_OpZone", **glow)
    g.uv(slope=False)
    g.time()
    g.add("Deep", g.node(unreal.MaterialExpressionPixelDepth))
    g.add("Behind", g.node(unreal.MaterialExpressionSceneDepth))
    g.colour("Hue", (0.16, 0.46, 1.0, 1))
    for n, v in (("Round", 600.0), ("High", 140.0), ("Foot", 4.0), ("Wall", 1.0), ("Power", 2.0)):
        g.scalar(n, v)
    out["zone"] = g.surface("""float Meets = saturate(1 - (Behind - Deep) / lerp(60, 180, saturate(Deep / 20000)));
float4 Z = OpZone(Uv, Round, High, Foot, Time, Meets * step(0, Behind - Deep), Deep, Hue);
float2 M = float2(Uv.x * Round, max(0, Uv.y * High - Foot));
// (The next circle: only a dashed line of light along the ground.)
float Dash = smoothstep(0.30, 0.36, abs(frac(M.x / 5.0) - 0.5)) ;
float4 Next = float4(Hue * 1.5, saturate((exp(-M.y * 1.4) * 0.5 + Meets * 0.7) * (1 - Dash)));
FOpSurface S = OpPlain(0, 1);
Z = lerp(Next, Z, Wall);
S.Glow = Z.rgb * Power; S.Opacity = Z.a;""", dict(Glow=P.MP_EMISSIVE_COLOR, Opacity=P.MP_OPACITY))
    return out


# What each slot of the shapes is made of: (master, colours, numbers).
def H(c, bare=0.0, rough=0.5, wear=0.3, grit=0.0, master="hard"):
    return master, dict(Paint=c), dict(Bare=bare, Rough=rough, Wear=wear, Grit=grit)


def C(c, weave=420.0, quilt=0.0, shine=0.2):
    return "cloth", dict(Dye=c), dict(Weave=weave, Quilt=quilt, Shine=shine)


def W(part, dye, keep=0.4):
    """A piece of the soldier's gear: his pictures of it, dyed."""
    big = "_2k" if part == "Plate_1" else ""
    named = dict(Picture="albedo" + big, Bump="normal" + big, Roughness="roughness", Shade="ao")
    return "worn", dict(Dye=dye), dict(Keep=keep), {k: "/Game/Soldier/Textures/T_nimr_Mark_%s_%s" % (part, v) for k, v in named.items()}


def L(c, power, on=1.0):
    return "lamp", dict(Hue=c), dict(Power=power, On=on)


SLOTS = {
    "paint": ("skin", {}, {}), "metal": H((0.42, 0.42, 0.41), 1.0, 0.36, 0.0), "dark": H((0.022, 0.022, 0.024), 0.0, 0.6, 0.12),
    "wing_metal": H((0.42, 0.42, 0.41), 1.0, 0.36, 0.0, master="wing"), "wing_dark": H((0.022, 0.022, 0.024), 0.0, 0.6, 0.12, master="wing"),
    "rubber": H((0.020, 0.020, 0.021), 0.0, 0.82, 0.0), "glass": H((0.012, 0.016, 0.020), 0.0, 0.045, 0.0), "blade": H((0.030, 0.030, 0.032), 0.0, 0.45, 0.35),
    "frame": H((0.215, 0.245, 0.205), 0.0, 0.5, 0.42), "floor": H((0.105, 0.108, 0.108), 0.0, 0.62, 0.75, 1.0), "steel": H((0.55, 0.55, 0.55), 1.0, 0.28, 0.0),
    "seat_tube": H((0.40, 0.41, 0.41), 0.9, 0.38, 0.2), "wire_red": H((0.42, 0.022, 0.014), 0.0, 0.4, 0.05), "wire": H((0.028, 0.028, 0.030), 0.0, 0.5, 0.0),
    "case": H((0.085, 0.095, 0.050), 0.0, 0.6, 0.45), "tin": H((0.36, 0.35, 0.32), 0.35, 0.5, 0.35), "drum": H((0.045, 0.095, 0.145), 0.0, 0.45, 0.5), "cone": H((0.75, 0.16, 0.02), 0.0, 0.55, 0.1),
    "yellow": H((0.68, 0.43, 0.025), 0.0, 0.5, 0.5), "white": H((0.66, 0.65, 0.60), 0.0, 0.7, 0.2),
    "quilt": C((0.150, 0.165, 0.135), 340.0, 0.24, 0.35), "seat": C((0.40, 0.030, 0.018), 260.0, 0.0, 0.45), "strap": C((0.26, 0.215, 0.115), 300.0, 0.0, 0.4), "duct": C((0.30, 0.30, 0.26), 300.0, 0.0, 0.3),
    "sand": ("ground", {}, dict(Packed=0.0)), "hard": ("ground", {}, dict(Packed=1.0)),
    "lamp": L((1.0, 0.74, 0.46), 9.0), "lamp_red": L((1.0, 0.045, 0.02), 14.0, 0.0), "lamp_green": L((0.04, 1.0, 0.16), 11.0, 0.0),
    "nav_red": L((1.0, 0.03, 0.02), 40.0), "nav_green": L((0.02, 1.0, 0.16), 34.0), "nav_white": L((1.0, 0.95, 0.85), 30.0), "strobe": L((1.0, 1.0, 1.0), 420.0, 0.0), "beacon": L((1.0, 0.04, 0.02), 10.0),
    "blur": ("blur", {}, {}), "heat": ("heat", {}, {}), "cloud": ("cloud", {}, {}), "streak": ("streak", {}, {}), "ring": ("ring", {}, {}), "zone": ("zone", {}, {}),
    "cloth": ("canopy", {}, {}), "line": H((0.46, 0.44, 0.38), 0.0, 0.8, 0.0), "webcloth": C((0.125, 0.115, 0.062), 420.0, 0.0, 0.25), "webbing": C((0.110, 0.098, 0.055), 300.0, 0.0, 0.2),
    "cloth1": C((0.265, 0.215, 0.130), 420.0), "cloth2": C((0.115, 0.120, 0.060), 420.0), "cloth3": C((0.042, 0.043, 0.042), 420.0),
    "plastic": H((0.030, 0.030, 0.031), 0.0, 0.55, 0.06), "tin_green": H((0.080, 0.095, 0.042), 0.0, 0.5, 0.45), "tin_grey": H((0.27, 0.285, 0.285), 0.2, 0.45, 0.3),
    "band_yellow": H((0.70, 0.47, 0.03), 0.0, 0.5, 0.25), "band_white": H((0.68, 0.67, 0.62), 0.0, 0.5, 0.2), "brass": H((0.70, 0.46, 0.17), 1.0, 0.3, 0.0),
    "warning": H((0.36, 0.022, 0.014), 0.0, 0.5, 0.25), "far": ("far", {}, {}),
    "helmet1": W("Helmet1", (3.6, 2.85, 1.8)), "vest1": W("Plate_1", (3.6, 2.8, 1.75)),
    "helmet2": W("Helmet1", (1.45, 1.45, 1.02), 0.7), "vest2": W("Plate_1", (1.45, 1.42, 0.98), 0.7), "pouch2": W("Pouches_1", (1.35, 1.32, 0.92), 0.7),
    "helmet3": W("Helmet1", (0.62, 0.63, 0.66), 0.2), "vest3": W("Plate_1", (0.62, 0.63, 0.66), 0.2), "pouch3": W("Pouches_1", (0.60, 0.61, 0.64), 0.2),
    "gauze": C((0.74, 0.72, 0.66), 500.0, 0.0, 0.0), "kit_red": C((0.43, 0.022, 0.018), 420.0, 0.0, 0.4), "clear": H((0.55, 0.60, 0.62), 0.0, 0.08, 0.0), "amber": H((0.42, 0.13, 0.015), 0.0, 0.10, 0.0),
}


def looks():
    made = masters()
    out = {}
    for name, (master, colours, numbers, *pictures) in SLOTS.items():
        path = "%s/Materials/MI_Op_%s" % (HOME, name)
        m = EAL.load_asset(path) if EAL.does_asset_exist(path) else cm.TOOLS.create_asset("MI_Op_" + name, HOME + "/Materials", unreal.MaterialInstanceConstant, unreal.MaterialInstanceConstantFactoryNew())
        MEL.set_material_instance_parent(m, made[master])
        for k, v in colours.items():
            MEL.set_material_instance_vector_parameter_value(m, k, unreal.LinearColor(*(tuple(v) + (1.0,))))
        for k, v in numbers.items():
            MEL.set_material_instance_scalar_parameter_value(m, k, v)
        for k, v in (pictures[0] if pictures else {}).items():
            t = EAL.load_asset(v) if EAL.does_asset_exist(v) else None
            if not t:
                wrong("MI_Op_%s: no picture %s" % (name, v))
                continue
            MEL.set_material_instance_texture_parameter_value(m, k, t)
        MEL.update_material_instance(m)
        EAL.save_loaded_asset(m)
        out[name] = m
    say("%d materials, %d looks" % (len(made), len(out)))
    return out


# ---- Shapes -----------------------------------------------------------------------------------

# (Moved by their materials, seen through, or spun: drawn the plain way.)
PLAIN = ("canopy", "lines", "prop", "disc", "heat", "cloud", "far", "streaks", "ring", "zone")
WINGED = ("hull", "flap_l", "flap_r")


def mesh(name, look):
    path = "%s/Meshes/SM_Op_%s" % (HOME, name)
    if EAL.does_directory_exist(HOME + "/New"):
        EAL.delete_directory(HOME + "/New")
    task = unreal.AssetImportTask()
    for k, v in dict(filename=os.path.join(SOURCE, name + ".gltf"), destination_path=HOME + "/New", automated=True, replace_existing=True, save=False).items():
        task.set_editor_property(k, v)
    cm.TOOLS.import_asset_tasks([task])
    made = [EAL.load_asset(a) for a in EAL.list_assets(HOME + "/New", recursive=True)]
    made = [a for a in made if isinstance(a, unreal.StaticMesh)]
    if len(made) != 1:
        wrong("%s: %d meshes came in" % (name, len(made)))
        return None
    m = made[0]
    for i, s in enumerate(m.static_materials):
        slot = str(s.material_slot_name)
        want = "wing_" + slot if name in WINGED and "wing_" + slot in look else slot
        if want not in look:
            wrong("%s: nothing for its slot %s" % (name, slot))
        m.set_material(i, look.get(want))
    n = m.get_editor_property("nanite_settings")
    n.set_editor_property("enabled", name not in PLAIN)
    m.set_editor_property("nanite_settings", n)
    unreal.WowCityLibrary.set_solid(m, False)
    if name == "canopy":      # (room for its folds and the brakes' pull)
        m.set_editor_property("positive_bounds_extension", unreal.Vector(120, 60, 60))
        m.set_editor_property("negative_bounds_extension", unreal.Vector(120, 60, 120))
    if name in ("hull", "flap_l", "flap_r"):
        m.set_editor_property("positive_bounds_extension", unreal.Vector(0, 0, 90))
    if EAL.does_asset_exist(path):
        EAL.consolidate_assets(m, [EAL.load_asset(path)])
        EAL.delete_asset(path)
    EAL.rename_loaded_asset(m, path)
    m = EAL.load_asset(path)
    EAL.save_loaded_asset(m)
    EAL.delete_directory(HOME + "/New")
    return m


def meshes(look, only=()):
    out = {}
    for f in sorted(os.listdir(SOURCE)):
        name, kind = os.path.splitext(f)
        if kind != ".gltf":
            continue
        if only and name not in only:
            m = EAL.load_asset("%s/Meshes/SM_Op_%s" % (HOME, name))
        else:
            m = mesh(name, look)
        if m:
            out[name] = m
            b = m.get_bounds().box_extent
            say("%-16s %4.0f x %4.0f x %4.0f cm" % (name, b.x * 2, b.y * 2, b.z * 2))
    return out


def long_sounds():
    """The engines, the wind and the cloth go round without an end."""
    for n in ("plane_drone", "sky_wind", "chute_flap"):
        for folder in ("/Game/Audio", "/Game/Audio/Fx", "/Game/Audio/fx"):
            for a in EAL.list_assets(folder, recursive=True) if EAL.does_directory_exist(folder) else []:
                s = EAL.load_asset(a) if a.split("/")[-1].split(".")[0].endswith(n) else None
                if isinstance(s, unreal.SoundWave) and not s.get_editor_property("looping"):
                    s.set_editor_property("looping", True)
                    EAL.save_loaded_asset(s)
                    say("%s goes round" % n)


def fill(**what):
    path = HOME + "/WowOpSet"
    if EAL.does_asset_exist(path):
        s = EAL.load_asset(path)
    else:
        factory = unreal.DataAssetFactory()
        factory.set_editor_property("data_asset_class", unreal.WowOpSet)
        s = cm.TOOLS.create_asset("WowOpSet", HOME, unreal.WowOpSet, factory)
    for k, v in what.items():
        s.set_editor_property(k, v)
    EAL.save_loaded_asset(s, False)


def main(want):
    every = not want
    look = looks() if every or "looks" in want else {n: EAL.load_asset("%s/Materials/MI_Op_%s" % (HOME, n)) for n in SLOTS}
    fill(materials={n: look[n] for n in ("zone", "ring", "canopy") if look.get(n)})
    if every or "meshes" in want:
        fill(meshes=meshes(look, [w for w in want if w not in ("looks", "meshes", "clips")]))
        long_sounds()
    if every or "clips" in want:
        import op_poses
        fill(clips=op_poses.make(HOME + "/Clips", say))
    say("the set is filled")


main(sys.argv[1:])
