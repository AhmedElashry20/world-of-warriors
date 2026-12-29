"""Brings in what soldiers dress wounds with and what lies about to be taken, and fills the set the game
draws them from (/Game/Kit/WowKitSet; Combat/WowKitSet.h). After `sh unreal/Tools/make_kit.sh`:
    UnrealEditor-Cmd WorldOfWarriors.uproject -run=pythonscript -script="Tools/import_kit.py" -AllowCommandletRendering
Everything here is this project's own work, made out of formulas (Tools/kit): no one's models or sounds.
`looks` after the script's name makes only the materials again, `sheen` only the one laid over guns."""

import os
import sys

import unreal

HERE = os.path.dirname(os.path.abspath(__file__))
FROM = os.path.join(os.path.dirname(HERE), "Import", "Kit")
HOME = "/Game/Kit"
MEL = unreal.MaterialEditingLibrary
EAL = unreal.EditorAssetLibrary
TOOLS = unreal.AssetToolsHelpers.get_asset_tools()
P = unreal.MaterialProperty
F1, F3 = unreal.CustomMaterialOutputType.CMOT_FLOAT1, unreal.CustomMaterialOutputType.CMOT_FLOAT3


def say(text):
    unreal.log_warning("[kit] " + text)


def fresh(name, folder, cls, factory):
    path = "%s/%s" % (folder, name)
    return EAL.load_asset(path) if EAL.does_asset_exist(path) else TOOLS.create_asset(name, folder, cls, factory)


class Look:
    """A material: one node that calls into Shaders/WowKit.ush, what goes in and what comes out."""

    def __init__(self, name, **props):
        self.m = fresh(name, HOME + "/Materials", unreal.Material, unreal.MaterialFactoryNew())
        MEL.delete_all_material_expressions(self.m)
        for k, v in props.items():
            self.m.set_editor_property(k, v)
        self.m.set_editor_property("tangent_space_normal", False)
        self.y = -700
        self.ins = []

    def node(self, cls, **props):
        self.y += 100
        n = MEL.create_material_expression(self.m, cls, -1100, self.y)
        for k, v in props.items():
            n.set_editor_property(k, v)
        return n

    def wire(self, a, pin, b, to):
        if not MEL.connect_material_expressions(a, pin, b, to):
            unreal.log_error("[kit] %s: %s not connected" % (self.m.get_name(), to))

    def add(self, name, n, pin=""):
        self.ins.append((name, n, pin))
        return n

    def scalar(self, name, value, data=None):
        n = self.node(unreal.MaterialExpressionScalarParameter, parameter_name=name, default_value=value)
        if data is not None:
            n.set_editor_property("use_custom_primitive_data", True)
            n.set_editor_property("primitive_data_index", data)
        return self.add(name, n)

    def usual(self):
        """Where on the thing this is, the way it faces, how much of it a pixel takes in; its vertices' own."""
        world = self.node(unreal.MaterialExpressionWorldPosition)
        here = self.add("At", self.node(unreal.MaterialExpressionTransformPosition, transform_source_type=unreal.MaterialPositionTransformSource.TRANSFORMPOSSOURCE_WORLD,
                                        transform_type=unreal.MaterialPositionTransformSource.TRANSFORMPOSSOURCE_INSTANCE))
        self.wire(world, "", here, "")
        for axis, cls in (("Dx", unreal.MaterialExpressionDDX), ("Dy", unreal.MaterialExpressionDDY)):
            d = self.add(axis, self.node(cls))
            self.wire(here, "", d, "")
        face = self.add("Face", self.node(unreal.MaterialExpressionTransform, transform_source_type=unreal.MaterialVectorCoordTransformSource.TRANSFORMSOURCE_WORLD,
                                          transform_type=unreal.MaterialVectorCoordTransform.TRANSFORM_INSTANCE))
        self.wire(self.node(unreal.MaterialExpressionVertexNormalWS), "", face, "")
        c = self.add("Rgb", self.node(unreal.MaterialExpressionVertexColor))
        self.ins.append(("Shade", c, "A"))
        self.add("Uv", self.node(unreal.MaterialExpressionTextureCoordinate, coordinate_index=0))
        self.add("Uv1", self.node(unreal.MaterialExpressionTextureCoordinate, coordinate_index=1))
        self.add("Uv2", self.node(unreal.MaterialExpressionTextureCoordinate, coordinate_index=2))

    def finish(self, code, mask=False):
        c = MEL.create_material_expression(self.m, unreal.MaterialExpressionCustom, -400, 0)
        c.set_editor_property("output_type", F3)
        c.set_editor_property("description", self.m.get_name())
        c.set_editor_property("include_file_paths", ["/Project/WowKit.ush"])
        ins = []
        for name, _, _ in self.ins:
            i = unreal.CustomInput()
            i.set_editor_property("input_name", name)
            ins.append(i)
        c.set_editor_property("inputs", ins)
        outs = []
        for name, kind in (("OutNormal", F3), ("OutGlow", F3), ("OutRough", F1), ("OutMetal", F1), ("OutAO", F1), ("OutMask", F1)):
            o = unreal.CustomOutput()
            o.set_editor_property("output_name", name)
            o.set_editor_property("output_type", kind)
            outs.append(o)
        c.set_editor_property("additional_outputs", outs)
        c.set_editor_property("code", code)
        for name, n, pin in self.ins:
            self.wire(n, pin, c, name)
        turn = MEL.create_material_expression(self.m, unreal.MaterialExpressionTransform, -150, 120)
        turn.set_editor_property("transform_source_type", unreal.MaterialVectorCoordTransformSource.TRANSFORMSOURCE_INSTANCE)
        turn.set_editor_property("transform_type", unreal.MaterialVectorCoordTransform.TRANSFORM_WORLD)
        self.wire(c, "OutNormal", turn, "")
        # (As bright to the eye by night as by day: it is a hint, not a lamp.)
        glow = MEL.create_material_expression(self.m, unreal.MaterialExpressionMultiply, -150, 260)
        seen = MEL.create_material_expression(self.m, unreal.MaterialExpressionEyeAdaptationInverse, -400, 420)
        self.wire(c, "OutGlow", seen, "LightValue")
        one = MEL.create_material_expression(self.m, unreal.MaterialExpressionConstant, -600, 460)
        one.set_editor_property("r", 1.0)
        self.wire(one, "", seen, "Alpha")
        self.wire(seen, "", glow, "A")
        self.wire(one, "", glow, "B")
        wires = [(c, "return", P.MP_BASE_COLOR), (turn, "", P.MP_NORMAL), (glow, "", P.MP_EMISSIVE_COLOR), (c, "OutRough", P.MP_ROUGHNESS), (c, "OutMetal", P.MP_METALLIC), (c, "OutAO", P.MP_AMBIENT_OCCLUSION)]
        if mask:
            wires.append((c, "OutMask", P.MP_OPACITY_MASK))
        for n, pin, prop in wires:
            if not MEL.connect_material_property(n, pin, prop):
                unreal.log_error("[kit] %s: output %s not connected" % (self.m.get_name(), pin or prop))
        MEL.set_base_material_usage(self.m, unreal.MaterialUsage.MATUSAGE_NANITE, True)
        for e in MEL.recompile_material(self.m) or []:
            unreal.log_error("[kit] %s: %s" % (self.m.get_name(), e))
        EAL.save_loaded_asset(self.m)
        return self.m


