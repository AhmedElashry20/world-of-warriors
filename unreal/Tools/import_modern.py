"""The cars of a modern district, standing where Tools/modern/build.py put them, and those that drive by past the match's
ground. They are the street kit's own (import_streets.py kit), so they burn and burst as everywhere. After
import_city.py (which calls it for these districts), or by itself on a level already made; safe to run again:
    UnrealEditor-Cmd WorldOfWarriors.uproject -run=pythonscript -script="Tools/import_modern.py dubai_downtown" -AllowCommandletRendering"""

import json
import os
import sys

import unreal

HERE = os.path.dirname(os.path.abspath(__file__))
REPO = os.path.dirname(os.path.dirname(HERE))
for p in (HERE, os.path.join(HERE, "streets")):
    if p not in sys.path:
        sys.path.insert(0, p)
import import_streets as streets  # noqa: E402

EAL = unreal.EditorAssetLibrary


def say(text):
    unreal.log_warning("[city] " + text)


def main(name):
    """In the open level."""
    with open(os.path.join(REPO, "unreal", "Import", "Cities", name, "city.json"), encoding="utf-8") as f:
        city = json.load(f)
    actors = streets.level_actors()
    actors.destroy_actors([a for a in actors.get_all_level_actors() if str(a.get_folder_path()).split("/")[0] == streets.FOLDER])
    things = {}
    for kind, x, z, turn, paint in city["cars"]:
        at, paints = things.setdefault(kind, ([], []))
        at.append(unreal.Transform(streets.place_at(x, 0.0, z), unreal.Rotator(0.0, 0.0, -turn), unreal.Vector(1, 1, 1)))
        paints.append(unreal.LinearColor(*paint, 1.0))
    for kind, (at, paints) in things.items():
        mesh = EAL.load_asset("%s/%s" % (streets.MESHES, kind))
        if not mesh:
            unreal.log_error("[city] no car %s: run import_streets.py kit" % kind)
            continue
        streets.LIB.place(mesh, at, paints, {}, "Streets", streets.FOLDER, 0.0, True, False)
    life = actors.spawn_actor_from_class(unreal.WowStreetLife, unreal.Vector())
    life.set_actor_label("StreetLife")
    life.set_folder_path(streets.FOLDER)
    kinds = []
    for kind, paints in (("sedan", ((0.93, 0.93, 0.92), (0.05, 0.05, 0.06), (0.6, 0.61, 0.62))), ("taxi_gulf", ((0.86, 0.80, 0.68),)), ("pickup", ((0.93, 0.93, 0.92),)), ("minibus", ((0.93, 0.92, 0.90),))):
        c = unreal.WowStreetCar()
        c.set_editor_property("parts", [EAL.load_asset("%s/%s" % (streets.MESHES, kind))])
        c.set_editor_property("paints", [unreal.LinearColor(*p, 1.0) for p in paints])
        kinds.append(c)
    roads = []
    for line in city["drives"]:
        r = unreal.WowStreetRoad()
        r.set_editor_property("line", [streets.place_at(x, 0.05, z) for x, z in line])
        roads.append(r)
    life.set_editor_property("roads", roads)
    life.set_editor_property("cars", kinds)
    say("%d cars, %d roads they pass on" % (len(city["cars"]), len(roads)))
    trains(actors, name, city.get("trains", []))


def carriages(name, wanted):
    """The trains' own shapes. (The district's importer brings in only what it sets down somewhere, and these it does not.)
    Cut out of city.bin into a small file of their own, as WowLookLibrary reads them."""
    export = os.path.join(REPO, "unreal", "Import", "Cities", name)
    with open(os.path.join(export, "city.json"), encoding="utf-8") as f:
        city = json.load(f)
    kept, out = [], bytearray()
    with open(os.path.join(export, "city.bin"), "rb") as f:
        for m in city["meshes"]:
            if m["name"] in wanted:
                sections = []
                for s in m["sections"]:
                    f.seek(s["at"])
                    # (Places, normals, two pairs of numbers, a colour for each corner; then the corners' order.)
                    sections.append(dict(s, at=len(out)))
                    out += f.read(s["vertices"] * (12 + 12 + 8 + 8 + 4) + s["indices"] * 4)
                kept.append(dict(m, sections=sections))
    path = os.path.join(export, "trains")
    with open(path + ".bin", "wb") as f:
        f.write(out)
    with open(path + ".json", "w", encoding="utf-8") as f:
        json.dump(dict(meshes=kept), f)
    look = EAL.load_asset("/Game/Cities/%s/Materials/MI_02_modern_thing" % name)
    if not look or len(kept) != len(wanted):
        unreal.log_error("[city] the carriages of %s: %d shapes of %d, %s" % (name, len(kept), len(wanted), "their material" if look else "no material"))
    unreal.WowLookLibrary.make_meshes(path, "/Game/Cities/%s/Meshes" % name, [look] * len(city["materials"]), False)


def trains(actors, name, lines):
    """What runs on the raised lines (World/WowTrains)."""
    if not lines:
        return
    folder = "/Game/Cities/%s/Meshes/Prop_" % name
    carriages(name, sorted({"Prop_" + one[which] for one in lines for which in ("end", "mid")}))
    told = []
    for one in lines:
        t = unreal.WowTrainLine()
        t.set_editor_property("line", [streets.place_at(x, one["rail"], z) for x, z in one["line"]])
        t.set_editor_property("ring", one["ring"])
        t.set_editor_property("stops", [v * 100.0 for v in one["stops"]])
        t.set_editor_property("speed", one["speed"] * 100.0)
        t.set_editor_property("every", one["every"])
        t.set_editor_property("carriages", one["count"])
        t.set_editor_property("carriage_long", one["long"] * 100.0)
        for key, which in (("end", "end"), ("middle", "mid")):
            mesh = EAL.load_asset(folder + one[which])
            if not mesh:
                unreal.log_error("[city] no carriage %s%s" % (folder, one[which]))
            t.set_editor_property(key, mesh)
        told.append(t)
    run = actors.spawn_actor_from_class(unreal.WowTrains, unreal.Vector())
    run.set_actor_label("Trains")
    run.set_folder_path(streets.FOLDER)
    run.set_editor_property("lines", told)
    sound = EAL.load_asset("/Game/Fx/Sounds/train") if EAL.does_asset_exist("/Game/Fx/Sounds/train") else None
    run.set_editor_property("rolling", sound)
    say("%d lines of trains%s" % (len(told), "" if sound else ", without their sound"))


if __name__ == "__main__":
    import import_city
    which = sys.argv[1] if len(sys.argv) > 1 else "dubai_downtown"
    levels = unreal.get_editor_subsystem(unreal.LevelEditorSubsystem)
    levels.load_level(import_city.level_of(which))
    main(which)
    levels.save_current_level()
    say("saved")
