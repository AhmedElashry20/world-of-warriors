"""The people of the cities. Two things, by what it is run with:
    UnrealEditor-Cmd WorldOfWarriors.uproject -run=pythonscript -script="Tools/import_people.py assets" -AllowCommandletRendering
        after `sh unreal/Tools/make_people.sh`: the clothes, heads and clips as assets (/Game/People) and
        their materials.
    ... -script="Tools/import_people.py Cairo Damascus ..."
        the people of each level: finds where they walk, sell, sit and shelter there, and places them. After
        import_city.py; again whenever the level is made again (it takes away what it placed before)."""

import json
import math
import os
import random
import sys

import unreal

HERE = os.path.dirname(os.path.abspath(__file__))
PROJECT = os.path.dirname(HERE)
if HERE not in sys.path:
    sys.path.insert(0, HERE)
MADE = os.path.join(PROJECT, "Import", "People")
HOME = "/Game/People"
MEL = unreal.MaterialEditingLibrary
EAL = unreal.EditorAssetLibrary
TOOLS = unreal.AssetToolsHelpers.get_asset_tools()
P = unreal.MaterialProperty
KIND = unreal.MaterialSamplerType
AVATARS = ("01m", "02m", "03m", "04m", "05m", "08m", "01f", "02f", "04f")


def say(text):
    unreal.log_warning("[people] " + text)


# ---- The assets --------------------------------------------------------------------------------

def texture(name, kind):
    """`kind`: colour (its fourth number a mask), normal (green up, as Godot's), mask (plain numbers), four (four plain
    numbers)."""
    task = unreal.AssetImportTask()
    kept = os.path.join(HERE, "people", "cloth", name + ".png")
    for k, v in dict(filename=kept if os.path.isfile(kept) else os.path.join(MADE, name + ".png"), destination_path=HOME + "/Textures", destination_name="T_" + name, automated=True, replace_existing=True, save=False).items():
        task.set_editor_property(k, v)
    TOOLS.import_asset_tasks([task])
    t = unreal.load_asset("%s/Textures/T_%s" % (HOME, name))
    if kind != "colour":
        t.set_editor_property("srgb", False)
        t.set_editor_property("compression_settings", {"normal": unreal.TextureCompressionSettings.TC_NORMALMAP, "mask": unreal.TextureCompressionSettings.TC_MASKS}.get(kind, unreal.TextureCompressionSettings.TC_BC7))
        t.set_editor_property("do_scale_mips_for_alpha_coverage", False)
        t.set_editor_property("flip_green_channel", kind == "normal")
    EAL.save_loaded_asset(t)
    return t


# Where a corner is in this frame of this clip, and which way it looks: four bones, two frames of the clip
# and, while one gives way to another, two of the last.
POSE = """
float3 p = 0, n = 0;
P += N * Push;
float4 share = float4(W01, W23);
int4 bone = int4(round(float4(B01, B23)));
[loop] for (int c = 0; c < 2; ++c)
{
    float much = c == 0 ? 1 - Fade : Fade;
    if (much <= 0.001) { continue; }
    float at = c == 0 ? A : B;
    int first = (int)floor(at);
    float between = at - first;
    [loop] for (int f = 0; f < 2; ++f)
    {
        float part = much * (f == 0 ? 1 - between : between);
        if (part <= 0.001) { continue; }
        [loop] for (int k = 0; k < 4; ++k)
        {
            if (share[k] <= 0.001) { continue; }
            int texel = (first + f) * 256 + bone[k] * 2;
            float4 q = Motion.Load(int3(texel & 2047, texel >> 11, 0));
            float4 t = Motion.Load(int3((texel + 1) & 2047, (texel + 1) >> 11, 0));
            float3 r = P + 2 * cross(q.xyz, cross(q.xyz, P) + q.w * P) + t.xyz;
            float3 m = N + 2 * cross(q.xyz, cross(q.xyz, N) + q.w * N);
            p += r * share[k] * part;
            n += m * share[k] * part;
        }
    }
}
Way = normalize(n);
return p - Was;
"""

# A picture's relief laid over the shape as it is posed now, with no tangents: from how the place and the
# picture change from one pixel to the next.
RELIEF = """
float3 n = normalize(N) * Side;
float3 dx = ddx(At), dy = ddy(At);
float2 ux = ddx(UV), uy = ddy(UV);
float3 a = cross(dy, n), b = cross(n, dx);
float3 t = a * ux.x + b * uy.x, s = a * ux.y + b * uy.y;
float k = rsqrt(max(max(dot(t, t), dot(s, s)), 1e-20));
return normalize(t * k * Map.x * Deep - s * k * Map.y * Deep + n * max(Map.z, 0.2));
"""

# The numbers of one person's instance (World/WowCrowd.cpp, `Own`).
FRAME_A, FRAME_B, FADE, STEP_A, STEP_B, MAIN, SECOND, SKIN, BEARD = 0, 1, 2, 3, 4, 5, 8, 11, 14