STUFF = """OutMask = 1; OutGlow = 0;
float Wide = max(length(Dx), length(Dy));
float3 Paint = KitLinear(Rgb), C, N; float R, M, O;
KitStuff(At, normalize(Face), Wide, Paint, Uv1.x, Uv1.y, Uv2.x, Shade, Uv2.y, C, N, R, M, O);
"""


def looks():
    kit = Look("M_Kit")
    kit.usual()
    kit.add("Eye", kit.node(unreal.MaterialExpressionCameraVectorWS))
    kit.add("FaceW", kit.node(unreal.MaterialExpressionVertexNormalWS))
    # (A thing near enough to take: Combat/WowPickup.cpp.)
    kit.scalar("Near", 0.0, 0)
    kit_m = kit.finish(STUFF + """float Rim = pow(saturate(1.0 - abs(dot(normalize(FaceW), Eye))), 2.2);
OutGlow = float3(1.0, 0.93, 0.78) * (Near * (0.012 + 0.16 * Rim));
OutNormal = N; OutRough = R; OutMetal = M; OutAO = O;
return C;""")

    wrap = Look("M_KitWrap", blend_mode=unreal.BlendMode.BLEND_MASKED, two_sided=True)
    wrap.usual()
    wrap.scalar("Done", 1.0)
    wrap.scalar("Blood", 0.0)
    wrap_m = wrap.finish(STUFF + """OutMask = Uv.x < Done ? 1.0 : 0.0;
KitSoak(Uv, At, Blood, C, R);
OutNormal = N; OutRough = R; OutMetal = 0; OutAO = O;
return C * lerp(0.62, 1.0, smoothstep(0.0, 0.10, min(Uv.y, 1.0 - Uv.y)));""", mask=True)

    stain = Look("M_KitStain", blend_mode=unreal.BlendMode.BLEND_MASKED, two_sided=False)
    stain.usual()
    stain.scalar("Blood", 1.0)
    stain.scalar("Wet", 1.0)
    stain_m = stain.finish(STUFF + """OutMask = KitStain(Uv, At, Blood);
OutNormal = N; OutRough = lerp(0.85, 0.30, Wet); OutMetal = 0; OutAO = 1;
return lerp(float3(0.045, 0.012, 0.009), float3(0.115, 0.004, 0.004), Wet) * (0.75 + 0.5 * KitSpots(At.xy * 2.3));""", mask=True)
    return kit_m, wrap_m, stain_m


