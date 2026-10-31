"""Brings a real district into the open Unreal level: the editor half of district_to_gltf.py.
Run it inside the Unreal Editor (Tools > Execute Python Script, or the Output Log in Python mode):

    import sys; sys.argv = ["", "riyadh"]; exec(open("<repo>/unreal/Tools/import_district.py").read())

or from a shell on the Mac:  UnrealEditor-Cmd <project>.uproject -run=pythonscript
    -script="<repo>/unreal/Tools/import_district.py riyadh"

Two kinds of district:
- `riyadh`: the blockout tiles of district_to_gltf.py (plain boxes on the real footprints), as below;
- `--full riyadh`: the whole district as the Godot test bed draws it, styled (facades, forts,
  domes, minarets, palms, lamps, street furniture), from tools/maps/export_cities.sh
  (unreal/Import/Cities/<name>.glb), imported as one scene (Interchange: an actor per glTF node).

What it does for the tiles:
1. Imports every tile_<i>_<j>.glb of unreal/Import/Districts/<name>/ (run district_to_gltf.py first)
   into /Game/Districts/<name>/<tile>/, one folder per tile so the meshes' names do not collide.
2. Places them in the open level, in an outliner folder Districts/<name>. In a World Partition level
   each tile's actors fall into the cell under them.
3. Checks which way the importer turned the axes against the project's own mapping (WowConvert.h:
   rules (x, y, z) m = Unreal (-z, x, y) x 100 cm; the map data is in the rules' axes, x east and
   z south). It measures one tile's ground and, if north is not +X, turns or mirrors every actor so
   that it is.
4. Swaps the blockout materials for real ones where unreal/Tools/district_materials.json names one
   that exists. Leave a name out (or empty) to keep its blockout colour.

NOT RUN YET: written in the cloud session, where there is no Unreal Editor. The first run on the
Mac is its test; see docs/PROGRESS.md.
"""

import json
import os
import sys

import unreal

HERE = os.path.dirname(os.path.abspath(__file__))
REPO = os.path.dirname(os.path.dirname(HERE))
SOURCE = os.path.join(REPO, "unreal", "Import", "Districts")
MATERIALS = os.path.join(HERE, "district_materials.json")


def log(msg):
    unreal.log("[district] " + msg)


def actor_tools():
    """Spawning actors: EditorActorSubsystem on 5.x, EditorLevelLibrary on 4.27 (the owner's Mac)."""
    if hasattr(unreal, "EditorActorSubsystem"):
        return unreal.get_editor_subsystem(unreal.EditorActorSubsystem)
    return unreal.EditorLevelLibrary


def import_tile(path, dest):
    task = unreal.AssetImportTask()
    task.filename = path
    task.destination_path = dest
    task.automated = True
    task.replace_existing = True
    task.save = True
    unreal.AssetToolsHelpers.get_asset_tools().import_asset_tasks([task])
    meshes = []
    for p in unreal.EditorAssetLibrary.list_assets(dest, recursive=True, include_folder=False):
        a = unreal.EditorAssetLibrary.load_asset(p)
        if isinstance(a, unreal.StaticMesh):
            meshes.append(a)
    return meshes


def expected_centre(origin, tile):
    """The tile's middle in Unreal cm, by the project's mapping (map x east, z south)."""
    x, z = origin[0] + tile / 2.0, origin[1] + tile / 2.0
    return unreal.Vector(-z * 100.0, x * 100.0, 0.0)


# Candidate fixes: a yaw in degrees and whether to mirror Y (a handedness flip).
CANDIDATES = [(yaw, mirror) for mirror in (False, True) for yaw in (0.0, 90.0, 180.0, 270.0)]


def apply_fix(v, yaw, mirror):
    x, y = v.x, (-v.y if mirror else v.y)
    if yaw == 90.0:
        x, y = -y, x
    elif yaw == 180.0:
        x, y = -x, -y
    elif yaw == 270.0:
        x, y = y, -x
    return unreal.Vector(x, y, v.z)


