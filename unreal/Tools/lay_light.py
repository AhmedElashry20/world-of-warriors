"""Gives the districts' walls, roofs and ground their place in the bounced light (Lumen): unseen plates over all that is flat
(Source/WorldOfWarriorsEditor/WowLightLibrary.h), each the colour of what it lies on. A piece of a district is 48 m of streets in
one mesh: the engine sees a mesh by thirty-two cards at most, so most of its walls gave no light back, and those made a second
time had no distance field either, so that the sky shone through them. A hill gets one every few metres.
Run in the editor, after anything that changes a district's walls (import_city.py, import_fronts.py, import_mosques.py):

    lay_light.py beirut [...]          (safe to run again: the plates are laid anew)
    lay_light.py look beirut [...]     says what the light knows of each kind of mesh, and changes nothing"""

import collections
import json
import os
import re
import sys

import unreal

HERE = os.path.dirname(os.path.abspath(__file__))
if HERE not in sys.path:
    sys.path.insert(0, HERE)

import city_looks  # noqa: E402
import relief  # noqa: E402

EAL = unreal.EditorAssetLibrary
SHARED = "/Game/Cities/Shared"
# What is large. (Glass, signs, wires and wares do without.) What of it is not flat, in a district on hills (`terrain` anywhere).
LARGE = ("building", "ground", "terrain", "front_", "tiled_roof", "roof_skin", "baghdadi_floor", "maghrebi_seafront", "corniche")
HILLS = ("ground", "terrain")
# The smallest piece that gets a plate where the soldiers walk (square metres; ten times that beyond FURTHER metres round it).
LEAST, FURTHER = 1.2, 40.0
# The ground's own colours by what it is a picture of (linear); its dust and dirt are in them.
LAID = {"asphalt": (0.10, 0.095, 0.088), "cobblestone": (0.24, 0.21, 0.165), "Paving": (0.27, 0.24, 0.19), "paving": (0.27, 0.24, 0.19), "sand": (0.42, 0.33, 0.215),
        "concrete": (0.30, 0.285, 0.255), "dirt": (0.17, 0.15, 0.085), "mud": (0.30, 0.215, 0.135)}
# Soot, dust and what is in shade of its own grain: a wall sends back less than its fresh paint.
WORN = 0.82


def say(text):
    unreal.log_warning("[streets] light: " + text)


def kind_of(material):
    return re.sub(r"^(MI_|M_)(\d+_)?", "", material)


def plate():
    """The plate and what it is made of: nothing but its own colour."""
    look, mesh = "%s/M_LightPlate" % SHARED, "%s/light_plate" % SHARED
    if EAL.does_asset_exist(look) and EAL.does_asset_exist(mesh):
        return EAL.load_asset(mesh)
    MEL = unreal.MaterialEditingLibrary
    m = EAL.load_asset(look) or unreal.AssetToolsHelpers.get_asset_tools().create_asset("M_LightPlate", SHARED, unreal.Material, unreal.MaterialFactoryNew())
    MEL.delete_all_material_expressions(m)
    m.set_editor_property("used_with_instanced_static_meshes", True)
    m.set_editor_property("used_with_nanite", True)
    colour = MEL.create_material_expression(m, unreal.MaterialExpressionPerInstanceCustomData3Vector, -400, 0)
    colour.set_editor_property("data_index", 0)
    colour.set_editor_property("const_default_value", unreal.LinearColor(0.35, 0.3, 0.22, 1))
    MEL.connect_material_property(colour, "", unreal.MaterialProperty.MP_BASE_COLOR)
    for value, prop in ((1.0, unreal.MaterialProperty.MP_ROUGHNESS), (0.0, unreal.MaterialProperty.MP_SPECULAR)):
        one = MEL.create_material_expression(m, unreal.MaterialExpressionConstant, -400, 200)
        one.set_editor_property("r", value)
        MEL.connect_material_property(one, "", prop)
    MEL.recompile_material(m)
    EAL.save_loaded_asset(m)
    return unreal.WowLightLibrary.make_plate(mesh, m)


