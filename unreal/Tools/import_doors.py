"""The doors of the cities' open houses. The export has every leaf among the fixed walls, shut; here they are taken
out of the level's walls and hung on an actor of their own (AWowDoors), which opens and shuts them, and the ground one
walks on is laid out again, through the doorways:
    UnrealEditor-Cmd WorldOfWarriors.uproject -run=pythonscript -script="<whole path>/Tools/import_doors.py Cairo Beirut ..."
import_city.py does the same for a city made anew. Run import_people.py for the level after it: its people run into the
houses whose doors these are."""

import os
import sys

import unreal

HERE = os.path.dirname(os.path.abspath(__file__))
if HERE not in sys.path:
    sys.path.insert(0, HERE)

# A leaf: thick, wide, high (cm); how far it turns to stand open; whether it stands open when a round begins.
LEAF = {"": ((7.0, 112.0, 224.0), 100.0, False), "Town": ((7.0, 107.0, 224.0), -80.0, True)}

DOORWAY = (120.0, 230.0)    # how wide and high the hole in the wall is (cm)
LANTERN = -112.0            # a room's light: just under its lantern, from the ceiling it hangs by (Tools/streets/home.py lamp)
FAN = -76.0           # ... and the globe under a ceiling fan


def say(text):
    unreal.log_warning("[city] " + text)


def hang(level):
    """The open level's doors, hung (those hung before stay). True if there were any to hang."""
    size, turn, at_first = LEAF.get(level, LEAF[""])
    leaf = unreal.Vector(*size)
    if not unreal.WowCityLibrary.boxes_of(leaf, False):
        return False
    actors = unreal.get_editor_subsystem(unreal.EditorActorSubsystem)
    # (A city made anew has all its leaves in its walls again.)
    actors.destroy_actors([a for a in actors.get_all_level_actors() if isinstance(a, unreal.WowDoors)])
    doors = actors.spawn_actor_from_class(unreal.WowDoors, unreal.Vector(), unreal.Rotator())
    doors.set_actor_label("Doors")
    doors.set_folder_path("Cities/" + level)
    say("%s: %s" % (level, unreal.WowCityLibrary.hang_doors(doors, leaf, turn, at_first)))
    cut(level, doors)
    unreal.WowCityLibrary.link_doorways(doors)
    return True


def cut(level, doors):
    """Where a shop's glass (or the goods hung before it) goes right across a doorway, it is cut out: one saw the painted shop in it, not the room."""
    across = [unreal.load_asset("/Game/Cities/Materials/" + m) for m in ("M_CityOpenings", "M_CityWares")]
    n = unreal.WowCityLibrary.cut_doorways(doors, across, DOORWAY[0], DOORWAY[1])
    say("%s: %d pieces of glass cut open at the doorways" % (level, n))


def light(level):
    """The rooms' lanterns (Tools/import_rooms.py) told to the actor that lights the city's lamps."""
    actors = unreal.get_editor_subsystem(unreal.EditorActorSubsystem)
    lamps = next((a for a in actors.get_all_level_actors() if isinstance(a, unreal.WowStreetLights)), None)
    if not lamps:
        return
    places = []
    for shape, below in (("home_lamp_0", LANTERN), ("home_lamp_1", LANTERN), ("home_lamp_2", LANTERN), ("home_fan", FAN)):
        mesh = unreal.load_asset("/Game/Streets/Rooms/" + shape)
        for t in unreal.WowCityLibrary.instances_of(mesh, False) if mesh else []:
            places.append(t.transform_location(unreal.Vector(0, 0, below)))
    lamps.set_editor_property("rooms", places)
    # (A light under its own lantern would throw it on the ceiling, many times as large.)
    for a in actors.get_all_level_actors():
        for c in a.get_components_by_class(unreal.InstancedStaticMeshComponent):
            mesh = c.get_editor_property("static_mesh")
            if mesh and mesh.get_name().startswith(("home_lamp_", "home_fan")):
                c.set_editor_property("cast_shadow", False)
    say("%s: %d lanterns in rooms" % (level, len(places)))


def main(level):
    levels = unreal.get_editor_subsystem(unreal.LevelEditorSubsystem)
    path = "/Game/Maps/" + level
    if not levels.load_level(path):
        return unreal.log_error("[city] no level %s" % path)
    if not hang(level):
        hung = [a for a in unreal.get_editor_subsystem(unreal.EditorActorSubsystem).get_all_level_actors() if isinstance(a, unreal.WowDoors)]
        # (Hung before: only the glass before them, if it has been made anew.)
        if not hung:
            return say("%s: no doors to hang" % level)
        cut(level, hung[0])
        unreal.WowCityLibrary.link_doorways(hung[0])
    light(level)
    unreal.WowCityLibrary.settle()
    levels.save_current_level()


if __name__ == "__main__":
    for each in sys.argv[1:]:
        main(each)
