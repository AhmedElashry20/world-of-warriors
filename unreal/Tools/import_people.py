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
import sys

import unreal

HERE = os.path.dirname(os.path.abspath(__file__))
PROJECT = os.path.dirname(HERE)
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
    """`kind`: colour (its fourth number a mask), normal (green up, as Godot's), mask (plain numbers)."""
    task = unreal.AssetImportTask()
    for k, v in dict(filename=os.path.join(MADE, name + ".png"), destination_path=HOME + "/Textures", destination_name="T_" + name, automated=True, replace_existing=True, save=False).items():
        task.set_editor_property(k, v)
    TOOLS.import_asset_tasks([task])
    t = unreal.load_asset("%s/Textures/T_%s" % (HOME, name))
    if kind != "colour":
        t.set_editor_property("srgb", False)
        t.set_editor_property("compression_settings", unreal.TextureCompressionSettings.TC_NORMALMAP if kind == "normal" else unreal.TextureCompressionSettings.TC_MASKS)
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

    def code(self, text, size, outputs=(), **pins):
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
        for k, v in pins.items():
            self.join(v, n, k)
        return n

    def number(self, at):
        return self.node("PerInstanceCustomData", data_index=at, const_default_value=0.0 if at < MAIN or at == BEARD else 0.5)

    def three(self, at):
        return self.code("return float3(R, G, B);", 3, R=self.number(at), G=self.number(at + 1), B=self.number(at + 2))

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

    def moved(self, push=None):
        """The corner moved with its bones; returns the way it looks then, in the world."""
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
    push = s.code("return Mark.r * max(Beard - 0.4, 0) * 1.3;", 1, Mark=mark, Beard=beard)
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
    colour = s.code("""
float3 skin = Photo.rgb * Skin;
float3 own = lerp(skin, Photo.rgb / 0.30 * Hair, Photo.a);
return lerp(own, Hair * (0.55 + 0.9 * Hairs.r), Grown * 0.94);
""", 3, Photo=(photo, "RGBA"), Skin=s.across(s.three(SKIN)), Hair=s.across(s.three(SECOND)), Hairs=(hairs, "RGB"), Grown=hair)
    s.to(colour, P.MP_BASE_COLOR)
    s.to(s.code("return lerp(0.46, 0.66, saturate(Photo.a + Grown));", 1, Photo=(photo, "RGBA"), Grown=hair), P.MP_ROUGHNESS)
    s.to(s.code("return lerp(0.42, 0.25, saturate(Photo.a + Grown));", 1, Photo=(photo, "RGBA"), Grown=hair), P.MP_SPECULAR)
    s.to(s.code("return Colour * float3(1.0, 0.42, 0.28) * 0.7;", 3, Colour=colour), P.MP_SUBSURFACE_COLOR)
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


def body_material():
    s = Sheet("M_PeopleBody")
    mark = s.node("VertexColor")
    way = s.moved()
    uv = s.uv(0)
    photo = s.picture("Photo", unreal.load_asset(HOME + "/Textures/T_body_08m"), KIND.SAMPLERTYPE_COLOR, uv)
    relief = s.picture("Relief", unreal.load_asset(HOME + "/Textures/T_body_08m_normal"), KIND.SAMPLERTYPE_NORMAL, uv)
    # The photograph's own cloth in the person's colour; his hands in that of his face.
    s.to(s.code("""
float3 cloth = Photo.rgb / 0.30 * lerp(Main, Second, Mark.b);
return saturate(lerp(cloth, Photo.rgb * Skin, Photo.a));
""", 3, Photo=(photo, "RGBA"), Mark=mark, Main=s.across(s.three(MAIN)), Second=s.across(s.three(SECOND)), Skin=s.across(s.three(SKIN))), P.MP_BASE_COLOR)
    s.to(s.code("return lerp(lerp(0.82, 0.45, Mark.b), 0.5, Photo.a);", 1, Photo=(photo, "RGBA"), Mark=mark), P.MP_ROUGHNESS)
    s.to(s.code("return lerp(0.28, 0.42, max(Photo.a, Mark.b));", 1, Photo=(photo, "RGBA"), Mark=mark), P.MP_SPECULAR)
    s.relief(way, uv, (relief, "RGB"), 1.0)
    return s.done()


