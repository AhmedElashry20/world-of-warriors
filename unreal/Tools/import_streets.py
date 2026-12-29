"""The life of the streets: brings in the things Tools/make_streets.py made (once, "kit"), and sets them out in a
district's level by rules, the same for everyone. Run in the editor, after import_city.py has made the level:

    import_streets.py kit                 the assets (/Game/Streets): only when the shapes or pictures changed
    import_streets.py cairo [damascus...]  the districts' levels; safe to run again
"""

import json
import os
import sys

import unreal

HERE = os.path.dirname(os.path.abspath(__file__))
REPO = os.path.dirname(os.path.dirname(HERE))
FROM = os.path.join(REPO, "unreal", "Import", "Streets")
for p in (HERE, os.path.join(HERE, "streets")):
    if p not in sys.path:
        sys.path.insert(0, p)

EAL = unreal.EditorAssetLibrary
LIB = unreal.WowStreetLibrary
MESHES = "/Game/Streets/Meshes"
SURFACES = "/Game/Streets/Surfaces"
# What a bullet finds under it (Config/DefaultEngine.ini, PhysicalSurfaces): the number each name has there.
NUMBERS = {"rock": 3, "gravel": 4, "sand": 2, "metal": 7, "wood": 8, "cloth": 9, "plaster": 10, "glass": 11, "clay": 12, "concrete": 13}


def say(text):
    unreal.log_warning("[streets] " + text)   # (a warning shows on a commandlet's output)


def surfaces():
    """A physical material for each stuff the shapes name."""
    tools, out = unreal.AssetToolsHelpers.get_asset_tools(), {}
    for name, number in NUMBERS.items():
        path = "%s/PM_%s" % (SURFACES, name)
        m = EAL.load_asset(path) if EAL.does_asset_exist(path) else tools.create_asset("PM_" + name, SURFACES, unreal.PhysicalMaterial, unreal.PhysicalMaterialFactoryNew())
        m.set_editor_property("surface_type", getattr(unreal.PhysicalSurface, "SURFACE_TYPE%d" % number))
        EAL.save_loaded_asset(m)
        out[name] = m
    return out


def materials():
    """The materials as they are, by the names the shapes use."""
    home = "/Game/Streets/Materials/"
    names = dict(street="M_Street", cloth="M_StreetCloth", print="M_StreetPrint", mural="M_StreetMural", rug="M_StreetRug", banner="MI_StreetBanner", glow="M_StreetGlow",
                 water="M_StreetWater", fall="M_StreetFall", steam="M_StreetSteam", **{"car_" + n: "MI_StreetCar_" + n for n in ("sedan", "classic", "minibus", "pickup")})
    return {k: EAL.load_asset(home + v) for k, v in names.items()}


def kit(opts):
    """The things as assets. `shapes`: only these (after a comma each), with the materials left as they are."""
    if not os.path.exists(os.path.join(FROM, "streets.json")):
        return unreal.log_error("[streets] nothing in %s: run python3 Tools/make_streets.py first" % FROM)
    if "shapes" not in opts:
        import street_materials
        street_materials.make(FROM, REPO)
    if "materials" not in opts:
        only = [n for n in opts.get("shapes", "").split(",") if n and n != "1"]
        said = LIB.make_meshes(os.path.join(FROM, "streets"), MESHES, materials(), surfaces(), only)
        say(said or "NO shapes were made")


if __name__ == "__main__":
    args = sys.argv[1:]
    options = dict((a.split("=") + ["1"])[:2] for a in args[1:])
    if args and args[0] == "kit":
        kit(options)
