"""Brings the cities' sounds into the Unreal project and adds them to the sound set.

Before it: python3 Tools/make_sounds.py (makes the recordings under Import/Sounds; nothing is downloaded)
and Tools/import_sounds.py (which begins the sound set anew: run this one again after it). Then, in the editor:

    py "<repo>/unreal/Tools/import_ambience.py"          all of them
    py "<repo>/unreal/Tools/import_ambience.py" tea      those whose name begins so

- Import/Sounds/City and Radio go to /Game/Audio/Ambience (the settings page's "ambience"), Tails (a place's
  answer to a shot, a bullet going by) to /Game/Audio/Weapons (they go out through the fight's mix), World (what falls
  over in a shop) to /Game/Audio/World, Lobby to
  /Game/Audio/Music: that one is not in the set, the menus play it.
- What the table of sounds (Content/Data/Ambience/sounds.json) plays as a loop or a bed is marked looping; so
  are the wheels of the streets' cars, and the fire of one that burns (UWowAmbienceSubsystem::Mover).
- Nothing of a level is touched: where things sound is data (Tools/make_ambience_places.py), read at run time.

Safe to run again: it replaces what it brought, and leaves the other names of the set as they are.
"""

from __future__ import annotations

import json
import pathlib
import sys

import unreal

HERE = pathlib.Path(__file__).resolve().parents[1]
SOURCE = HERE / "Import" / "Sounds"
TABLE = HERE / "Content" / "Data" / "Ambience" / "sounds.json"
SET = "/Game/Audio/WowSoundSet"
# folder under Import/Sounds: (where to, in the set)
FOLDERS = {
    "City": ("/Game/Audio/Ambience/City", True),
    "Radio": ("/Game/Audio/Ambience/Radio", True),
    "Tails": ("/Game/Audio/Weapons/Tails", True),
    "World": ("/Game/Audio/World", True),
    "Lobby": ("/Game/Audio/Music", False),
}
LOOPS = ("loop", "bed")
ALSO_LOOPS = ("car_run", "car_fire")


def looping_keys() -> set[str]:
    table = json.loads(TABLE.read_text(encoding="utf-8"))["sounds"]
    return {s.get("key", s["id"]) for s in table if s["kind"] in LOOPS} | set(ALSO_LOOPS)


def stem_of(name: str) -> str:
    head, _, take = name.rpartition("_")
    return head if head and take.isdigit() else name


def bring(folder: str, target: str, starts: list[str]) -> dict[str, unreal.Object]:
    tasks = []
    for f in sorted((SOURCE / folder).glob("*.wav")):
        if starts and not any(f.stem.startswith(s) for s in starts):
            continue
        task = unreal.AssetImportTask()
        task.filename = str(f)
        task.destination_path = target
        task.destination_name = f.stem
        task.replace_existing = True
        task.automated = True
        task.save = False
        tasks.append(task)
    unreal.AssetToolsHelpers.get_asset_tools().import_asset_tasks(tasks)
    found = {}
    for task in tasks:
        asset = unreal.EditorAssetLibrary.load_asset(f"{target}/{task.destination_name}")
        if asset:
            found[task.destination_name] = asset
        else:
            unreal.log_error(f"World of Warriors ambience: not imported: {folder}/{task.destination_name}")
    return found


def main(starts: list[str]) -> None:
    if not any((SOURCE / folder).is_dir() for folder in (FOLDERS if starts else ("City",))):
        raise SystemExit(f"No recordings in {SOURCE}: run python3 Tools/make_sounds.py first")
    sound_set = unreal.EditorAssetLibrary.load_asset(SET)
    if not sound_set:
        raise SystemExit(f"No sound set {SET}: run Tools/import_sounds.py first")
    loops = looping_keys()
    named = {str(k): v for k, v in sound_set.get_editor_property("sounds").items()}
    brought = 0
    for folder, (target, in_set) in FOLDERS.items():
        for name, wave in bring(folder, target, starts).items():
            wave.set_editor_property("looping", stem_of(name) in loops)
            unreal.EditorAssetLibrary.save_loaded_asset(wave, only_if_is_dirty=False)
            brought += 1
            if in_set:
                named[name] = wave
    # (A name whose recording is gone is no name.)
    named = {k: v for k, v in named.items() if v}
    sound_set.set_editor_property("sounds", {unreal.Name(k): v for k, v in sorted(named.items())})
    unreal.EditorAssetLibrary.save_loaded_asset(sound_set, only_if_is_dirty=False)
    missing = []
    for s in json.loads(TABLE.read_text(encoding="utf-8"))["sounds"]:
        key = s.get("key", s["id"])
        names = [f"{key}_{i + 1}" for i in range(s["takes"])] if s["takes"] > 1 else [key]
        missing += [n for n in names if n not in named]
    unreal.log(f"World of Warriors ambience: {brought} imported, {len(named)} sounds in the set, {len(missing)} of the table's missing")
    for name in missing:
        unreal.log_error(f"World of Warriors ambience: the table names {name}, the set has none")


if __name__ == "__main__":
    main(sys.argv[1:])
