"""A district's night: its street lamps and door lanterns lit (AWowStreetLights), and a sky with the
moon, the stars and the Milky Way in it. Called by import_city.py, or by itself on a level already made:
    UnrealEditor-Cmd WorldOfWarriors.uproject -run=pythonscript -script="Tools/import_night.py riyadh" -AllowCommandletRendering
The lamps stand where the Godot map put them (city.json's instances of the two lamp meshes)."""

import json
import os
import struct
import sys

import unreal

HERE = os.path.dirname(os.path.abspath(__file__))
REPO = os.path.dirname(os.path.dirname(HERE))
sys.path.insert(0, HERE)
import city_materials as cm  # noqa: E402
import relief  # noqa: E402

EAL = unreal.EditorAssetLibrary
MEL = unreal.MaterialEditingLibrary
P = unreal.MaterialProperty
FOLDER = "Night"
STRIDE = 20      # an instance in city.bin: a basis, a place, a colour, its own numbers


def say(text):
    unreal.log_warning("[night] " + text)


def lamps(name):
    """The two lamp meshes' places: ([street lamps' heads], [lanterns' glass]), in the rules' metres.
    (Known by their material, the lamps' two-pixel picture, and their height.)"""
    export = os.path.join(REPO, "unreal", "Import", "Cities", name)
    with open(os.path.join(export, "city.json"), encoding="utf-8") as f:
        city = json.load(f)
    if city.get("modern"):
        return [tuple(p) for p in city["lamps"]], [tuple(p) for p in city["indoor_lamps"]]
    lit = {i for i, m in enumerate(city["materials"]) if cm.is_lamp(m)}
    street, doors = [], []
    with open(os.path.join(export, "city.bin"), "rb") as f:
        for i in city["instances"]:
            m = next(x for x in city["meshes"] if x["name"] == i["mesh"])
            s = m["sections"][0]
            if len(m["sections"]) != 1 or s["material"] not in lit:
                continue
            f.seek(s["at"])
            v = struct.unpack("<%df" % (3 * s["vertices"]), f.read(12 * s["vertices"]))
            tall = max(v[1::3]) - min(v[1::3])
            # Out along the lamp's own -z: the arm's head (city_map.gd _lamp_mesh), and the lantern's
            # light a little before its glass, off the wall (night_light.gd lantern_mesh).
            out, up, to = (1.35, 5.62, street) if tall > 3.0 else (0.75, -0.05, doors)
            if relief.land(name):
                # (On a slope they stand where the level has them.)
                mesh = EAL.load_asset("/Game/Cities/%s/Meshes/%s" % (name, m["name"]))
                for t in unreal.WowCityLibrary.instances_of(mesh, False) if mesh else []:
                    p = t.transform_location(unreal.Vector(out * 100.0, 0.0, up * 100.0))
                    to.append((p.y / 100.0, p.z / 100.0, -p.x / 100.0))
                continue
            f.seek(i["at"])
            row = struct.iter_unpack("<%df" % STRIDE, f.read(4 * STRIDE * i["count"]))
            for t in row:
                to.append((t[9] - out * t[6], t[10] + up, t[11] - out * t[8]))
    return street, doors


