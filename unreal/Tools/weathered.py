"""What a soldier wears and carries takes the weather as the people of the streets do (Shaders/WowPeople.ush): wet and dark in
rain, dusted over in a storm, and his boots and knees dusty on any day. Put between what a master material had reckoned and
its outputs, by each importer as it makes its master; or by itself on the masters already made (safe to run again):
    UnrealEditor-Cmd WorldOfWarriors.uproject -run=pythonscript -script="<path>/Tools/weathered.py" -AllowCommandletRendering"""

import unreal

EAL = unreal.EditorAssetLibrary
MEL = unreal.MaterialEditingLibrary
P = unreal.MaterialProperty
MARK = "Weather"

# Master: how much water what it is on takes in (cloth 1, steel 0), and how far its own zero is over the ground (cm: the feet
# of a body; a weapon and the arms of the player's own view have no feet to be dusty).
MASTERS = {
    "/Game/Soldier/Materials/M_Soldier": (1.0, 0.0),
    "/Game/Weapons/Materials/M_Weapon": (0.0, 120.0),
    "/Game/Weapons/Materials/M_ViewArms": (1.0, 120.0),
    "/Game/MetaHumans/Materials/M_FaceSkin": (0.10, 0.0),
    "/Game/MetaHumans/Materials/M_FaceCloth": (1.0, 0.0),
    "/Game/MetaHumans/Materials/M_FaceFringe": (1.0, 0.0),
    "/Game/MetaHumans/Materials/M_FaceHair": (0.6, 0.0),
}
# What the wind takes hold of, and how loose it is there (V the vertices' colour, E and UV their coordinates: Tools
# /import_faces.py's cloth()): the shemagh's border toward its edge, and its fringe toward the tips.
LOOSE = {
    "/Game/MetaHumans/Materials/M_FaceCloth": "V.g > 0.5 ? saturate(1.0 - E.y) : 0.0",
    "/Game/MetaHumans/Materials/M_FaceFringe": "1.0 + 1.2 * saturate(UV.y)",
}
# What of the soldier's kit is no cloth.
OWN = {"Helmet": 0.35, "Boots": 0.30, "Eye": 0.0, "Head": 0.10, "Glus": 0.0, "Pouches": 0.85, "Plate": 0.85}


def say(text):
    unreal.log_warning("[people] " + text)


def onto(m, drinks, lift):
    """Between the colour and the roughness of `m` and its outputs. (To be compiled and saved by whoever calls.)"""
    colour, rough = (MEL.get_material_property_input_node(m, q) for q in (P.MP_BASE_COLOR, P.MP_ROUGHNESS))
    if not colour or not rough:
        unreal.log_error("[people] %s has no colour or no roughness to weather" % m.get_name())
        return False
    if str(colour.get_editor_property("desc")) == MARK:
        return False
    sky = "/Game/Fx/MPC_Weather"
    if not EAL.does_asset_exist(sky):
        say("no %s: %s stays dry (run import_fx.py first)" % (sky, m.get_name()))
        return False
    of = [MEL.get_material_property_input_node_output_name(m, q) for q in (P.MP_BASE_COLOR, P.MP_ROUGHNESS)]
    at = [500]

    def node(cls, **props):
        at[0] += 110
        n = MEL.create_material_expression(m, getattr(unreal, "MaterialExpression" + cls), 300, at[0])
        for k, v in props.items():
            n.set_editor_property(k, v)
        return n

    def code(text, pins, **props):
        ins = []
        for name in pins:
            i = unreal.CustomInput()
            i.set_editor_property("input_name", name)
            ins.append(i)
        c = node("Custom", code=text, output_type=unreal.CustomMaterialOutputType.CMOT_FLOAT3, inputs=ins, include_file_paths=["/Project/WowPeople.ush"], **props)
        for name, (n, out) in pins.items():
            if not MEL.connect_material_expressions(n, out, c, name):
                unreal.log_error("[people] cannot join %s to %s in %s" % (out, name, m.get_name()))
        return c

    def air(name):
        return node("CollectionParameter", collection=EAL.load_asset(sky), parameter_name=name), ""
    rest = node("VertexInterpolator")
    MEL.connect_material_expressions(node("PreSkinnedPosition"), "", rest, "")
    pins = {"Colour": (colour, of[0]), "Rough": (rough, of[1]), "Rest": (rest, ""), "N": (node("PixelNormalWS"), ""),
            "Drinks": (node("ScalarParameter", parameter_name="Drinks", default_value=drinks), ""), "Lift": (node("Constant", r=lift), "")}
    for name in ("Wet", "Rain", "Dust", "Laid"):
        pins[name] = air(name)
    dull = unreal.CustomOutput()
    dull.set_editor_property("output_name", "Dull")
    dull.set_editor_property("output_type", unreal.CustomMaterialOutputType.CMOT_FLOAT1)
    c = code("""
float4 Is = WowPeopleOut(Colour.rgb, Rough, Rest + float3(0, 0, Lift), normalize(N).z, Drinks, Wet, Rain, Dust, Laid);
Dull = Is.w;
return Is.rgb;""", pins, desc=MARK, additional_outputs=[dull])
    MEL.connect_material_property(c, "return", P.MP_BASE_COLOR)
    MEL.connect_material_property(c, "Dull", P.MP_ROUGHNESS)
    loose = LOOSE.get(m.get_path_name().split(".")[0])
    if loose:
        blown = code("return WowPeopleEdge(normalize(N), Place, %s, Wind, Wet, T);" % loose, {
            "N": (node("VertexNormalWS"), ""), "Place": (node("PreSkinnedPosition"), ""), "V": (node("VertexColor"), ""),
            "UV": (node("TextureCoordinate"), ""), "E": (node("TextureCoordinate", coordinate_index=1), ""), "Wind": air("Wind"), "Wet": air("Wet"), "T": (node("Time"), "")})
        MEL.connect_material_property(blown, "", P.MP_WORLD_POSITION_OFFSET)
    return True


def given(m):
    """For an importer: weathers the master it has just made, if it is one of those above."""
    path = m.get_path_name().split(".")[0]
    if path in MASTERS:
        onto(m, *MASTERS[path])


def kit(folder="/Game/Soldier/Materials"):
    """Each thing of the soldier's kit by what it is made of."""
    for path in EAL.list_assets(folder, False):
        name = path.split(".")[-1]
        if not name.startswith("MI_Mark_"):
            continue
        for word, drinks in OWN.items():
            if word in name:
                mi = EAL.load_asset(path)
                MEL.set_material_instance_scalar_parameter_value(mi, "Drinks", drinks)
                MEL.update_material_instance(mi)
                EAL.save_loaded_asset(mi)
                break


def main():
    for path, (drinks, lift) in MASTERS.items():
        if not EAL.does_asset_exist(path):
            say("no %s here" % path)
            continue
        m = EAL.load_asset(path)
        if onto(m, drinks, lift):
            for e in MEL.recompile_material(m) or []:
                unreal.log_error("[people] %s: %s" % (path, e))
            EAL.save_loaded_asset(m)
            say("%s takes the weather" % path)
    kit()


if __name__ == "__main__":
    main()
