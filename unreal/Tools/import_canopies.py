"""Sets the ceilings (Tools/streets/canopy.py) under a district's roofs that stand open over a lane, and lights their bulbs.
Run in the editor, after import_streets.py kit canopies, and again after import_streets.py <city> (that lays the bulbs anew):

    import_canopies.py baghdad [...]"""

import json
import os
import sys

import unreal

HERE = os.path.dirname(os.path.abspath(__file__))
for folder in (HERE, os.path.join(HERE, "streets")):
    if folder not in sys.path:
        sys.path.insert(0, folder)

import canopy  # noqa: E402
import relief  # noqa: E402
from import_streets import LIB, MESHES, place_at  # noqa: E402

EAL = unreal.EditorAssetLibrary
FOLDER = "Canopies"


def say(text):
    unreal.log_warning("[streets] canopies: " + text)


def light(actors, new):
    """The bulbs, among those the streets' life lights where the eye is near."""
    life = next((a for a in actors.get_all_level_actors() if isinstance(a, unreal.WowStreetLife)), None)
    if not life:
        return unreal.log_error("[streets] canopies: no street life")
    near = lambda p: any((p.x - n.x) ** 2 + (p.y - n.y) ** 2 < 40.0 ** 2 for n in new)  # noqa: E731
    kept = [(p, c) for p, c in zip(life.get_editor_property("bulbs"), life.get_editor_property("bulb_looks")) if not near(p)]
    life.set_editor_property("bulbs", [p for p, _ in kept] + new)
    life.set_editor_property("bulb_looks", [c for _, c in kept] + [unreal.LinearColor(0.86, 0.93, 1.0, 0.0)] * len(new))


def main(name):
    import import_city as ic
    mine = canopy.roofs(name)
    if not mine or name in relief.table():
        return say("%s: none%s" % (name, " set (on hills)" if mine else ""))
    with open(os.path.join(HERE, "..", "Import", "Streets", "streets.json"), encoding="utf-8") as f:
        hung = {m["name"]: m["bulbs"] for m in json.load(f)["meshes"]}
    unreal.get_editor_subsystem(unreal.LevelEditorSubsystem).load_level(ic.level_of(name))
    actors = unreal.get_editor_subsystem(unreal.EditorActorSubsystem)
    actors.destroy_actors([a for a in actors.get_all_level_actors() if str(a.get_folder_path()).split("/")[0] == FOLDER])
    bulbs, set_down = [], 0
    for shape, (x, z), _, _ in mine:
        mesh = EAL.load_asset("%s/%s" % (MESHES, shape))
        if not mesh:
            unreal.log_error("[streets] canopies: no shape %s: run import_streets.py kit canopies" % shape)
            continue
        LIB.place(mesh, [unreal.Transform(place_at(x, 0.0, z), unreal.Rotator(), unreal.Vector(1, 1, 1))], [], {}, "Canopies", FOLDER, 0.0, False, True)
        bulbs += [place_at(x + b[0], b[1], z + b[2]) for b in hung[shape]]
        set_down += 1
    light(actors, bulbs)
    unreal.get_editor_subsystem(unreal.LevelEditorSubsystem).save_current_level()
    say("%s: %d ceilings set under the open roofs, %d bulbs" % (name, set_down, len(bulbs)))


if __name__ == "__main__":
    for district in sys.argv[1:]:
        main(district)