def middle(colours):
    whole = float(sum(k for k, _ in colours))
    return [sum(k * city_looks.linear(c)[i] for k, c in colours) / whole for i in range(3)]


def colours(town, spec):
    """What one of the district's surfaces sends back from its walls, and from what of it looks up."""
    if spec and spec["kind"] == "terrain":
        return LAID["dirt"], LAID["sand"]
    if spec and spec["kind"] == "ground":
        name = str(spec["textures"].get("albedo_tex", ""))
        c = next((v for k, v in LAID.items() if k in name), (0.24, 0.21, 0.165))
        return c, c
    kind = city_looks.role(spec) if spec and spec["kind"] == "building" else None
    row = city_looks.row(town, kind)
    wall = [city_looks.linear(row["stone"][0])] if kind == "stone" else [middle(row["paint"])]
    share = dict(zip(("stone", "brick"), row["share"]))
    if kind != "stone":
        rest = max(0.0, 1.0 - share["stone"] - share["brick"])
        parts = ((share["stone"], city_looks.linear(row["stone"][0])), (share["brick"], city_looks.linear(row["brick"][0])), (rest, wall[0]))
        wall = [[sum(k * c[i] for k, c in parts) for i in range(3)]]
    return [c * WORN for c in wall[0]], [c * WORN for c in city_looks.linear(row["roof"][0])]


def main(names, only_look):
    import import_city as ic
    levels = unreal.get_editor_subsystem(unreal.LevelEditorSubsystem)
    for name in names:
        levels.load_level(ic.level_of(name))
        rows = [r.split(",") for r in unreal.WowCityLibrary.fields_of()]
        if only_look:
            kinds = collections.defaultdict(lambda: [0, 0, 0, ""])
            for path, material, triangles, bricks, asked, *_ in rows:
                k = kinds[kind_of(material)]
                k[0] += 1
                if int(bricks) <= 0 and asked == "1":
                    k[1], k[2], k[3] = k[1] + 1, k[2] + int(triangles), path.split(".")[-1]
            for k, (many, without, triangles, one) in sorted(kinds.items(), key=lambda q: -q[1][1]):
                if without:
                    say("%s %s: %d of %d meshes without a field (%d triangles, such as %s)" % (name, k, without, many, triangles, one))
            continue
        with open(os.path.join(HERE, "..", "Import", "Cities", name, "city.json"), encoding="utf-8") as f:
            city = json.load(f)
        hills = name in relief.table()
        of, looks, uneven = [], [], []
        for path in [r[0] for r in rows if kind_of(r[1]).startswith(LARGE)]:
            for s in unreal.load_asset(path).static_materials:
                m = s.material_interface
                if m and m not in of and kind_of(m.get_name()).startswith(LARGE):
                    which = re.match(r"MI_(\d+)_", m.get_name())
                    spec = city["materials"][int(which.group(1))] if which and int(which.group(1)) < len(city["materials"]) else None
                    of.append(m)
                    looks.append(colours(name, spec))
                    uneven.append(kind_of(m.get_name()) == "terrain" or (hills and kind_of(m.get_name()) in HILLS))
        play = city["play"]
        # (The rules' metres: x is Unreal's y, z the other way of its x.)
        mid = unreal.Vector(-play["centre"][1] * 100.0, play["centre"][0] * 100.0, 0.0)
        half = unreal.Vector((play["half"][1] + FURTHER) * 100.0, (play["half"][0] + FURTHER) * 100.0, 0.0)
        paint = lambda k: [unreal.LinearColor(*look[k], 1.0) for look in looks]  # noqa: E731
        said = unreal.WowLightLibrary.lay_plates(plate(), of, paint(0), paint(1), uneven, mid, half, LEAST)
        say("%s: %d surfaces, %s" % (name, len(of), said))


if __name__ == "__main__":
    args = sys.argv[1:]
    main([a for a in args if a != "look"], "look" in args)
