"""The far city again, and nothing else: its houses, streets and trees round a district, and its sea (Tools/make_horizon.py,
far_quarters.py) put into the shapes the level already has, by their names; the levels themselves do not
change. (A whole district's import does this too: import_look.py.) In the editor's Python:
    UnrealEditor-Cmd WorldOfWarriors.uproject -run=pythonscript -script="Tools/import_horizon.py [--sea | --colours] [city ...]" -AllowCommandletRendering"""

import json
import os
import sys

import unreal

HERE = os.path.dirname(os.path.abspath(__file__))
sys.path.insert(0, HERE)
import city_looks  # noqa: E402
import make_horizon  # noqa: E402

EAL = unreal.EditorAssetLibrary
MADE = make_horizon.OUT


def looks_of(package, names):
    """The materials the shapes have now."""
    out = {}
    for n in names:
        path = "%s/%s" % (package, n)
        m = EAL.load_asset(path) if EAL.does_asset_exist(path) else None
        out[n] = m.get_material(0) if m else None
    return out


def bring(path, package, keep=lambda n: True):
    """The shapes of `path` that are there already, made anew in place: how many, and the ones there are not."""
    with open(path + ".json", encoding="utf-8") as f:
        said = json.load(f)
    for m in said["meshes"]:
        m["name"] = m["name"].replace("-", "m")          # (as the level's own importer writes a name)
    had = looks_of(package, [m["name"] for m in said["meshes"] if keep(m["name"])])
    looks, meshes, missing = [], [], []
    for m in said["meshes"]:
        look = had.get(m["name"])
        if not keep(m["name"]):
            continue
        if not look:
            missing.append(m["name"])
            continue
        if look not in looks:
            looks.append(look)
        meshes.append(dict(m, sections=[dict(s, material=looks.index(look)) for s in m["sections"]]))
    part = path + "_again"
    with open(part + ".json", "w", encoding="utf-8") as f:
        json.dump({"meshes": meshes}, f)
    if os.path.exists(part + ".bin"):
        os.remove(part + ".bin")
    os.link(path + ".bin", part + ".bin")
    made = [m for m in unreal.WowLookLibrary.make_meshes(part, package, looks, False) if m]
    os.remove(part + ".json")
    os.remove(part + ".bin")
    return len(made), missing


def colours(name):
    """The sea's colours (city_looks.WATER) in the materials that are there, near and far: how many."""
    deep, bank, sea = city_looks.WATER.get(name, (None, None, None))
    as_light = lambda v: unreal.LinearColor(*[x / 12.92 if x <= 0.04045 else ((x + 0.055) / 1.055) ** 2.4 for x in v], 1.0)      # noqa: E731
    lib, done = unreal.MaterialEditingLibrary, 0
    for path in EAL.list_assets("/Game/Cities/%s" % name, recursive=True) if sea else []:
        last, want = path.split(".")[-1], {}
        if last.endswith("_city_water") and deep:
            want = {"deep": as_light(deep), "bank": as_light(bank)}
        elif last.endswith("_far_sea"):
            want = {"deep": unreal.LinearColor(*city_looks.linear(sea), 1.0)}
        m = EAL.load_asset(path) if want else None
        now = {k: lib.get_material_instance_vector_parameter_value(m, k) for k in want}
        if not m or all(abs(getattr(now[k], c) - getattr(v, c)) < 1e-4 for k, v in want.items() for c in "rgb"):
            continue
        for k, v in want.items():
            lib.set_material_instance_vector_parameter_value(m, k, v)
        lib.update_material_instance(m)
        EAL.save_loaded_asset(m)
        done += 1
    return done


def main(names, only_sea=False, only_colours=False):
    kinds = (make_horizon.SEA,) if only_sea else (make_horizon.BUILT, make_horizon.SEA)
    for name in names:
        painted = colours(name)
        if only_colours:
            unreal.log_warning("[horizon] %s: %d waters coloured anew" % (name, painted))
            continue
        make_horizon.make(name)
        n, missing = bring(os.path.join(MADE, name + "_horizon"), "/Game/Cities/%s/Look" % name, lambda s: s.startswith(tuple("SM_Far_%s_%d_" % (name, k) for k in kinds)))
        near = os.path.join(MADE, name + "_near")
        k, more = bring(near, "/Game/Cities/%s/Meshes" % name) if os.path.exists(near + ".json") and not only_sea else (0, [])
        unreal.log_warning("[horizon] %s: %d far shapes, %d near ones%s" % (name, n, k, "; NOT IN THE LEVEL: " + ", ".join(missing + more) if missing or more else ""))


main([a for a in sys.argv[1:] if not a.startswith("--")] or sorted(k for k, v in make_horizon.LANDS.items() if "sprawl" in make_horizon.land_of(k)), "--sea" in sys.argv, "--colours" in sys.argv)
