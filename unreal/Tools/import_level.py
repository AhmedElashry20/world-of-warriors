"""A city's level, everything in it, in the order it has to be made: the streets and houses with their light and
starts (import_city.py), the streets' life (import_streets.py), the open houses' rooms (import_rooms.py), the people (import_people.py), the places the
modes are fought for and the map of cover (import_modes.py). Each of them can still be run by itself.
    UnrealEditor-Cmd WorldOfWarriors.uproject -run=pythonscript -script="Tools/import_level.py cairo" -AllowCommandletRendering
`from=streets|rooms|people|modes`: leave out what comes before it. The masters of the materials are Al-Dirah's: make
riyadh first when they have changed."""

import os
import sys
import time

import unreal

sys.path.insert(0, os.path.dirname(os.path.abspath(__file__)))
import import_city  # noqa: E402
import import_modes  # noqa: E402
import import_rooms  # noqa: E402
import import_people  # noqa: E402
import import_streets  # noqa: E402

STEPS = (("city", lambda name: import_city.main(name, {})), ("streets", lambda name: import_streets.main(name, {})),
         ("rooms", import_rooms.main), ("people", import_people.main), ("modes", lambda name: import_modes.main(name, False)))


def main(name, begin="city"):
    names = [k for k, _ in STEPS]
    for k, step in STEPS[names.index(begin):]:
        since = time.time()
        step(name)
        unreal.log_warning("[level] %s: %s done, %.0f s" % (name, k, time.time() - since))


if __name__ == "__main__":
    options = dict(a.split("=") for a in sys.argv[1:] if "=" in a)
    for town in [a for a in sys.argv[1:] if "=" not in a]:
        main(town, options.get("from", "city"))
