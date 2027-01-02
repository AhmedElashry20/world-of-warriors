"""The wardrobe's colours over what a soldier wears and carries (Shaders/WowWear.ush): a node put between what a
master material has reckoned as its colour and whatever comes after (the weather, Tools/weathered.py, or the
output), by each importer as it makes its master; or by Tools/import_wardrobe.py on the masters already
made (safe to run again). The numbers are set by Player/WowOutfit.cpp; with none of them set nothing changes."""

import unreal

EAL = unreal.EditorAssetLibrary
MEL = unreal.MaterialEditingLibrary
P = unreal.MaterialProperty
KIND = unreal.MaterialSamplerType
MARK = "Wear"
DONE = (MARK, "Scorch")      # (what lies over it already: Tools/scorched.py)
F1, F3 = unreal.CustomMaterialOutputType.CMOT_FLOAT1, unreal.CustomMaterialOutputType.CMOT_FLOAT3
CLOTH, GUN, ARMS = "/Game/Soldier/Materials/M_Soldier", "/Game/Weapons/Materials/M_Weapon", "/Game/Weapons/Materials/M_ViewArms"
BLOBS, WHITE, WEAR = "/Game/Wardrobe/T_Blobs", "/Engine/EngineResources/WhiteSquareTexture", "/Game/Weapons/Textures/T_wear"


def wrong(text):
    unreal.log_error("[wardrobe] " + text)


class Sheet:
    """A material's nodes, written beside those it has."""

    def __init__(self, m):
        self.m, self.y = m, -200

    def node(self, cls, **props):
        self.y -= 110
        n = MEL.create_material_expression(self.m, getattr(unreal, "MaterialExpression" + cls), -260, self.y)
        for k, v in props.items():
            n.set_editor_property(k, v)
        return n

    def number(self, name, value):
        return self.node("ScalarParameter", parameter_name=name, default_value=value), ""

    def colour(self, name):
        return self.node("VectorParameter", parameter_name=name, default_value=unreal.LinearColor(0, 0, 0, 1)), ""

    def code(self, text, kind, pins):
        ins = []
        for name in pins:
            i = unreal.CustomInput()
            i.set_editor_property("input_name", name)
            ins.append(i)
        c = self.node("Custom", code=text, output_type=kind, inputs=ins, include_file_paths=["/Project/WowWear.ush"], desc=MARK)
        for name, (n, out) in pins.items():
            if not MEL.connect_material_expressions(n, out, c, name):
                wrong("%s: %s not joined" % (self.m.get_name(), name))
        return c

    def picture(self, name, path, kind, uv):
        t = EAL.load_asset(path)
        if not t:
            wrong("no %s" % path)
        n = self.node("TextureSampleParameter2D", parameter_name=name, texture=t, sampler_type=kind)
        MEL.connect_material_expressions(uv, "", n, "UVs")
        return n, "RGB"


def _before(m, prop):
    """What gives the colour before the weather: the node, its pin, and how another is put in its place."""
    n = MEL.get_material_property_input_node(m, prop)
    if n and prop == P.MP_BASE_COLOR and str(n.get_editor_property("desc")) == "Weather":
        own = MEL.get_inputs_for_material_expression(m, n)[0]
        return own, MEL.get_input_node_output_name_for_material_expression(n, own), lambda new: MEL.connect_material_expressions(new, "", n, "Colour")
    return n, MEL.get_material_property_input_node_output_name(m, prop) if n else "", lambda new: MEL.connect_material_property(new, "", prop)


def cloth(m, sleeve=False):
    """A garment; or the player's own arms, whose sleeves the mesh's green tells from the gloves."""
    own, pin, put = _before(m, P.MP_BASE_COLOR)
    if not own or str(own.get_editor_property("desc")) in DONE:
        return False
    s = Sheet(m)
    uv = s.code("return UV * Times;", unreal.CustomMaterialOutputType.CMOT_FLOAT2, {"UV": (s.node("TextureCoordinate"), ""), "Times": s.number("WearTimes", 2.0)})
    pins = {"Own": (own, pin), "Print": s.picture("WearPrint", BLOBS, KIND.SAMPLERTYPE_MASKS, uv), "Kind": s.number("WearKind", 0.0), "Middle": s.number("WearMiddle", 0.2), "Skin": s.number("WearSkin", 0.0)}
    if sleeve:
        pins["Where"] = (s.node("VertexColor"), "")
    pins.update({n: s.colour(n) for n in ("Wear0", "Wear1", "Wear2", "Wear3")})
    dye = "WearCloth(Own.rgb, Print.r, Kind, Middle, Skin, Wear0, Wear1, Wear2, Wear3)"
    return put(s.code("return lerp(Own.rgb, %s, saturate(Where.g));" % dye if sleeve else "return %s;" % dye, F3, pins))


def gun(m):
    own, pin, put = _before(m, P.MP_BASE_COLOR)
    if not own or str(own.get_editor_property("desc")) in DONE:
        return False
    s = Sheet(m)
    kind = s.number("PaintKind", 0.0)
    place, faces = s.node("VertexInterpolator"), s.node("VertexInterpolator")
    MEL.connect_material_expressions(s.node("PreSkinnedPosition"), "", place, "")
    MEL.connect_material_expressions(s.node("PreSkinnedNormal"), "", faces, "")
    uv = s.code("return WearGunPlace(At, Way, 8.5f);", unreal.CustomMaterialOutputType.CMOT_FLOAT2, {"At": (place, ""), "Way": (faces, "")})
    hands = s.code("return UV * Times;", unreal.CustomMaterialOutputType.CMOT_FLOAT2, {"UV": (s.node("TextureCoordinate"), ""), "Times": s.number("WearTile", 3.0)})
    pins = {"Own": (own, pin), "Kind": kind, "Paint": s.colour("PaintColour"), "Picture": s.picture("PaintMap", WHITE, KIND.SAMPLERTYPE_COLOR, uv), "Hand": s.picture("WearMap", WEAR, KIND.SAMPLERTYPE_MASKS, hands)}
    ok = put(s.code("float Bare = saturate(Hand.g * 1.4f - 0.25f) * smoothstep(0.35f, 0.75f, Hand.r); return WearGun(Own.rgb, Kind, Paint, Picture, Bare);", F3, pins))
    # (Enamel over the metal.)
    metal, at, to = _before(m, P.MP_METALLIC)
    return to(s.code("return Metal * lerp(1.0f, 0.3f, saturate(Kind));", F1, {"Metal": (metal, at), "Kind": kind})) and ok if metal else ok


def given(m):
    """For an importer: dyes the master it has just made, if it is one of the three."""
    path = m.get_path_name().split(".")[0]
    return cloth(m, path == ARMS) if path in (CLOTH, ARMS) else gun(m) if path == GUN else False
