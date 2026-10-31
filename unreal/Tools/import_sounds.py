"""Imports the game's licensed recordings into the Unreal project and fills the sound set.

Run it once inside the Unreal editor (Tools > Execute Python Script..., or the Output Log's Python
console: `py "<repo>/unreal/Tools/import_sounds.py"`), with the Python Editor Script Plugin on.

- Reads assets/audio/{weapons,footsteps,world,ambience} at the repository's root (the same files the test bed
  plays, with their licences in docs/ASSETS.md and the LICENSE files in each folder). Nothing is
  downloaded; no new sound comes in here.
- Imports each one as a Sound Wave under /Game/Audio/<folder>/ with the name the rules use
  (Wow::Sound: "rifle_close", "footstep_boots_003", "crack_2" ...).
- Makes two attenuations with occlusion on (walls muffle, as the test bed's Muffled bus): Loud for
  gunshots and blasts, Near for steps, cracks and impacts.
- Makes /Game/Audio/WowSoundSet (a UWowSoundSet) naming every sound, which Config/DefaultGame.ini
  already points the game at.

Running it again re-imports (replacing) and rebuilds the set. It prints what it could not import:
a .ogg the engine cannot read, if any, can be converted to .wav with any audio tool and run again.
"""

from __future__ import annotations

import os
import pathlib

import unreal

ROOT = pathlib.Path(__file__).resolve().parents[2]
FOLDERS = {"weapons": "Weapons", "footsteps": "Footsteps", "world": "World", "ambience": "Ambience"}
# Loops (played over and over, seamless: made so by tools/audio/make_ambience.py).
LOOPING = {"ambience"}
DEST = "/Game/Audio"
EXTENSIONS = (".wav", ".ogg")
# Metres (the attenuation works in cm) out to which each kind is heard.
LOUD_FALLOFF_M = 400.0
NEAR_FALLOFF_M = 35.0



def asset_tools():
    """Loading and saving assets: EditorAssetSubsystem on 5.x, EditorAssetLibrary on 4.27."""
    if hasattr(unreal, "EditorAssetSubsystem"):
        return unreal.get_editor_subsystem(unreal.EditorAssetSubsystem)
    return unreal.EditorAssetLibrary

def import_folder(sub: str, target: str) -> tuple[dict[str, unreal.Object], list[str]]:
    source = ROOT / "assets" / "audio" / sub
    tasks, names = [], []
    for f in sorted(source.iterdir()):
        if f.suffix.lower() not in EXTENSIONS:
            continue
        task = unreal.AssetImportTask()
        task.filename = str(f)
        task.destination_path = f"{DEST}/{target}"
        task.destination_name = f.stem
        task.replace_existing = True
        task.automated = True
        task.save = True
        tasks.append(task)
        names.append(f.stem)
    unreal.AssetToolsHelpers.get_asset_tools().import_asset_tasks(tasks)
    found, failed = {}, []
    for name in names:
        asset = asset_tools().load_asset(f"{DEST}/{target}/{name}")
        if asset:
            if sub in LOOPING:
                asset.set_editor_property("looping", True)
                asset_tools().save_loaded_asset(asset)
            found[name] = asset
        else:
            failed.append(f"{sub}/{name}")
    return found, failed


def attenuation(name: str, falloff_m: float) -> unreal.SoundAttenuation:
    path = f"{DEST}/{name}"
    asset = asset_tools().load_asset(path)
    if not asset:
        asset = unreal.AssetToolsHelpers.get_asset_tools().create_asset(name, DEST, unreal.SoundAttenuation, unreal.SoundAttenuationFactory())
    settings = asset.get_editor_property("attenuation")
    settings.set_editor_property("attenuate", True)
    settings.set_editor_property("spatialize", True)
    settings.set_editor_property("falloff_distance", falloff_m * 100.0)
    # Behind a wall: quieter and duller (the trace runs on the visibility channel).
    settings.set_editor_property("enable_occlusion", True)
    settings.set_editor_property("occlusion_low_pass_filter_frequency", 1200.0)
    settings.set_editor_property("occlusion_volume_attenuation", 0.45)
    settings.set_editor_property("occlusion_interpolation_time", 0.1)
    asset.set_editor_property("attenuation", settings)
    asset_tools().save_loaded_asset(asset)
    return asset


def main() -> None:
    sounds, failed = {}, []
    for sub, target in FOLDERS.items():
        got, bad = import_folder(sub, target)
        sounds.update(got)
        failed += bad
    loud = attenuation("WowLoudAttenuation", LOUD_FALLOFF_M)
    near = attenuation("WowNearAttenuation", NEAR_FALLOFF_M)

    set_path = f"{DEST}/WowSoundSet"
    sound_set = asset_tools().load_asset(set_path)
    if not sound_set:
        factory = unreal.DataAssetFactory()
        factory.set_editor_property("data_asset_class", unreal.load_class(None, "/Script/WorldOfWarriors.WowSoundSet"))
        sound_set = unreal.AssetToolsHelpers.get_asset_tools().create_asset("WowSoundSet", DEST, None, factory)
    sound_set.set_editor_property("sounds", {unreal.Name(k): v for k, v in sorted(sounds.items())})
    sound_set.set_editor_property("loud_attenuation", loud)
    sound_set.set_editor_property("near_attenuation", near)
    asset_tools().save_loaded_asset(sound_set)

    unreal.log(f"World of Warriors sounds: {len(sounds)} imported into {set_path}")
    for name in failed:
        unreal.log_warning(f"World of Warriors sounds: not imported: {name} (convert it to .wav and run again)")


if __name__ == "__main__":
    main()