def sheen():
    """The light along the edges of a gun near enough to take, laid over whatever it is made of."""
    m = fresh("M_KitSheen", HOME + "/Materials", unreal.Material, unreal.MaterialFactoryNew())
    MEL.delete_all_material_expressions(m)
    m.set_editor_property("blend_mode", unreal.BlendMode.BLEND_ADDITIVE)
    m.set_editor_property("shading_model", unreal.MaterialShadingModel.MSM_UNLIT)
    rim = MEL.create_material_expression(m, unreal.MaterialExpressionFresnel, -900, 0)
    rim.set_editor_property("exponent", 2.4)
    rim.set_editor_property("base_reflect_fraction", 0.05)
    colour = MEL.create_material_expression(m, unreal.MaterialExpressionConstant3Vector, -900, 200)
    colour.set_editor_property("constant", unreal.LinearColor(0.16, 0.149, 0.125, 1.0))
    lit = MEL.create_material_expression(m, unreal.MaterialExpressionMultiply, -600, 60)
    seen = MEL.create_material_expression(m, unreal.MaterialExpressionEyeAdaptationInverse, -350, 60)
    one = MEL.create_material_expression(m, unreal.MaterialExpressionConstant, -600, 260)
    one.set_editor_property("r", 1.0)
    for a, b, to in ((rim, lit, "A"), (colour, lit, "B"), (lit, seen, "LightValue"), (one, seen, "Alpha")):
        if not MEL.connect_material_expressions(a, "", b, to):
            unreal.log_error("[kit] M_KitSheen: %s not connected" % to)
    MEL.connect_material_property(seen, "", P.MP_EMISSIVE_COLOR)
    for e in MEL.recompile_material(m) or []:
        unreal.log_error("[kit] M_KitSheen: %s" % e)
    EAL.save_loaded_asset(m)
    return m


def pivots():
    out = {}
    path = os.path.join(FROM, "places.txt")
    for line in open(path) if os.path.exists(path) else []:
        name, _, x, y, z, ax, ay, az = line.split()
        axis = unreal.Vector(float(ax), float(az), float(ay))
        out[name] = unreal.Transform(location=unreal.Vector(float(x) * 100, float(z) * 100, float(y) * 100), rotation=unreal.MathLibrary.make_rot_from_x(axis), scale=unreal.Vector(1, 1, 1))
    return out


def main():
    if "sheen" in sys.argv[1:]:
        kit = EAL.load_asset(HOME + "/WowKitSet")
        kit.set_editor_property("sheen", sheen())
        EAL.save_loaded_asset(kit)
        return
    kit_m, wrap_m, stain_m = looks()
    if "looks" in sys.argv[1:]:
        return
    things, faces = {}, 0
    for file in sorted(os.listdir(FROM)):
        if not file.endswith(".kit"):
            continue
        thing, piece = file[:-4].split(".")
        name = thing if piece == "body" else "%s_%s" % (thing, piece)
        cut = thing == "strip" or name in ("wrap_arms", "wrap_body")
        look = stain_m if piece == "stain" else wrap_m if cut else kit_m
        mesh = unreal.WowKitLibrary.make_mesh(os.path.join(FROM, file), HOME + "/Meshes", "SM_" + name, look, not cut and piece != "stain")
        if not mesh:
            unreal.log_error("[kit] %s was not made" % file)
            continue
        EAL.save_loaded_asset(mesh)
        things[name] = mesh
        faces += mesh.get_num_triangles(0)
    sounds = {}
    for file in sorted(os.listdir(FROM)):
        if file.endswith(".wav"):
            task = unreal.AssetImportTask()
            for k, v in dict(filename=os.path.join(FROM, file), destination_path=HOME + "/Sounds", destination_name=file[:-4], automated=True, replace_existing=True, save=True).items():
                task.set_editor_property(k, v)
            TOOLS.import_asset_tasks([task])
            sounds[file[:-4]] = EAL.load_asset("%s/Sounds/%s" % (HOME, file[:-4]))
    factory = unreal.DataAssetFactory()
    factory.set_editor_property("data_asset_class", unreal.WowKitSet)
    kit = fresh("WowKitSet", HOME, None, factory)
    kit.set_editor_property("things", {unreal.Name(k): v for k, v in things.items()})
    kit.set_editor_property("sounds", {unreal.Name(k): v for k, v in sounds.items() if v})
    kit.set_editor_property("sheen", sheen())
    kit.set_editor_property("pivots", {unreal.Name(k): v for k, v in pivots().items()})
    EAL.save_loaded_asset(kit)
    say("%d things of %d triangles in all, %d sounds" % (len(things), faces, len(sounds)))


if __name__ == "__main__":
    main()