def cloth_material():
    s = Sheet("M_PeopleCloth")
    s.m.set_editor_property("two_sided", True)
    mark = s.node("VertexColor")
    way = s.moved()
    metres, place = s.uv(0), s.uv(1)
    check = s.picture("Check", unreal.load_asset(HOME + "/Textures/T_check"), KIND.SAMPLERTYPE_MASKS, s.code("return M / 0.052;", 2, M=metres))
    creases = s.picture("Creases", unreal.load_asset(HOME + "/Textures/T_creases"), KIND.SAMPLERTYPE_NORMAL, s.code("return M / 0.62;", 2, M=metres))
    weave = s.picture("Weave", unreal.load_asset(HOME + "/Textures/T_weave"), KIND.SAMPLERTYPE_NORMAL, s.code("return M / 0.030;", 2, M=metres))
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
float line = 1 - smoothstep(0.0006, 0.0006 + max(fwidth(Place.y), 0.0012), abs(abs(Place.y) - 0.017));
base *= 1 - 0.30 * line * cotton * step(Metres.y, 0.40) * step(0.0, Metres.y);
float hem = 1 - smoothstep(0.0005, 0.0005 + max(edge, 0.0012), abs(Place.x - 0.022));
base *= 1 - 0.22 * hem * (1 - step(0.5, Mark.a));
return base * lerp(0.62, 1.0, Mark.g) * (Mark.g < 0.1 ? 0.03 : 1);
""", 3, Mark=mark, Place=place, Metres=metres, Check=(check, "RGB"), Trim=trim, Main=s.across(s.three(MAIN)), Second=s.across(s.three(SECOND)))
    s.to(colour, P.MP_BASE_COLOR)
    s.to(s.code("return lerp(Mark.b > 0.65 ? 0.62 : 0.86, 0.34, Trim);", 1, Mark=mark, Trim=trim), P.MP_ROUGHNESS)
    s.to(s.code("return Trim * 0.75;", 1, Trim=trim), P.MP_METALLIC)
    s.to(s.code("return Mark.b > 0.65 ? 0.32 : 0.22;", 1, Mark=mark), P.MP_SPECULAR)
    s.to(s.code("return lerp(0.55, 1.0, Mark.g);", 1, Mark=mark), P.MP_AMBIENT_OCCLUSION)
    both = s.code("return normalize(float3(A.xy * 0.85 + B.xy * 0.35, A.z));", 3, A=(creases, "RGB"), B=(weave, "RGB"))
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


def assets():
    lib = unreal.WowPeopleLibrary
    made = os.path.join(MADE, "people.bin")
    if not lib.import_motion(made, HOME):
        unreal.log_error("[people] nothing in %s: run Tools/make_people.sh first" % MADE)
        return
    for name, kind in (("creases", "normal"), ("weave", "normal"), ("check", "mask"), ("hairs", "mask")):
        texture(name, kind)
    pictures = {}
    for a in AVATARS:
        for part, kind in (("head_" + a, "colour"), ("body_" + a, "colour"), ("hair_" + a, "colour"), ("head_%s_normal" % a, "normal"), ("body_%s_normal" % a, "normal")):
            pictures[part] = texture(part, kind)
    head, hair, body = head_material(), hair_material(), body_material()
    materials = {"cloth": cloth_material(), "thing": thing_material()}
    for a in AVATARS:
        materials["head_" + a] = of(head, "MI_head_" + a, Photo=pictures["head_" + a], Relief=pictures["head_%s_normal" % a])
        materials["body_" + a] = of(body, "MI_body_" + a, Photo=pictures["body_" + a], Relief=pictures["body_%s_normal" % a])
        materials["hair_" + a] = of(hair, "MI_hair_" + a, Photo=pictures["hair_" + a])
    say(lib.import_pieces(made, HOME, materials) or "FAILED")


if __name__ == "__main__":
    words = [w for w in sys.argv[1:] if not w.startswith("-")]
    if words == ["assets"]:
        assets()