def main(name):
    folder = os.path.join(SOURCE, name)
    info_path = os.path.join(folder, "district.json")
    if not os.path.exists(info_path):
        unreal.log_error("[district] no %s: run unreal/Tools/district_to_gltf.py %s first" % (info_path, name))
        return
    with open(info_path, encoding="utf-8") as f:
        info = json.load(f)
    swaps = {}
    if os.path.exists(MATERIALS):
        with open(MATERIALS, encoding="utf-8") as f:
            swaps = {k: v for k, v in json.load(f).get("materials", {}).items() if v}
    tile = float(info["tile"])
    actors = actor_tools()
    placed = []   # (actor, tile record, mesh)
    for t in info["tiles"]:
        dest = "/Game/Districts/%s/%s" % (name, t["file"][:-4].replace("-", "m"))
        for mesh in import_tile(os.path.join(folder, t["file"]), dest):
            actor = actors.spawn_actor_from_class(unreal.StaticMeshActor, unreal.Vector(0, 0, 0))
            actor.static_mesh_component.set_static_mesh(mesh)
            actor.set_actor_label("%s_%s_%s" % (name, t["file"][:-4], mesh.get_name()))
            actor.set_folder_path("Districts/%s" % name)
            placed.append((actor, t, mesh))
    log("%d meshes placed from %d tiles" % (len(placed), len(info["tiles"])))

    # Which way did the importer turn the axes? Measure a ground mesh away from both axes.
    probe = None
    for actor, t, mesh in placed:
        cx, cz = t["origin"][0] + tile / 2.0, t["origin"][1] + tile / 2.0
        if mesh.get_name().startswith("M_Ground") and abs(abs(cx) - abs(cz)) > tile / 2.0 and cx and cz:
            probe = (actor, t, mesh)
            break
    if probe is None:
        unreal.log_warning("[district] no tile to check the axes with: check north by eye (north is +X)")
    else:
        box = probe[2].get_bounding_box()
        got = unreal.Vector((box.min.x + box.max.x) / 2, (box.min.y + box.max.y) / 2, 0.0)
        want = expected_centre(probe[1]["origin"], tile)
        best = min(CANDIDATES, key=lambda c: (apply_fix(got, *c) - want).length())
        error = (apply_fix(got, *best) - want).length()
        log("axes: imported tile middle %s, wanted %s; fix yaw %s mirror %s (off by %.0f cm)" % (got, want, best[0], best[1], error))
        if error > 100.0 * 5:
            unreal.log_warning("[district] the axes do not match any turn or mirror: check the import scale (metres to cm)")
        if best != (0.0, False):
            for actor, _, _ in placed:
                actor.set_actor_rotation(unreal.Rotator(0.0, 0.0, best[0]), False)
                if best[1]:
                    # A mirror before the turn: scale -1 on Y.
                    actor.set_actor_scale3d(unreal.Vector(1.0, -1.0, 1.0))

    # Real materials where named.
    swapped = 0
    for actor, _, mesh in placed:
        comp = actor.static_mesh_component
        for i, slot in enumerate(mesh.static_materials):
            target = swaps.get(str(slot.material_slot_name)) or swaps.get(mesh.get_name())
            if target and unreal.EditorAssetLibrary.does_asset_exist(target):
                comp.set_material(i, unreal.EditorAssetLibrary.load_asset(target))
                swapped += 1
    log("%d material slots swapped for real materials" % swapped)
    log("done: %s, %s (%s). Map data (c) OpenStreetMap contributors, ODbL: keep the credit in the game's credits."
        % (info.get("name"), info.get("city"), name))


def import_full(name):
    """The styled district as one glTF scene: an actor per node, under /Game/Cities/<name>.
    North: the map data's (and glTF's) -Z; check it on the first import (WowConvert: north is +X)."""
    path = os.path.join(REPO, "unreal", "Import", "Cities", name + ".glb")
    if not os.path.exists(path):
        unreal.log_error("[district] no %s: run tools/maps/export_cities.sh %s first" % (path, name))
        return
    if hasattr(unreal, "InterchangeManager"):
        manager = unreal.InterchangeManager.get_interchange_manager_scripted()
        source = unreal.InterchangeManager.create_source_data(path)
        params = unreal.ImportAssetParameters()
        params.is_automated = True
        ok = manager.import_scene("/Game/Cities/%s" % name, source, params)
    else:
        # 4.27 has no Interchange: the glTF importer plugin brings the meshes in as assets; place them
        # with the tile import (without --full), which positions each tile.
        ok = bool(import_tile(path, "/Game/Cities/%s" % name))
        unreal.log_warning("[district] Unreal 4.27: meshes imported, not placed as a scene; prefer the tiles (no --full)")
    log("full district %s: import_scene %s. Check north (+X) and the scale (a door is about 2 m)." % (name, "started" if ok else "FAILED"))
    log("Materials: M_<style>_<set> carry their textures; *vertex_colour* ones need a material that uses the vertex colour "
        "(windows, doors, wood); swap them via unreal/Tools/district_materials.json.")


ARGS = [a for a in sys.argv[1:] if not a.startswith("-")]
FULL = "--full" in sys.argv[1:]
if not ARGS:
    unreal.log_error("[district] name a district, e.g. riyadh (see data/maps/)")
else:
    for n in ARGS:
        import_full(n) if FULL else main(n)