class Sheet:
    """A material being made: its nodes, and short names for joining them."""

    def __init__(self, name):
        path = "%s/Materials/%s" % (HOME, name)
        self.name = name
        self.m = unreal.load_asset(path) if EAL.does_asset_exist(path) else TOOLS.create_asset(name, HOME + "/Materials", unreal.Material, unreal.MaterialFactoryNew())
        MEL.delete_all_material_expressions(self.m)
        self.y = 0

    def node(self, cls, **props):
        self.y += 140
        n = MEL.create_material_expression(self.m, getattr(unreal, "MaterialExpression" + cls), -1400 + (self.y // 2800) * 420, self.y % 2800)
        for k, v in props.items():
            n.set_editor_property(k, v)
        return n

    @staticmethod
    def join(a, b, pin):
        a, out = a if isinstance(a, tuple) else (a, "")
        if not MEL.connect_material_expressions(a, out, b, pin):
            unreal.log_error("[people] cannot join %s:%s to %s:%s" % (a.get_name(), out, b.get_name(), pin))

    def sky(self, name):
        """One of the weather's numbers (/Game/Fx/MPC_Weather: import_fx.py makes it, UWowFxSubsystem::StepRain sets it)."""
        path = "/Game/Fx/MPC_Weather"
        if not EAL.does_asset_exist(path):
            return self.node("Constant3Vector") if name == "Wind" else self.node("Constant", r=0.0)
        return self.node("CollectionParameter", collection=unreal.load_asset(path), parameter_name=name)

    def out(self, colour, rough, way, drinks):
        """The colour and the roughness when he has been out in the rain or in a storm."""
        rest = self.across(self.node("PreSkinnedPosition"))
        both = self.code("""
float4 Is = WowPeopleOut(Colour, Rough, Rest, normalize(N).z * Side, Drinks, Wet, Rain, Dust, Laid);
Dull = Is.w;
return Is.rgb;
""", 3, (("Dull", 1),), include=True, Colour=colour, Rough=rough, Rest=rest, N=way, Side=self.node("TwoSidedSign"), Drinks=drinks if not isinstance(drinks, float) else self.node("Constant", r=drinks),
                         Wet=self.sky("Wet"), Rain=self.sky("Rain"), Dust=self.sky("Dust"), Laid=self.sky("Laid"))
        self.to(both, P.MP_BASE_COLOR)
        self.to((both, "Dull"), P.MP_ROUGHNESS)
        return both

    def code(self, text, size, outputs=(), include=False, **pins):
        def pin(name):
            i = unreal.CustomInput()
            i.set_editor_property("input_name", name)
            return i

        def out(name, kind):
            o = unreal.CustomOutput()
            o.set_editor_property("output_name", name)
            o.set_editor_property("output_type", kind)
            return o
        kinds = (None, unreal.CustomMaterialOutputType.CMOT_FLOAT1, unreal.CustomMaterialOutputType.CMOT_FLOAT2, unreal.CustomMaterialOutputType.CMOT_FLOAT3, unreal.CustomMaterialOutputType.CMOT_FLOAT4)
        n = self.node("Custom", code=text, output_type=kinds[size], inputs=[pin(k) for k in pins], additional_outputs=[out(k, kinds[s]) for k, s in outputs])
        if include:
            n.set_editor_property("include_file_paths", ["/Project/WowPeople.ush"])
        for k, v in pins.items():
            self.join(v, n, k)
        return n

    def number(self, at):
        return self.node("PerInstanceCustomData", data_index=at, const_default_value=0.0 if at < MAIN or at == BEARD else 0.5)

    def three(self, at):
        return self.code("return float3(R, G, B);", 3, R=self.number(at), G=self.number(at + 1), B=self.number(at + 2))

    def mark(self):
        """A corner's four plain numbers (its colour)."""
        c = self.node("VertexColor")
        return self.code("return float4(C, A);", 4, C=c, A=(c, "A"))

    def across(self, a):
        """Worked out at the corners, spread over the pixels."""
        n = self.node("VertexInterpolator")
        self.join(a, n, "")
        return n

    def uv(self, at):
        return self.node("TextureCoordinate", coordinate_index=at)

    def picture(self, name, tex, kind, uv):
        n = self.node("TextureSampleParameter2D", parameter_name=name, texture=tex, sampler_type=kind)
        self.join(uv, n, "UVs")
        return n

    def to(self, a, prop):
        a, out = a if isinstance(a, tuple) else (a, "")
        MEL.connect_material_property(a, out, prop)

    def moved(self, push=None, loose=None):
        """The corner moved with its bones, and what of it is loose with the wind; returns the way it looks then, in
        the world."""
        now = {}
        for key, at, step in (("A", FRAME_A, STEP_A), ("B", FRAME_B, STEP_B)):
            frame = self.number(at)
            before = self.node("Subtract")
            self.join(frame, before, "A")
            self.join(self.number(step), before, "B")
            both = self.node("PreviousFrameSwitch")
            self.join(frame, both, "Current Frame")
            self.join(before, both, "Previous Frame")
            now[key] = both
        motion = self.node("TextureObjectParameter", parameter_name="Motion", texture=unreal.load_asset(HOME + "/T_PeopleMotion"), sampler_type=KIND.SAMPLERTYPE_LINEAR_COLOR)
        at = self.node("PreSkinnedPosition")
        pose = self.code(POSE, 3, (("Way", 3),), Motion=motion, P=at, Was=at, N=self.node("PreSkinnedNormal"), Push=push or self.node("Constant", r=0.0), B01=self.uv(2), B23=self.uv(3), W01=self.uv(4), W23=self.uv(5), Fade=self.number(FADE), **now)
        out = []
        for pin in ("return", "Way"):
            t = self.node("Transform", transform_source_type=unreal.MaterialVectorCoordTransformSource.TRANSFORMSOURCE_INSTANCE, transform_type=unreal.MaterialVectorCoordTransform.TRANSFORM_WORLD)
            self.join((pose, pin), t, "")
            out.append(t)
        if loose is not None:
            out[0] = self.code("return Moved + WowPeopleBlown(normalize(N), Place, Loose, Wind, Wet, T);", 3, include=True, Moved=out[0], N=out[1], Place=self.node("WorldPosition", world_position_shader_offset=unreal.WorldPositionIncludedOffsets.WPT_EXCLUDE_ALL_SHADER_OFFSETS),
                               Loose=loose, Wind=self.sky("Wind"), Wet=self.sky("Wet"), T=self.node("Time"))
        self.to(out[0], P.MP_WORLD_POSITION_OFFSET)
        return self.across(out[1])

    def relief(self, way, uv, tex, deep):
        where = self.node("WorldPosition")
        n = self.code(RELIEF, 3, N=way, Side=self.node("TwoSidedSign"), At=where, UV=uv, Map=tex, Deep=deep if not isinstance(deep, float) else self.node("Constant", r=deep))
        self.to(n, P.MP_NORMAL)

    def done(self):
        self.m.set_editor_property("tangent_space_normal", False)
        MEL.set_base_material_usage(self.m, unreal.MaterialUsage.MATUSAGE_INSTANCED_STATIC_MESHES, True)
        for e in MEL.recompile_material(self.m) or []:
            unreal.log_error("[people] %s: %s" % (self.name, e))
        EAL.save_loaded_asset(self.m)
        return self.m


def head_material():
    s = Sheet("M_PeopleHead")
    s.m.set_editor_property("shading_model", unreal.MaterialShadingModel.MSM_PREINTEGRATED_SKIN)
    mark = s.node("VertexColor")
    beard = s.number(BEARD)
    # A full beard stands off the jaw.
    push = s.code("return Mark.r * max(Beard - 0.4, 0) * 0.5;", 1, Mark=mark, Beard=beard)
    way = s.moved(push)
    uv = s.uv(0)
    photo = s.picture("Photo", unreal.load_asset(HOME + "/Textures/T_head_08m"), KIND.SAMPLERTYPE_COLOR, uv)
    relief = s.picture("Relief", unreal.load_asset(HOME + "/Textures/T_head_08m_normal"), KIND.SAMPLERTYPE_NORMAL, uv)
    fine = s.code("return UV * 9;", 2, UV=uv)
    hairs = s.picture("Hairs", unreal.load_asset(HOME + "/Textures/T_hairs"), KIND.SAMPLERTYPE_MASKS, fine)
    much = s.across(beard)
    hair = s.code("""
float grown = Mark.r * Beard;
return saturate(smoothstep(0.62 - grown * 0.75, 1.0 - grown * 0.62, Hairs.r * 0.8 + 0.2 * Mark.r) * smoothstep(0.02, 0.3, grown));
""", 1, Mark=mark, Beard=much, Hairs=(hairs, "RGB"))
    # (Mark's green: where his hair grows, this way of wearing it; elsewhere the photograph's own is skin again. Under a
    # full beard the skin is in its shade.)
    colour = s.code("""
float grows = Photo.a * Mark.g;
float3 flesh = lerp(Photo.rgb, float3(0.46, 0.27, 0.18) * (0.94 + 0.12 * Hairs.r), Photo.a);
// (Between the locks it is dark: the scalp lies in their shade.)
float3 own = lerp(flesh * Skin, Photo.rgb / 0.30 * Hair * 0.45, grows);
own *= lerp(1.0, 0.24, saturate(Mark.r * Much * 1.5));
Kept = saturate(grows + Grown);
float2 e = (UV - float2(0.26, 0.93)) / float2(0.095, 0.075);
Eye = 1 - smoothstep(0.8, 1.0, dot(e, e));
return lerp(own, Hair * (0.55 + 0.9 * Hairs.r), Grown * 0.94);
""", 3, (("Kept", 1), ("Eye", 1)), UV=uv, Mark=mark, Much=much, Photo=(photo, "RGBA"), Skin=s.across(s.three(SKIN)), Hair=s.across(s.three(SECOND)), Hairs=(hairs, "RGB"), Grown=hair)
    rough = s.code("return lerp(lerp(0.47, 0.95, Kept), 0.10, Eye);", 1, Kept=(colour, "Kept"), Eye=(colour, "Eye"))
    s.out(colour, rough, way, s.code("return Kept * 0.6 * (1 - Eye);", 1, Kept=(colour, "Kept"), Eye=(colour, "Eye")))
    s.to(s.code("return lerp(0.42, 0.06, Kept);", 1, Kept=(colour, "Kept")), P.MP_SPECULAR)
    s.to(s.code("return Colour * float3(1.0, 0.42, 0.28) * 0.7 * (1 - Kept);", 3, Colour=colour, Kept=(colour, "Kept")), P.MP_SUBSURFACE_COLOR)
    s.to(s.node("Constant", r=0.75), P.MP_OPACITY)
    s.relief(way, uv, (relief, "RGB"), 0.9)
    return s.done()


def hair_material():
    s = Sheet("M_PeopleHair")
    s.m.set_editor_property("blend_mode", unreal.BlendMode.BLEND_MASKED)
    s.m.set_editor_property("two_sided", True)
    s.m.set_editor_property("opacity_mask_clip_value", 0.4)
    way = s.moved()
    photo = s.picture("Photo", unreal.load_asset(HOME + "/Textures/T_hair_08m"), KIND.SAMPLERTYPE_COLOR, s.uv(0))
    s.to(s.code("return Photo.rgb / 0.30 * Hair;", 3, Photo=(photo, "RGBA"), Hair=s.across(s.three(SECOND))), P.MP_BASE_COLOR)
    s.to((photo, "A"), P.MP_OPACITY_MASK)
    s.to(s.node("Constant", r=0.5), P.MP_ROUGHNESS)
    s.to(s.node("Constant", r=0.3), P.MP_SPECULAR)
    s.to(s.code("return normalize(N) * Side;", 3, N=way, Side=s.node("TwoSidedSign")), P.MP_NORMAL)
    return s.done()


def strand_material():
    """Locks of hair and beard (Tools/people/locks.cpp): each corner's normal is the way its hairs lie."""
    s = Sheet("M_PeopleStrand")
    s.m.set_editor_property("shading_model", unreal.MaterialShadingModel.MSM_HAIR)
    s.m.set_editor_property("blend_mode", unreal.BlendMode.BLEND_MASKED)
    s.m.set_editor_property("two_sided", True)
    s.m.set_editor_property("opacity_mask_clip_value", 0.3333)
    mark = s.mark()
    way = s.moved(loose=s.code("return Free.x * 0.75;", 1, Free=s.uv(1)))
    tuft = s.picture("Tufts", unreal.load_asset(HOME + "/Textures/T_strands"), KIND.SAMPLERTYPE_LINEAR_COLOR, s.uv(0))
    # Darker at the root, where the others shade it; no two locks of one tone.
    colour = s.code("return Hair * (0.55 + 0.55 * Tuft.r + 0.75 * Mark.g) * lerp(0.55, 1.0, saturate(Mark.b * 1.6)) * (1 - 0.35 * Wet);", 3, Hair=s.across(s.three(SECOND)), Tuft=(tuft, "RGBA"), Mark=mark, Wet=s.sky("Wet"))
    s.to(s.code("return lerp(Colour, float3(0.43, 0.325, 0.215), 0.45 * Laid * (1 - Wet));", 3, Colour=colour, Laid=s.sky("Laid"), Wet=s.sky("Wet")), P.MP_BASE_COLOR)
    # (A beard's lock is there when his is as full as that.)
    # (Finer than a pixel from two steps away: let through in turns, for the eye and the frames after to add up.)
    there = s.code("return saturate(Tuft.a * 1.25) * (Mark.r < 0.02 || Mark.r <= Beard ? 1 : 0);", 1, Tuft=(tuft, "RGBA"), Mark=mark, Beard=s.across(s.number(BEARD)))
    turns = s.node("MaterialFunctionCall", material_function=unreal.load_asset("/Engine/Functions/Engine_MaterialFunctions02/Utility/DitherTemporalAA"))
    s.join(there, turns, "Alpha Threshold")
    s.to((turns, "Result"), P.MP_OPACITY_MASK)
    s.to(s.code("return lerp(0.52, 0.30, Wet);", 1, Wet=s.sky("Wet")), P.MP_ROUGHNESS)
    s.to(s.node("Constant", r=0.35), P.MP_SPECULAR)
    s.to(s.node("Constant", r=0.6), P.MP_METALLIC)      # (how much light goes from hair to hair)
    s.to(s.code("return normalize(N);", 3, N=way), P.MP_NORMAL)
    return s.done()


def body_material():
    s = Sheet("M_PeopleBody")
    # (Between a jersey and the trousers one sees its inside, not the street behind him.)
    s.m.set_editor_property("two_sided", True)
    mark = s.node("VertexColor")
    way = s.moved()
    uv = s.uv(0)
    photo = s.picture("Photo", unreal.load_asset(HOME + "/Textures/T_body_08m"), KIND.SAMPLERTYPE_COLOR, uv)
    relief = s.picture("Relief", unreal.load_asset(HOME + "/Textures/T_body_08m_normal"), KIND.SAMPLERTYPE_NORMAL, uv)
    # The photograph's own cloth in the person's colour, with the threads it is too small to show; his hands in that of his face.
    thread = s.picture("Thread", unreal.load_asset(HOME + "/Textures/T_cloth_cotton"), KIND.SAMPLERTYPE_LINEAR_COLOR, s.code("return UV * 7.3;", 2, UV=uv))
    colour = s.code("""
float Woven = (1 - Photo.a) * (1 - Mark.b);
float3 cloth = Photo.rgb / 0.30 * lerp(Main, Second, Mark.b) * lerp(1, 0.55 + 0.45 * Thread.b * 2, Woven);
return saturate(lerp(cloth, Photo.rgb * Skin, Photo.a));
""", 3, Photo=(photo, "RGBA"), Thread=(thread, "RGBA"), Mark=mark, Main=s.across(s.three(MAIN)), Second=s.across(s.three(SECOND)), Skin=s.across(s.three(SKIN)))
    s.out(colour, s.code("return lerp(lerp(0.84, 0.42, Mark.b), 0.5, Photo.a);", 1, Photo=(photo, "RGBA"), Mark=mark), way, s.code("return (1 - Photo.a) * (1 - 0.8 * Mark.b);", 1, Photo=(photo, "RGBA"), Mark=mark))
    s.to(s.code("return lerp(0.25, 0.42, max(Photo.a, Mark.b));", 1, Photo=(photo, "RGBA"), Mark=mark), P.MP_SPECULAR)
    both = s.code("return normalize(float3(Map.xy + (Thread.rg * 2 - 1) * 0.7 * (1 - Photo.a) * (1 - Mark.b), Map.z));", 3, Map=(relief, "RGB"), Thread=(thread, "RGBA"), Photo=(photo, "RGBA"), Mark=mark)
    s.relief(way, uv, both, 1.0)
    return s.done()


def cloth_material():
    s = Sheet("M_PeopleCloth")
    s.m.set_editor_property("two_sided", True)
    s.m.set_editor_property("shading_model", unreal.MaterialShadingModel.MSM_CLOTH)
    mark = s.mark()
    way = s.moved(loose=s.code("return saturate((Mark.a > 0.5 ? Mark.a - 0.56 : Mark.a) / 0.43);", 1, Mark=mark))
    metres, place = s.uv(0), s.uv(1)
    check = s.picture("Check", unreal.load_asset(HOME + "/Textures/T_check"), KIND.SAMPLERTYPE_MASKS, s.code("return M / 0.052;", 2, M=metres))
    creases = s.picture("Creases", unreal.load_asset(HOME + "/Textures/T_creases"), KIND.SAMPLERTYPE_NORMAL, s.code("return M / 0.62;", 2, M=metres))
    # The cloth itself, scanned: linen for the cottons, a wool herringbone, a crepe.
    scans = {k: s.node("TextureObjectParameter", parameter_name=k, texture=unreal.load_asset("%s/Textures/T_cloth_%s" % (HOME, k.lower())), sampler_type=KIND.SAMPLERTYPE_LINEAR_COLOR) for k in ("Cotton", "Wool", "Crepe")}
    woven = s.code("""
FWowCloth C = WowPeopleCloth(Cotton, Wool, Crepe, CottonSampler, Mark.b, M);
Light = C.Light;
Rough = C.Rough;
return float3(C.Lean, 1);
""", 3, (("Light", 1), ("Rough", 1)), include=True, Mark=mark, M=metres, **scans)
    # Mark: r which colour, g how deep in a fold, b the weave (0 cotton, 1/4 wool, 1/2 chequered, 3/4 crepe), a trimmed with gold.
    trim = s.code("""
float edge = fwidth(Place.x) * 0.7;
float band = 1 - smoothstep(0.019 - edge, 0.019 + edge, Place.x);
float cord = smoothstep(0.024 - edge, 0.024 + edge, Place.x) * (1 - smoothstep(0.028 - edge, 0.028 + edge, Place.x));
return saturate(band + cord) * step(0.5, Mark.a);
""", 1, Mark=mark, Place=place)
    colour = s.code("""
float chequered = step(0.4, Mark.b) * step(Mark.b, 0.6);
float edge = fwidth(Place.x);
float border = smoothstep(0.010 - edge, 0.010 + edge, Place.x);
float rows = 0.5 + 0.5 * smoothstep(-0.3, 0.3, sin(Place.x * 700));
float ink = Check.r * border * (Place.x < 0.045 ? rows * 1.2 : 1);
float3 base = lerp(Main, Second, saturate(ink) * chequered * 0.95);
base = lerp(base, Second, Trim);
// The breast's fastening and the seams, on a cotton robe.
float cotton = step(Mark.b, 0.1);
float seam = 1 - smoothstep(0.0006, 0.0006 + max(fwidth(Place.y), 0.0012), abs(abs(Place.y) - 0.017));
base *= 1 - 0.30 * seam * cotton * step(Metres.y, 0.40) * step(0.0, Metres.y);
float hem = 1 - smoothstep(0.0005, 0.0005 + max(edge, 0.0012), abs(Place.x - 0.022));
base *= 1 - 0.22 * hem * (1 - step(0.5, Mark.a));
// Worn a little unevenly: no wash leaves a cloth one tone.
float worn = WowPeopleNoise(float3(Metres * 3.1, 1)) * 0.6 + WowPeopleNoise(float3(Metres * 11.0, 5)) * 0.4;
base *= lerp(1, Light, 0.75 * (1 - Trim)) * (0.92 + 0.14 * worn);
return base * lerp(0.62, 1.0, Mark.g) * (Mark.g < 0.1 ? 0.03 : 1);
""", 3, include=True, Mark=mark, Place=place, Metres=metres, Light=(woven, "Light"), Check=(check, "RGB"), Trim=trim, Main=s.across(s.three(MAIN)), Second=s.across(s.three(SECOND)))
    lit = s.out(colour, s.code("return lerp(lerp(0.70, 0.95, Rough), 0.34, Trim);", 1, Rough=(woven, "Rough"), Trim=trim), way, 1.0)
    # The down on it, that catches the light along its edges.
    s.to(s.code("return (sqrt(max(Colour, 0)) * 0.22 + 0.02) * (1 - 0.7 * Wet);", 3, Colour=lit, Wet=s.sky("Wet")), P.MP_SUBSURFACE_COLOR)
    s.to(s.code("return (Mark.b > 0.12 && Mark.b < 0.4 ? 0.75 : 0.45) * (1 - Trim) * (1 - 0.8 * Wet);", 1, Mark=mark, Trim=trim, Wet=s.sky("Wet")), P.MP_CUSTOM_DATA0)
    s.to(s.code("return Trim * 0.75;", 1, Trim=trim), P.MP_METALLIC)
    s.to(s.code("return Mark.b > 0.65 ? 0.22 : 0.18;", 1, Mark=mark), P.MP_SPECULAR)
    s.to(s.code("return lerp(0.55, 1.0, Mark.g);", 1, Mark=mark), P.MP_AMBIENT_OCCLUSION)
    both = s.code("return normalize(float3(A.xy * lerp(0.22, 0.30, Wet) + B.xy * 0.9, 1.0));", 3, A=(creases, "RGB"), B=woven, Wet=s.sky("Wet"))
    s.relief(way, metres, both, 1.0)
    return s.done()


def thing_material():
    s = Sheet("M_PeopleThing")
    s.m.set_editor_property("two_sided", True)
    mark = s.node("VertexColor")
    way = s.moved()
    s.to(s.code("return pow(Mark.rgb, 2.2) * Main;", 3, Mark=mark, Main=s.across(s.three(MAIN))), P.MP_BASE_COLOR)
    s.to((mark, "A"), P.MP_ROUGHNESS)
    s.to(s.code("return normalize(N) * Side;", 3, N=way, Side=s.node("TwoSidedSign")), P.MP_NORMAL)
    return s.done()


def of(master, name, **pictures):
    path = "%s/Materials/%s" % (HOME, name)
    mi = unreal.load_asset(path) if EAL.does_asset_exist(path) else TOOLS.create_asset(name, HOME + "/Materials", unreal.MaterialInstanceConstant, unreal.MaterialInstanceConstantFactoryNew())
    MEL.set_material_instance_parent(mi, master)
    for k, v in pictures.items():
        MEL.set_material_instance_texture_parameter_value(mi, k, v)
    MEL.update_material_instance(mi)
    EAL.save_loaded_asset(mi)
    return mi


# A flock of pigeons (the test bed's scenes/maps/flock.gdshader): where each bird is and how it holds itself,
# from the seconds since its flock went up. In its own metres, y up, as it was written.
FLOCK = """
#define FL_UP 24.0
#define FL_SPREAD 2.3
#define FL_WHEEL 11.0
struct Bird
{
    float2 Ground(float4 r, float t)
    {
        float a = r.x * 6.2832;
        float2 home = float2(cos(a), sin(a)) * sqrt(r.y) * FL_SPREAD;
        float q = t * 0.16 + r.z * 40.0;
        float leg = floor(q) + smoothstep(0.62, 1.0, frac(q));
        return home + float2(sin(leg * 2.4 + r.w * 9.0), cos(leg * 1.9 + r.x * 7.0)) * 0.42;
    }
    float3 Place(float4 r, float s, float t, float high)
    {
        float mine = s - r.w * 0.55, late = (r.z - 0.5) * 1.6;
        float up = smoothstep(0.0, 2.8, mine) * (1.0 - smoothstep(FL_UP - 5.0 + late, FL_UP - 0.9 + late * 0.4, s));
        float away = smoothstep(0.7, 4.0, mine) * (1.0 - smoothstep(FL_UP - 7.0 + late, FL_UP - 2.0 + late * 0.4, s));
        float2 g = Ground(r, t);
        float turn = r.x * 1.5 + s * 0.62 + 2.0 * sin(s * 0.21);
        float far = FL_WHEEL * (0.72 + 0.4 * r.y) * (0.86 + 0.14 * sin(s * 0.5 + r.x));
        float2 sky = float2(cos(turn), sin(turn)) * far;
        float h = high + (r.z - 0.4) * 2.6 + sin(turn * 2.0 + r.y * 3.0) * 0.7;
        return float3(lerp(g.x, sky.x, away), h * up, lerp(g.y, sky.y, away));
    }
};
Bird b;
float4 r = float4(R0, R1, R2, R3);
float s = clamp(T - Rose, 0.0, 1000.0), part = U0.x;
float3 at = b.Place(r, s, T, High * 0.01), go = b.Place(r, s + 0.08, T + 0.08, High * 0.01) - at;
float flying = smoothstep(0.03, 0.5, at.y), climbs = clamp(go.y / 0.4, -1.0, 1.0);
float3 v = float3(P.y, P.z, -P.x) * 0.01, n = float3(N.y, N.z, -N.x);
if (part > 0.7)
{
    float beat = 34.0 + r.y * 8.0;
    float glide = smoothstep(0.55, 0.8, sin(s * 0.9 + r.z * 6.0)) * step(5.0, s) * (1.0 - max(climbs, 0.0));
    glide = max(glide, smoothstep(FL_UP - 6.0, FL_UP - 4.5, s) * 0.8 * step(1.0, at.y));
    float lift = lerp(sin(T * beat + r.x * 6.28) * 0.95 + 0.15, 0.22, glide), side = U1.y * 2.0 - 1.0;
    float3 open = v;
    open.y += lift * U0.y * 0.26;
    open.x = side * lerp(0.035, abs(v.x), 1.0 - 0.28 * abs(lift) * U0.y);
    float3 shut = float3(side * (0.052 - 0.030 * U0.y), 0.148 - 0.045 * U0.y, -0.045 + (v.z + 0.05) * 0.55 + U0.y * 0.16);
    v = lerp(shut, open, flying);
    n = normalize(float3(side * (0.8 - 0.7 * flying), 1.0, 0.0));
}
else if (part > 0.4) { v.y = lerp(v.y, 0.075, flying); }
else if (part > 0.1)
{
    float q = T * (0.55 + r.y * 0.3) + r.w * 20.0;
    float peck = smoothstep(0.35, 0.5, frac(q)) * (1.0 - smoothstep(0.8, 0.95, frac(q)));
    peck *= 0.75 + 0.25 * sin(T * 13.0 + r.x * 20.0);
    peck *= step(0.35, frac(sin(floor(q) * 12.9 + r.z * 78.2) * 43758.5)) * (1.0 - flying);
    v.y -= peck * U0.y * 0.165 + flying * U0.y * 0.055;
    v.z -= peck * U0.y * 0.012 + flying * U0.y * 0.015;
}
float own = r.w * 6.2832 + floor(T * 0.16 + r.z * 40.0) * 1.7;
float2 look = length(go.xz) > 0.012 ? normalize(go.xz) : float2(sin(own), cos(own));
float pitch = flying * clamp(climbs, -0.5, 0.8) * 0.8, cp = cos(pitch), sp = sin(pitch);
v.yz = float2(cp * v.y - sp * v.z, sp * v.y + cp * v.z);
float bank = -flying * 0.45 * smoothstep(3.0, 6.0, s), cb = cos(bank), sb = sin(bank);
v.y -= 0.12 * flying;
v.xy = float2(cb * v.x - sb * v.y, sb * v.x + cb * v.y);
float3 ax = float3(-look.y, 0, look.x), az = float3(-look.x, 0, -look.y);
v = (ax * v.x + float3(0, v.y, 0) + az * v.z) * (0.95 + r.z * 0.2) + at;
n = ax * n.x + float3(0, n.y, 0) + az * n.z;
Way = float3(-n.z, n.x, n.y);
return float3(-v.z, v.x, v.y) * 100.0 - P;
"""


def pigeon():
    """The bird and what flies it (World/WowPigeons.h)."""
    s = Sheet("M_Pigeon")
    s.m.set_editor_property("two_sided", True)
    chance = [s.node("PerInstanceCustomData", data_index=k, const_default_value=0.3) for k in range(4)]
    part, shade = s.uv(0), s.uv(1)
    fly = s.code(FLOCK, 3, (("Way", 3),), P=s.node("PreSkinnedPosition"), N=s.node("PreSkinnedNormal"), U0=part, U1=shade, T=s.node("Time"), R0=chance[0], R1=chance[1], R2=chance[2], R3=chance[3],
                 Rose=s.node("PerInstanceCustomData", data_index=4, const_default_value=-10000.0), High=s.node("PerInstanceCustomData", data_index=5, const_default_value=1200.0))
    out = []
    for pin in ("return", "Way"):
        t = s.node("Transform", transform_source_type=unreal.MaterialVectorCoordTransformSource.TRANSFORMSOURCE_INSTANCE, transform_type=unreal.MaterialVectorCoordTransform.TRANSFORM_WORLD)
        s.join((fly, pin), t, "")
        out.append(t)
    s.to(out[0], P.MP_WORLD_POSITION_OFFSET)
    way = s.across(out[1])
    # Blue-grey, a few white and a few brown; dark wing tips, bars and tail; the neck's green and violet.
    s.to(s.code("""
float3 coat = Which < 0.16 ? float3(0.40, 0.37, 0.32) : (Which < 0.3 ? float3(0.075, 0.033, 0.017) : (Which < 0.45 ? float3(0.015, 0.015, 0.02) : float3(0.078, 0.095, 0.133)));
float3 tint = coat * pow(0.5 + Shade.x * 0.95, 2.2);
if (Part.x > 0.4 && Part.x < 0.6) { tint = float3(0.26, 0.033, 0.024); }
float shine = Part.x > 0.1 && Part.x < 0.4 ? saturate((1 - abs(Part.y - 0.4) * 2.2) * 0.8) : 0;
float edge = 1 - saturate(dot(normalize(N), V));
return lerp(tint, lerp(float3(0.005, 0.028, 0.014), float3(0.022, 0.006, 0.026), edge), shine);
""", 3, Which=s.across(chance[1]), Part=part, Shade=shade, N=way, V=s.node("CameraVectorWS")), P.MP_BASE_COLOR)
    s.to(s.node("Constant", r=0.6), P.MP_ROUGHNESS)
    s.to(s.node("Constant", r=0.3), P.MP_SPECULAR)
    s.to(s.code("return normalize(N);", 3, N=way), P.MP_NORMAL)
    unreal.WowPeopleLibrary.make_pigeon(HOME, s.done())


def shutter():
    """A shop's roller shutter: slats of painted steel, worn at the foot, let down from its box (World/WowShutters.h)."""
    s = Sheet("M_Shutter")
    s.m.set_editor_property("two_sided", True)
    moved, way, high, paint = (s.node("PerInstanceCustomData", data_index=k, const_default_value=v) for k, v in enumerate((0.0, 0.0, 260.0, 0.5)))
    # How far down the sheet, 0 at its top.
    uv = s.code("return float2(0, 0.5 - At.y * 0.01);", 2, At=s.node("PreSkinnedPosition"))
    down = s.code("""
float t = max(T - Moved, 0.0);
float fall = saturate(t / 1.7); fall = fall * fall * (3 - 2 * fall);
fall = saturate(fall + 0.012 * sin(t * 40.0) * step(t, 1.7) * step(0.01, t));
return Way > 0.5 ? fall : (Way < -0.5 ? 1 - saturate(t / 4.0) : 0);
""", 1, T=s.node("Time"), Moved=moved, Way=way)
    s.to(s.code("return float3(0, 0, UV.y * (1 - Down) * High);", 3, UV=uv, Down=down, High=high), P.MP_WORLD_POSITION_OFFSET)
    shown, tall, coat, uv = s.across(down), s.across(high), s.across(paint), s.across(uv)
    slats = s.code("""
float up = (1 - UV.y) * Down * High;
float foot = fwidth(up);
float slat = up / 7.5, w = frac(slat), soft = saturate(foot / 5.0);
Bend = lerp((w - 0.5) * 2.0, 0, soft);
float gap = 1 - smoothstep(0.03, 0.03 + foot / 7.5 + 0.04, min(w, 1 - w));
float bar = 1 - smoothstep(9.0, 9.0 + foot, up);
float3 coat = Paint < 0.30 ? float3(0.27, 0.29, 0.29) : (Paint < 0.5 ? float3(0.045, 0.13, 0.17) : (Paint < 0.68 ? float3(0.055, 0.12, 0.085) : (Paint < 0.85 ? float3(0.36, 0.34, 0.29) : float3(0.17, 0.075, 0.045))));
float3 w3 = World * 0.01;
float rough = frac(sin(dot(floor(w3.xy * 19 + w3.yx * 7), float2(12.9, 78.2))) * 43758.5) * 0.5 + 0.5 * frac(sin(dot(floor(float2(slat, w3.x * 3 + w3.y * 3)), float2(39.3, 11.1))) * 24634.6);
float rust = smoothstep(0.72, 1.0, rough * 0.55 + 0.6 * exp(-up / 38.0)) * 0.7;
Wear = rust;
return lerp(coat * lerp(0.86, 1.08, rough), float3(0.13, 0.055, 0.026), rust) * lerp(1, 0.28, gap * (1 - soft)) * lerp(1, 0.55, bar);
""", 3, (("Bend", 1), ("Wear", 1)), UV=uv, Down=shown, High=tall, Paint=coat, World=s.node("WorldPosition"))
    s.to(slats, P.MP_BASE_COLOR)
    s.to(s.code("return lerp(0.42, 0.85, Wear);", 1, Wear=(slats, "Wear")), P.MP_ROUGHNESS)
    s.to(s.code("return 0.35 * (1 - Wear);", 1, Wear=(slats, "Wear")), P.MP_METALLIC)
    s.to(s.code("return normalize(normalize(N) * Side + float3(0, 0, Bend * 0.55));", 3, N=s.node("VertexNormalWS"), Side=s.node("TwoSidedSign"), Bend=(slats, "Bend")), P.MP_NORMAL)
    s.done()


def materials():
    """The materials alone, from the pictures already here (what wears them keeps them)."""
    for make in (head_material, hair_material, strand_material, body_material, cloth_material, thing_material):
        make()


def pieces():
    """The shapes alone, with the materials already here."""
    worn = {k: unreal.load_asset("%s/Materials/%s" % (HOME, v)) for k, v in dict(cloth="M_PeopleCloth", thing="M_PeopleThing", strand="M_PeopleStrand", **{"%s_%s" % (p, a): "MI_%s_%s" % (p, a) for a in AVATARS for p in ("head", "body", "hair")}).items()}
    say(unreal.WowPeopleLibrary.import_pieces(os.path.join(MADE, "people.bin"), HOME, worn) or "FAILED")


def assets():
    lib = unreal.WowPeopleLibrary
    made = os.path.join(MADE, "people.bin")
    if not lib.import_motion(made, HOME):
        unreal.log_error("[people] nothing in %s: run Tools/make_people.sh first" % MADE)
        return
    for name, kind in (("creases", "normal"), ("check", "mask"), ("hairs", "mask"), ("strands", "four"), ("cloth_cotton", "four"), ("cloth_wool", "four"), ("cloth_crepe", "four")):
        texture(name, kind)
    pictures = {}
    for a in AVATARS:
        for part, kind in (("head_" + a, "colour"), ("body_" + a, "colour"), ("hair_" + a, "colour"), ("head_%s_normal" % a, "normal"), ("body_%s_normal" % a, "normal")):
            pictures[part] = texture(part, kind)
    head, hair, body = head_material(), hair_material(), body_material()
    worn = {"cloth": cloth_material(), "thing": thing_material(), "strand": strand_material()}
    for a in AVATARS:
        worn["head_" + a] = of(head, "MI_head_" + a, Photo=pictures["head_" + a], Relief=pictures["head_%s_normal" % a])
        worn["body_" + a] = of(body, "MI_body_" + a, Photo=pictures["body_" + a], Relief=pictures["body_%s_normal" % a])
        worn["hair_" + a] = of(hair, "MI_hair_" + a, Photo=pictures["hair_" + a])
    say(lib.import_pieces(made, HOME, worn) or "FAILED")
    pigeon()
    shutter()


# ---- A level's people --------------------------------------------------------------------------
# Everything is found in the city itself: the walls and shop fronts of its export, what the streets' own
# step set out (Tools/import_streets.py: stalls, cafe tables, benches), the ground and the walkable ways.

CITIES = os.path.join(PROJECT, "Import", "Cities")
KIT = "/Game/Streets/Meshes/"
# (Wow::Town::Doing and Wow::People::Work, by number.)
SIT, LOOK, WAIT, SELL, ARRANGE, SWEEP, TEA, PLAY, CHAT = 2, 5, 6, 8, 9, 10, 11, 12, 13
PASSING, SELLER, WAITER, SITTER, ELDER, SWEEPER, BAKER = range(7)
CLIP_SEAT = 0.48      # metres: how high the sitting clips' own seat is (Tools/people/acts.cpp)
HEART = 95.0          # metres round the landmark: where most of them are, close enough to be a crowd
WHOLE = 170.0         # and how far out the last of them go
PEOPLE = 76
KEEPERS = 42          # at most this many of them have a place of their own
TRACE = unreal.TraceTypeQuery.TRACE_TYPE_QUERY1


def at(x, y, z):
    """The rules' metres to Unreal (WowConvert.h)."""
    return unreal.Vector(-z * 100.0, x * 100.0, y * 100.0)


def flat(a, b):
    return math.hypot(a.x - b.x, a.y - b.y) / 100.0


def facing(way):
    return unreal.Rotator(0, 0, math.degrees(math.atan2(way.y, way.x)))


class Ground:
    """What the open level can tell of a place."""

    def __init__(self, world):
        self.world = world
        self.nav = unreal.NavigationSystemV1

    def ray(self, a, b):
        hit = unreal.SystemLibrary.line_trace_single(self.world, a, b, TRACE, False, [], unreal.DrawDebugTrace.NONE, True)
        return hit.to_tuple() if hit else None

    def floor(self, p, up=60.0, down=200.0):
        """Where a boot stands at `p`, or nothing."""
        hit = self.ray(p + unreal.Vector(0, 0, up), p - unreal.Vector(0, 0, down))
        return hit[4] if hit and not hit[1] else None

    def roofed(self, p):
        # (Asked from above: a ceiling's faces are only there from the side one walks on.)
        return self.ray(p + unreal.Vector(0, 0, 4000), p + unreal.Vector(0, 0, 200)) is not None

    def places(self, p, most=5):
        """Where so many can stand in the room `p` is in: in sight of it, an arm's length from each other."""
        out = []
        for far in (0, 95, 160):
            for k in range(8 if far else 1):
                a = math.pi * k / 4 + far
                q = self.floor(p + unreal.Vector(math.cos(a) * far, math.sin(a) * far, 0))
                up = unreal.Vector(0, 0, 110)
                if len(out) < most and q and abs(q.z - p.z) < 20 and self.room(q, 30.0) and all(flat(q, o) > 0.8 for o in out) and (not far or not self.ray(p + up, q + up)):
                    out.append(q)
        return out

    def room(self, p, wide=26.0):
        """Whether someone can stand on the floor at `p` with nothing through him."""
        mid = p + unreal.Vector(0, 0, 112)
        return unreal.SystemLibrary.capsule_trace_single(self.world, mid, mid + unreal.Vector(0, 0, 4), wide, 82, TRACE, False, [], unreal.DrawDebugTrace.NONE, True) is None

    def reach(self, a, b):
        """Metres on foot from one to the other, or nothing."""
        path = self.nav.find_path_to_location_synchronously(self.world, a, b)
        return path.get_path_length() / 100.0 if path and path.is_valid() and not path.is_partial() else None


def seats_of_kit():
    """The seats and the seller's side of everything the streets' kit has, from the shapes themselves
    (Tools/streets): by the mesh's name, places as (what, x, y, z, facing x, facing z) in the thing's own metres."""
    home = os.path.join(HERE, "streets")
    if not os.path.isdir(home):
        return {}
    if home not in sys.path:
        sys.path.insert(0, home)
    try:
        import market
        import shops
        import street
    except ImportError as e:
        say("the streets' kit cannot be read (%s): its seats are left empty" % e)
        return {}
    out, now = {}, []

    def noting(make, high):
        def made(s, *more, **named):
            o, z = s.now.point((0, high, 0.02)), s.now.way((0, 0, 1))
            now.append(("seat", o[0], o[1], o[2], z[0], z[2]))
            return make(s, *more, **named)
        return made
    for module in (street, shops, market):
        for name, high in (("cafe_chair", 0.472), ("plastic_chair", 0.43)):
            if hasattr(module, name):
                setattr(module, name, noting(getattr(module, name), high))
    for module in (street, shops, market):
        for name, make in list(vars(module).items()):
            kind = name.split("_")[0]
            if not callable(make) or getattr(make, "__module__", "") != module.__name__ or kind not in ("cafe", "chairs", "dikka", "stall", "foul", "corn", "juice", "cart", "kiosk", "shop") or name == "cafe_chair":
                continue
            count = make.__code__.co_argcount
            for k in range(8 if count else 1):
                now.clear()
                try:
                    shape = make(k) if count else make()
                except Exception:  # noqa: BLE001 (a number the shape has not)
                    break
                if not hasattr(shape, "solid"):
                    break
                places = list(now) if kind != "chairs" or k != 2 else []      # (2: a stack of them)
                deep = max([b[2] + b[5] / 2 for b in shape.solid] or [0.6])
                back = min([b[2] - b[5] / 2 for b in shape.solid] or [-0.6])
                if kind == "dikka":
                    places = [("bench", -0.46, 0.455, 0.06, 0.12, 1.0), ("bench", 0.44, 0.455, 0.06, -0.2, 1.0)]
                elif kind in ("stall", "foul", "corn", "juice", "cart"):
                    places += [("seller", 0.25, 0, back - 0.38, 0, 1), ("seller", -0.3, 0, back - 0.55, 0, 1), ("buyer", -0.45, 0, deep + 0.42, 0, -1), ("buyer", 0.5, 0, deep + 0.5, 0, -1)]
                elif kind in ("shop", "kiosk") and k >= 0 and name not in ("shop_shut",):
                    places += [("keeper", 1.05, 0, deep + 0.45, 0, 1), ("buyer", 0.1, 0, deep + 0.6, 0, -1)]
                if places:
                    out[shape.name] = places
    return out


def seats_of_today():
    """The same of what a district of today is furnished with (Tools/modern/things.py), by the prop's name."""
    rand, tables = random.Random("cafe_set"), []
    for k in range(3):
        a = k * 2.094 + rand.uniform(-0.3, 0.3)     # (as its chairs were set round it)
        tables.append(("seat", math.sin(a) * 0.85, 0.48, math.cos(a) * 0.85, -math.sin(a), -math.cos(a)))
    return {
        "Prop_cafe_set": tables,
        "Prop_bench": [("bench", -0.55, 0.445, 0.02, 0.12, 1), ("bench", 0.5, 0.445, 0.02, -0.15, 1)],
        "Prop_bench_stone": [("seat", -0.5, 0.46, 0.12, 0.1, 1), ("seat", 0.3, 0.46, 0.12, -0.2, 1)],
        "Prop_shelter": [("seat", 0.1, 0.48, -0.60, 0, 1), ("seat", 1.1, 0.48, -0.60, 0.1, 1), ("keeper", -1.6, 0, 0.35, 0, 1)],
        "Prop_pergola": [("bench", -1.1, 0.46, -1.02, 0.1, 1), ("bench", 0.4, 0.46, -1.02, -0.2, 1)],
        "Prop_sofa": [("seat", -0.47, 0.45, 0.10, 0.1, 1), ("seat", 0.48, 0.45, 0.10, -0.2, 1)],
        "Prop_counter": [("seller", 0.7, 0, -0.80, 0, 1), ("buyer", -0.6, 0, 1.0, 0, -1)],
        "Prop_reception": [("seller", -1.2, 0, -0.85, 0, 1), ("buyer", 0.3, 0, 1.05, 0, -1)],
        "Prop_kiosk": [("seller", 0.6, 0.12, 0.42, 0, 1), ("buyer", 0.5, 0, 1.85, 0, -1), ("buyer", -0.7, 0, 1.95, 0.2, -1)],
        "Prop_table_goods": [("buyer", 0.35, 0, 0.98, 0, -1), ("buyer", -0.4, 0, -0.98, 0, 1)],
        "Prop_rack": [("buyer", 0.2, 0, 0.72, 0, -1)],
        "Prop_gondola": [("buyer", 0.7, 0, 0.98, 0, -1), ("buyer", -0.8, 0, -0.98, 0, 1)],
        # Beside a way in: who keeps the shop, and who looks at what is in its window.
        "Prop_doorway": [("keeper", 1.05, 0, 0.60, 0, 1), ("buyer", 2.7, 0, 1.15, 0, -1), ("buyer", -2.9, 0, 1.25, 0, -1)],
    }


def fronts(city, name, mark, reach):
    """The shop fronts of a district near `mark` (x, z): (x, z, out x, out z, wide, foot, head), the rules' metres. A front
    is a pane as high as a door, down to the street (openings.gdshader's glass)."""
    import array
    glass = {i for i, m in enumerate(city["materials"]) if m["kind"] == "openings"}
    out = []
    with open(os.path.join(CITIES, name, "city.bin"), "rb") as f:
        for m in city["meshes"]:
            o = m.get("origin")
            if not o or math.hypot(o[0] - mark[0], o[2] - mark[1]) > reach + 40:
                continue
            for s in m["sections"]:
                if s["material"] not in glass:
                    continue
                n = s["vertices"]
                f.seek(s["at"])
                v, w, i = array.array("f"), array.array("f"), array.array("i")
                v.frombytes(f.read(12 * n))
                w.frombytes(f.read(12 * n))
                f.seek(16 * n, 1)
                part = f.read(4 * n)[3::4]
                i.frombytes(f.read(4 * s["indices"]))
                for t in range(0, len(i) - 5, 6):
                    q = set(i[t:t + 6])
                    if any(part[k] > 94 for k in q):
                        continue
                    ys = [v[3 * k + 1] for k in q]
                    if max(ys) - min(ys) < 1.95 or max(ys) > 4.6 or min(ys) > 0.75:
                        continue
                    xs, zs = [v[3 * k] for k in q], [v[3 * k + 2] for k in q]
                    k = next(iter(q))
                    wide = math.hypot(max(xs) - min(xs), max(zs) - min(zs))
                    if 1.2 < wide < 9.0:
                        out.append((o[0] + sum(xs) / len(xs), o[2] + sum(zs) / len(zs), w[3 * k], w[3 * k + 2], wide, min(ys), max(ys)))
    return out


def told_apart(places, apart, start=()):
    """Of these (nearest first) those that are not within `apart` metres of one already taken."""
    kept = list(start)
    n = len(kept)
    for p in places:
        if all(flat(p, q) > apart for q in kept):
            kept.append(p)
    return kept[n:]


def pigeons_at(ground, streets, mark, kept):
    """Where flocks feed (core/match/flocks.gd): open ground under the sky with room for one, apart from each
    other, and how high over it the roofs let them wheel (cm)."""
    out = []
    for p in streets:
        if len(out) == 26:
            break
        if flat(p, mark) < 7.0 or any(flat(p, q) < 34.0 for q, _ in out) or any(flat(p, q) < 4.0 for q in kept):
            continue
        rim = [p + unreal.Vector(math.cos(k * math.pi / 4) * 270, math.sin(k * math.pi / 4) * 270, 0) for k in range(8)]
        floors = [ground.floor(q) for q in rim]
        if any(f is None or abs(f.z - p.z) > 12 for f in floors) or ground.roofed(p):
            continue
        high = 0.0
        for k in range(24):
            r, a = (5.0, 9.0, 14.0)[k % 3] * 100, k * math.pi / 12
            hit = ground.ray(p + unreal.Vector(math.cos(a) * r, math.sin(a) * r, 5000), p + unreal.Vector(math.cos(a) * r, math.sin(a) * r, 0))
            high = max(high, hit[4].z - p.z if hit else 0.0)
        high = max(high + 450.0, 1000.0)
        if high <= 2600.0:
            out.append((p, high))
    return out


def level_people(name):
    import import_city
    key = "".join(("_" + c.lower()) if c.isupper() and i and not name[i - 1].isupper() else c.lower() for i, c in enumerate(name))
    if not os.path.exists(os.path.join(CITIES, key, "city.json")):
        key = name.lower()
    with open(os.path.join(CITIES, key, "city.json"), encoding="utf-8") as f:
        city = json.load(f)
    levels = unreal.get_editor_subsystem(unreal.LevelEditorSubsystem)
    level = import_city.level_of(key)
    if not EAL.does_asset_exist(level) or not levels.load_level(level):
        return unreal.log_error("[people] no level %s" % level)
    actors = unreal.get_editor_subsystem(unreal.EditorActorSubsystem)
    everything = actors.get_all_level_actors()
    actors.destroy_actors([a for a in everything if str(a.get_folder_path()).split("/")[0] == "People"])
    area = next((a for a in everything if isinstance(a, unreal.WowPlayArea)), None)
    if not area:
        return unreal.log_error("[people] %s has no ground of its own (import_city.py)" % level)
    unreal.WowStreetLibrary.make_ready()
    world = unreal.get_editor_subsystem(unreal.UnrealEditorSubsystem).get_editor_world()
    ground = Ground(world)
    mark = area.get_editor_property("landmark")
    streets = sorted(area.get_editor_property("streets"), key=lambda p: flat(p, mark))
    near = [p for p in streets if flat(p, mark) < HEART]
    if len(near) < 60:
        near = streets[:60]
    heart = max(flat(p, mark) for p in near) + 8.0

    # Where they walk to: not only the middle of the street but along its sides, before the walls.
    walks = []
    for p in near + [q for q in streets if heart <= flat(q, mark) < WHOLE][::4]:
        eye = p + unreal.Vector(0, 0, 90)
        for k in range(8):
            a = math.pi * k / 4 + 0.3
            way = unreal.Vector(math.cos(a), math.sin(a), 0)
            hit = ground.ray(eye, eye + way * 700)
            far = (min(hit[2], 700.0) if hit else 700.0) - 75.0
            if far > 60.0:
                q = ground.floor(p + way * min(far, 520.0))
                if q and abs(q.z - p.z) < 45 and ground.room(q, 34.0):
                    walks.append(q)
    walks = told_apart([p for p in near if ground.room(p)] + walks, 2.6)
    walks = [p for p in walks if ground.reach(p, mark) is not None][:420]

    # The places of their own. (at, facing, what he does, what he is), those sitting together as one group.
    groups, stalls, benches = [], [], []

    def placed(t, spot, high=0.0):
        what, x, y, z, fx, fz = spot
        p = t.transform_location(at(x, y, z))
        way = t.transform_direction(at(fx, 0, fz))
        return what, p, facing(way)

    def standing(p, turn):
        q = ground.floor(p + unreal.Vector(0, 0, 40))
        return q if q and ground.room(q, 22.0) else None

    modern = bool(city.get("modern"))
    kit = seats_of_today() if modern else seats_of_kit()
    home = "/Game/Cities/%s/Meshes/" % key if modern else KIT
    for shape, spots in sorted(kit.items()):
        mesh = unreal.load_asset(home + shape) if EAL.does_asset_exist(home + shape) else None
        for t in (unreal.WowCityLibrary.instances_of(mesh, False) if mesh else []):
            if flat(t.translation, mark) > WHOLE:
                continue
            sat, sold = [], None
            for spot in spots:
                what, p, turn = placed(t, spot)
                if what in ("seat", "bench"):
                    sat.append((p - unreal.Vector(0, 0, CLIP_SEAT * 100), turn, what))
                elif what == "buyer":
                    q = standing(p, turn)
                    if q:
                        stalls.append((q, turn))
                elif not sold:
                    q = standing(p, turn)
                    if q:
                        sold = (q, turn, SELL if what == "seller" else WAIT, SELLER)
            if sold:
                groups.append([sold])
            if sat:
                board = shape in ("cafe_1", "cafe_4", "cafe_7")
                groups.append([(p, turn, CHAT if what == "bench" else PLAY if board else TEA if k % 2 == 0 else CHAT, ELDER if what == "bench" else SITTER) for k, (p, turn, what) in enumerate(sat[:3])])

    # A chair left before a door is somebody's.
    chairs = [m["name"] for m in city["meshes"] if m["name"].startswith("Prop") and any("plastic_monobloc" in (v or "") for s in m["sections"] for v in city["materials"][s["material"]].get("textures", {}).values())]
    for prop in chairs:
        path = "/Game/Cities/%s/Meshes/%s" % (key, prop)
        for t in (unreal.WowCityLibrary.instances_of(unreal.load_asset(path), False) if EAL.does_asset_exist(path) else []):
            if flat(t.translation, mark) < heart:
                _, p, turn = placed(t, ("seat", 0, 0.44, 0.02, 0, 1))
                groups.append([(p - unreal.Vector(0, 0, CLIP_SEAT * 100), turn, CHAT if len(groups) % 2 else SIT, ELDER)])

    # The shops: their keepers by the door, and those who look at what is in the window.
    keepers = []
    lm = city["landmark"]["at"]
    shops = fronts(city, key, lm, WHOLE)
    for x, z, ox, oz, wide, *_ in shops:
        side = 0.5 * wide - 0.35
        out = at(ox, 0, oz)
        door = at(x + oz * side + ox * 0.62, 0.3, z - ox * side + oz * 0.62)
        q = ground.floor(door + unreal.Vector(0, 0, 60))
        if q and flat(q, mark) < heart and ground.room(q, 24.0):
            keepers.append((q, facing(out)))
            w = ground.floor(at(x - oz * side * 0.2 + ox * 1.05, 0.6, z + ox * side * 0.2 + oz * 1.05))
            if w and ground.room(w, 24.0):
                stalls.append((w, facing(out * -1)))
    keepers.sort(key=lambda k: flat(k[0], mark))
    for n, (q, turn) in enumerate(keepers):
        groups.append([(q, turn, SWEEP if n % 6 == 4 else WAIT if n % 3 == 1 else SELL, SWEEPER if n % 6 == 4 else SELLER)])

    # Nearest first, no two groups on top of each other, each one's place reached on foot (he runs from it).
    def fair(g):
        # (What the streets set out is taken before a bare doorway.)
        return flat(g[0][0], mark) + (45.0 if g[0][3] in (SELLER, SWEEPER) and g[0][2] != SELL else 0.0)
    groups.sort(key=fair)
    posts, taken, kinds = [], [], {}
    for g in groups:
        p = g[0][0]
        if len(posts) + len(g) > KEEPERS or any(flat(p, q) < 3.4 for q in taken):
            continue
        kind = g[0][3]
        if kinds.get(kind, 0) >= {SELLER: 22, SWEEPER: 4, SITTER: 14, ELDER: 12}[kind]:
            continue
        foot = min(walks, key=lambda w: flat(w, p), default=None)
        if not foot or flat(foot, p) > 9.0:
            continue
        taken.append(p)
        kinds[kind] = kinds.get(kind, 0) + len(g)
        posts += g
    stalls = [s for s in stalls if min((flat(s[0], w) for w in walks), default=99) < 5.0]
    stalls = [s for s in stalls if s[0] in told_apart([q for q, _ in stalls], 1.1)][:90]

    # The houses' own rooms, to run into: where the loot of the ground floor lies, under a roof.
    # (The export has it as on flat ground: Algiers and Amman stand on hills.)
    import relief
    rooms = []
    for p in sorted((at(q[0], q[1] + relief.floor_at(key, q[0], q[2]), q[2]) for q in city["loot"] if q[1] < 0.8), key=lambda q: flat(q, mark)):
        if flat(p, mark) < WHOLE + 30 and all(flat(p, r) > 5.0 for r in rooms) and ground.roofed(p):
            q = ground.floor(p)
            if q and ground.reach(q, mark) is not None and len(ground.places(q)) > 1:
                rooms.append(q)
    inside = [q for r in rooms for q in ground.places(r)]

    folk = actors.spawn_actor_from_class(unreal.WowTownsfolk, mark)
    folk.set_actor_label("People")
    folk.set_folder_path("People")

    def turned(pairs):
        return [unreal.Transform(p, r, unreal.Vector(1, 1, 1)) for p, r in pairs]
    own = []
    for p, turn, doing, work in posts:
        o = unreal.WowTownPost()
        o.set_editor_property("at", unreal.Transform(p, turn, unreal.Vector(1, 1, 1)))
        o.set_editor_property("doing", doing)
        o.set_editor_property("work", work)
        own.append(o)
    for k, v in dict(city=key, count=min(PEOPLE, 80), streets=walks, stalls=turned(stalls), benches=[], posts=own, doors=[unreal.Transform(p, unreal.Rotator(), unreal.Vector(1, 1, 1)) for p in inside]).items():
        folk.set_editor_property(k, v)
    flocks = pigeons_at(ground, streets, mark, [p for p, *_ in posts])
    if flocks:
        birds = actors.spawn_actor_from_class(unreal.WowPigeons, mark)
        birds.set_actor_label("Pigeons")
        birds.set_folder_path("People")
        birds.set_editor_property("places", [p for p, _ in flocks])
        birds.set_editor_property("heights", [h for _, h in flocks])
    seen, sheets = set(), []
    for x, z, ox, oz, wide, foot, head in shops:
        spot = (round(x * 2), round(z * 2), round(foot))
        if spot not in seen:
            seen.add(spot)
            sheets.append(unreal.Transform(at(x + ox * 0.07, (foot + head) / 2, z + oz * 0.07), facing(at(ox, 0, oz)), unreal.Vector(1, wide, head - foot)))
    if sheets and hasattr(unreal, "WowShutters"):
        doors = actors.spawn_actor_from_class(unreal.WowShutters, mark)
        doors.set_actor_label("Shutters")
        doors.set_folder_path("People")
        doors.set_editor_property("fronts", sheets[:400])
    say("%s: %d flocks of pigeons, %d shutters" % (key, len(flocks), len(sheets)))
    say("%s: places of their own at %s" % (key, "; ".join("%.0f, %.0f" % (p.y / 100.0, -p.x / 100.0) for p, *_ in posts[:12])))
    levels.save_current_level()
    say("%s: %d people round %.0f m; %d places to walk to, %d with a place of their own (%s), %d fronts and stalls to look at, %d houses to run into" % (
        key, min(PEOPLE, 80), heart, len(walks), len(posts), ", ".join("%d %s" % (n, ("passing", "sellers", "waiters", "at tea", "elders", "sweepers", "bakers")[k]) for k, n in sorted(kinds.items())), len(stalls), len(rooms)))


def main(name, opts=None):
    level_people(name)


if __name__ == "__main__":
    # (Several in one go: "pieces pigeon cairo dubai".)
    parts = dict(assets=assets, materials=materials, pieces=pieces, pigeon=pigeon, shutter=shutter)
    todo = [w for w in sys.argv[1:] if not w.startswith("-")]
    for word in todo:
        parts[word]() if word in parts else main(word)
