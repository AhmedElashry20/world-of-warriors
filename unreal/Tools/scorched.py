"""Fire on what a soldier wears (Shaders/WowScorch.ush): soot and a glow at its edge, by two numbers of his own (the mesh's
custom primitive data 6 and 7, set by World/WowStreetHarm.cpp). Put between the wardrobe's colours (Tools/dyed.py) and the
weather (Tools/weathered.py), on the masters already made; safe to run again:
    UnrealEditor-Cmd WorldOfWarriors.uproject -run=pythonscript -script="<path>/Tools/scorched.py" -AllowCommandletRendering"""

import unreal

EAL = unreal.EditorAssetLibrary
MEL = unreal.MaterialEditingLibrary
P = unreal.MaterialProperty
MARK = "Scorch"
BLACK, HOT = 6, 7
# A master, and how far its own zero is over the ground (the sleeves of the player's own view have no feet).
MASTERS = {"/Game/Soldier/Materials/M_Soldier": 0.0, "/Game/Weapons/Materials/M_ViewArms": 60.0,
           "/Game/MetaHumans/Materials/M_FaceCloth": 0.0, "/Game/MetaHumans/Materials/M_FaceFringe": 0.0}


def say(text):
    unreal.log_warning("[people] " + text)


def onto(m, lift):
    last = MEL.get_material_property_input_node(m, P.MP_BASE_COLOR)
    if not last:
        unreal.log_error("[people] %s has no colour to scorch" % m.get_name())
        return False
    weather = last if str(last.get_editor_property("desc")) == "Weather" else None
    own = MEL.get_inputs_for_material_expression(m, weather)[0] if weather else last
    if not own or str(own.get_editor_property("desc")) == MARK:
        return False
    out = MEL.get_input_node_output_name_for_material_expression(weather, own) if weather else MEL.get_material_property_input_node_output_name(m, P.MP_BASE_COLOR)
    at = [1900]

    def node(cls, **props):
        at[0] += 110
        n = MEL.create_material_expression(m, getattr(unreal, "MaterialExpression" + cls), 100, at[0])
        for k, v in props.items():
            n.set_editor_property(k, v)
        return n

    def his(name, index):
        return node("ScalarParameter", parameter_name=name, default_value=0.0, use_custom_primitive_data=True, primitive_data_index=index)

    rest = node("VertexInterpolator")
    MEL.connect_material_expressions(node("PreSkinnedPosition"), "", rest, "")
    pins = {"Own": (own, out), "Rest": (rest, ""), "Black": (his("Scorched", BLACK), ""), "Hot": (his("Alight", HOT), ""), "T": (node("Time"), "")}
    ins = []
    for name in pins:
        i = unreal.CustomInput()
        i.set_editor_property("input_name", name)
        ins.append(i)
    glow = unreal.CustomOutput()
    glow.set_editor_property("output_name", "Glow")
    glow.set_editor_property("output_type", unreal.CustomMaterialOutputType.CMOT_FLOAT3)
    c = node("Custom", code="return WowScorched(Own.rgb, Rest + float3(0, 0, %.1f), Black, Hot, T, Glow);" % lift, output_type=unreal.CustomMaterialOutputType.CMOT_FLOAT3,
             inputs=ins, include_file_paths=["/Project/WowScorch.ush"], desc=MARK, additional_outputs=[glow])
    for name, (n, pin) in pins.items():
        if not MEL.connect_material_expressions(n, pin, c, name):
            unreal.log_error("[people] cannot join %s in %s" % (name, m.get_name()))
    if weather:
        MEL.connect_material_expressions(c, "return", weather, "Colour")
    else:
        MEL.connect_material_property(c, "return", P.MP_BASE_COLOR)
    lit = MEL.get_material_property_input_node(m, P.MP_EMISSIVE_COLOR)
    if lit:
        both = node("Add")
        MEL.connect_material_expressions(lit, MEL.get_material_property_input_node_output_name(m, P.MP_EMISSIVE_COLOR), both, "A")
        MEL.connect_material_expressions(c, "Glow", both, "B")
        MEL.connect_material_property(both, "", P.MP_EMISSIVE_COLOR)
    else:
        MEL.connect_material_property(c, "Glow", P.MP_EMISSIVE_COLOR)
    return True


def given(m):
    """For an importer: scorches the master it has just made, if it is one of those above."""
    path = m.get_path_name().split(".")[0]
    if path in MASTERS:
        onto(m, MASTERS[path])


def main():
    for path, lift in MASTERS.items():
        if not EAL.does_asset_exist(path):
            say("no %s here" % path)
            continue
        m = EAL.load_asset(path)
        if onto(m, lift):
            for e in MEL.recompile_material(m) or []:
                unreal.log_error("[people] %s: %s" % (path, e))
            EAL.save_loaded_asset(m)
            say("%s can burn" % path)
        else:
            say("%s left as it is" % path)


if __name__ == "__main__":
    main()