def sky():
    """M_CitySky: seen on a dome the engine takes for the sky (it lights the shade too)."""
    path = cm.MASTERS + "/M_CitySky"
    m = EAL.load_asset(path) if EAL.does_asset_exist(path) else cm.TOOLS.create_asset("M_CitySky", cm.MASTERS, unreal.Material, unreal.MaterialFactoryNew())
    MEL.delete_all_material_expressions(m)
    for k, v in dict(shading_model=unreal.MaterialShadingModel.MSM_UNLIT, is_sky=True, two_sided=True).items():
        m.set_editor_property(k, v)
    c = MEL.create_material_expression(m, unreal.MaterialExpressionCustom, -300, 0)
    c.set_editor_property("output_type", cm.F3)
    c.set_editor_property("description", "Sky")
    c.set_editor_property("include_file_paths", ["/Project/WowCity.ush"])
    c.set_editor_property("code", "float3 D = -normalize(View);\nfloat Pixel = max(length(ddx(D)), length(ddy(D)));\nreturn WowSky(D, Air, Disc, Light, Night, Pixel);")
    names = [("View", unreal.MaterialExpressionCameraVectorWS), ("Air", unreal.MaterialExpressionSkyAtmosphereViewLuminance), ("Disc", unreal.MaterialExpressionSkyAtmosphereLightDiskLuminance),
             ("Light", unreal.MaterialExpressionSkyAtmosphereLightDirection), ("Night", unreal.MaterialExpressionCollectionParameter)]
    ins = []
    for n, _ in names:
        i = unreal.CustomInput()
        i.set_editor_property("input_name", n)
        ins.append(i)
    c.set_editor_property("inputs", ins)
    for k, (n, cls) in enumerate(names):
        e = MEL.create_material_expression(m, cls, -800, k * 120)
        if n == "Night":
            e.set_editor_property("collection", cm.night())
            e.set_editor_property("parameter_name", "Night")
        if not MEL.connect_material_expressions(e, "", c, n):
            unreal.log_error("[night] the sky's %s not connected" % n)
    MEL.connect_material_property(c, "", P.MP_EMISSIVE_COLOR)
    for e in MEL.recompile_material(m) or []:
        unreal.log_error("[night] the sky: %s" % e)
    EAL.save_loaded_asset(m)
    return m


def main(name):
    """In the open level."""
    actors = unreal.get_editor_subsystem(unreal.EditorActorSubsystem)
    actors.destroy_actors([a for a in actors.get_all_level_actors() if str(a.get_folder_path()).split("/")[0] == FOLDER])

    street, doors = lamps(name)
    a = actors.spawn_actor_from_class(unreal.WowStreetLights, unreal.Vector())
    a.set_actor_label("StreetLights")
    a.set_folder_path(FOLDER)
    place = lambda p: unreal.Vector(-p[2] * 100.0, p[0] * 100.0, p[1] * 100.0)   # noqa: E731 (WowConvert.h)
    a.set_editor_property("lamps", [place(p) for p in street])
    a.set_editor_property("lanterns", [place(p) for p in doors])
    with open(os.path.join(REPO, "unreal", "Import", "Cities", name, "city.json"), encoding="utf-8") as f:
        a.set_editor_property("modern", bool(json.load(f).get("modern")))

    dome = actors.spawn_actor_from_class(unreal.StaticMeshActor, unreal.Vector())
    dome.set_actor_label("Sky")
    dome.set_folder_path(FOLDER)
    c = dome.static_mesh_component
    ball = unreal.load_asset("/Engine/EngineSky/SM_SkySphere")
    c.set_static_mesh(ball)
    c.set_material(0, sky())
    c.set_collision_enabled(unreal.CollisionEnabled.NO_COLLISION)
    for k, v in dict(cast_shadow=False, affect_distance_field_lighting=False, affect_dynamic_indirect_lighting=False, can_ever_affect_navigation=False).items():
        try:
            c.set_editor_property(k, v)
        except Exception as e:  # noqa: BLE001
            say("not set: %s (%s)" % (k, str(e)[:80]))
    # (Past the last hills and the sea.)
    size = 4.0e6 / ball.get_bounds().sphere_radius
    dome.set_actor_scale3d(unreal.Vector(size, size, size))

    for v in actors.get_all_level_actors():
        if isinstance(v, unreal.PostProcessVolume):
            s = v.get_editor_property("settings")
            # The eye opens to the night (moonlight is some five stops under the sun), but not all the
            # way: a night still looks like one (UWowFxSubsystem lowers it a little more).
            for k, val in dict(auto_exposure_min_brightness=-3.0, auto_exposure_max_brightness=3.0).items():
                s.set_editor_property("override_" + k, True)
                s.set_editor_property(k, val)
            v.set_editor_property("settings", s)
    say("%d street lamps, %d lanterns, the sky" % (len(street), len(doors)))


if __name__ == "__main__":
    which = sys.argv[1] if len(sys.argv) > 1 else "riyadh"
    levels = unreal.get_editor_subsystem(unreal.LevelEditorSubsystem)
    levels.load_level("/Game/Maps/" + "".join(w.capitalize() for w in which.split("_")))
    cm.lamp_looks(which, REPO)
    main(which)
    levels.save_current_level()
    say("saved")
