"""Brings the interface's pictures, typeface, sounds and music into the Unreal project and fills the set
the game draws its menus with (/Game/UI/WowUiSet, UI/WowUiSet.h). Run Tools/draw_ui.py first (it makes
unreal/Import/Ui), then this inside the editor:

    UnrealEditor-Cmd WorldOfWarriors.uproject -run=pythonscript -script=Tools/import_ui.py

- unreal/Import/Ui/{Icons,Guns,Shapes,Maps}: made by draw_ui.py (the owner's icons and our own shapes).
- assets/ui/art: the owner's pictures of the modes, the city and the name.
- assets/ui/items: the owner's pictures of the things carried.
- assets/fonts: IBM Plex Sans Arabic (SIL OFL 1.1), DejaVu Sans for signs.
- assets/audio/ui: Kenney's Interface Sounds (CC0); assets/audio/world/call_*: our own (made by
  tools/audio/make_match_calls.py); assets/audio/music: the lobby's (CC0, docs/ASSETS.md).

Running it again replaces what is there. Nothing is downloaded. With names after it, only those small maps
are brought in again, and how much ground each level's shows:  -script="Tools/import_ui.py map_riyadhkafd"
"""

from __future__ import annotations

import pathlib
import sys

import unreal

sys.path.insert(0, str(pathlib.Path(__file__).resolve().parent))
import phone_pictures  # noqa: E402

ROOT = pathlib.Path(__file__).resolve().parents[2]
MADE = ROOT / "unreal" / "Import" / "Ui"
DEST = "/Game/UI"
ART = {
    "art_mode_tdm": "mode_team.jpg", "art_mode_op": "mode_battle.jpg", "art_mode_war": "mode_war.jpg", "art_mode_hp": "mode_training.jpg",
    "art_mode_story": "mode_story.jpg", "art_mode_dom": "loading_main.jpg", "art_mode_ffa": "mission_cairo.jpg", "art_mode_life": "map_cairo_muizz.jpg",
    "art_loading": "loading_main.jpg", "art_menu": "menu_background.jpg",
    "art_mission_m1": "mission_dirah.jpg", "art_mission_m2": "mission_cairo.jpg", "art_mission_m3": "mission_jeddah.jpg",
    "logo_emblem": "logo_emblem_cut.png", "logo_name_ar": "logo_name_ar.png", "logo_game": "logo_game.png",
}
# The places' pictures, by the level's name in small letters: the owner's, or the game's own view of the
# place when Tools/city_cards.sh has taken one (unreal/Tools/cards/<level>.jpg).
CITIES = {
    "riyadh": "map_riyadh_dirah", "riyadholaya": "map_riyadh_olaya", "jeddah": "map_jeddah_balad", "jeddahhamra": "map_jeddah_hamra",
    "cairo": "map_cairo_muizz", "cairodowntown": "map_cairo_downtown", "damascus": "map_damascus_old", "dubai": "map_dubai_fahidi", "dubaidowntown": "map_abudhabi_hosn", "dubaimarina": "map_abudhabi_hosn", "dohawestbay": "map_abudhabi_hosn", "riyadhkafd": "map_riyadh_olaya", "capitalcbd": "map_cairo_downtown",
    "deira": "map_deira", "abudhabi": "map_abudhabi_hosn", "amman": "map_amman", "baghdad": "map_baghdad", "beirut": "map_beirut",
    "tripoli": "map_tripoli", "algiers": "map_algiers", "khartoum": "map_khartoum", "town": "map_town",
}
CARDS = ROOT / "unreal" / "Tools" / "cards"
ITEMS = ["item_bandage", "item_first_aid", "item_syringe", "item_pills", "item_grenade_frag", "item_grenade_smoke", "item_flashbang", "item_ammo_box"]
MUSIC = ["lobby_2", "lobby_3"]
# The small maps' half side in metres (draw_ui.py's maps), by the level.
MAP_HALF = {n: 400.0 for n in ("Riyadh", "RiyadhOlaya", "Jeddah", "JeddahHamra", "Cairo", "CairoDowntown", "Damascus", "Dubai", "DubaiDowntown", "DubaiMarina", "DohaWestbay", "RiyadhKafd", "CapitalCbd", "Deira", "Abudhabi", "Amman",
                               "Baghdad", "Beirut", "Tripoli", "Algiers", "Khartoum")}
MAP_HALF.update({n: 700.0 for n in ("DubaiDowntown", "DubaiMarina", "DohaWestbay", "RiyadhKafd", "CapitalCbd")})
CLASSES = ["Effects", "Ambience", "Music", "Voice", "Interface"]

assets = unreal.get_editor_subsystem(unreal.EditorAssetSubsystem)
tools = unreal.AssetToolsHelpers.get_asset_tools()


def bring(files: list[tuple[pathlib.Path, str, str]], factory=None) -> dict[str, unreal.Object]:
    """(file, folder, name) each imported and replaced; what came of them by name."""
    tasks = []
    for path, folder, name in files:
        task = unreal.AssetImportTask()
        task.filename = str(path)
        task.destination_path = f"{DEST}/{folder}"
        task.destination_name = name
        task.replace_existing = True
        task.automated = True
        task.save = False
        if factory:
            task.factory = factory()
        tasks.append(task)
    tools.import_asset_tasks(tasks)
    found = {}
    for path, folder, name in files:
        asset = assets.load_asset(f"{DEST}/{folder}/{name}")
        if asset:
            found[name] = asset
        else:
            unreal.log_error(f"UI: not imported: {path}")
    return found


def dress(texture: unreal.Texture2D, folder: str):
    """Icons keep smaller copies of themselves (they are drawn at many sizes); the big pictures and maps
    are packed; nothing is streamed: an icon must be sharp the first time it is seen."""
    packed = unreal.TextureCompressionSettings.TC_BC7 if folder in ("Art", "Maps", "Items") else unreal.TextureCompressionSettings.TC_EDITOR_ICON
    texture.set_editor_property("compression_settings", packed)
    texture.set_editor_property("lod_group", phone_pictures.group_of(str(texture.get_path_name())) or unreal.TextureGroup.TEXTUREGROUP_UI)
    texture.set_editor_property("srgb", True)
    texture.set_editor_property("never_stream", True)
    texture.set_editor_property("filter", unreal.TextureFilter.TF_TRILINEAR)
    if folder in ("Art", "Items"):
        texture.set_editor_property("power_of_two_mode", unreal.TexturePowerOfTwoSetting.STRETCH_TO_POWER_OF_TWO)
    small = folder in ("Icons", "Guns", "Art", "Maps", "Items")
    texture.set_editor_property("mip_gen_settings", unreal.TextureMipGenSettings.TMGS_SIMPLE_AVERAGE if small else unreal.TextureMipGenSettings.TMGS_NO_MIPMAPS)
    tile = folder == "Shapes" and str(texture.get_name()) in ("pattern_star", "band_najdi")
    for axis in ("address_x", "address_y"):
        texture.set_editor_property(axis, unreal.TextureAddress.TA_WRAP if tile else unreal.TextureAddress.TA_CLAMP)
    assets.save_loaded_asset(texture, False)


def apart(name: str) -> bool:
    return name.startswith("art_") or (name.startswith("map_") and name != "map_plane")


def pictures() -> dict[str, unreal.Texture2D]:
    # (The set is written whole: with one of them not drawn, the game would lose all it had of that.)
    missing = [folder for folder in ("Icons", "Guns", "Shapes", "Maps") if not any((MADE / folder).glob("*.png"))]
    if missing:
        raise SystemExit(f"Not drawn yet: {', '.join(missing)} (run Tools/draw_ui.py with nothing asked for). Nothing was changed.")
    files = [(p, folder, p.stem) for folder in ("Icons", "Guns", "Shapes", "Maps") for p in sorted((MADE / folder).glob("*.png"))]
    if not files:
        raise SystemExit("unreal/Import/Ui is empty: run python3 unreal/Tools/draw_ui.py first")
    files += [(ROOT / "assets" / "ui" / "art" / f, "Art", name) for name, f in ART.items()]
    for level, name in CITIES.items():
        own = CARDS / f"{level}.jpg"
        files.append((own if own.exists() else ROOT / "assets" / "ui" / "art" / f"{name}.jpg", "Art", f"art_map_{level}"))
    files += [(ROOT / "assets" / "ui" / "items" / f"{name}.png", "Items", name) for name in ITEMS]
    found = bring(files)
    for path, folder, name in files:
        if name in found:
            dress(found[name], folder)
    return found


def fonts() -> dict[str, unreal.FontFace]:
    def factory():
        f = unreal.FontFileImportFactory()
        f.set_editor_property("batch_create_font_asset", unreal.BatchCreateFontAsset.NO)
        return f

    names = {"PlexArabic_Regular": "IBMPlexSansArabic-Regular.ttf", "PlexArabic_Bold": "IBMPlexSansArabic-Bold.ttf", "DejaVuSans": "DejaVuSans.ttf"}
    found = bring([(ROOT / "assets" / "fonts" / f, "Fonts", name) for name, f in names.items()], factory)
    for face in found.values():
        assets.save_loaded_asset(face, False)
    return found


def made(name: str, folder: str, cls, factory):
    path = f"{DEST}/{folder}/{name}"
    return assets.load_asset(path) if assets.does_asset_exist(path) else tools.create_asset(name, f"{DEST}/{folder}", cls, factory)


def sound_classes() -> tuple[dict[str, unreal.SoundClass], unreal.SoundMix]:
    classes = {name: made(f"SC_{name}", "Sounds", unreal.SoundClass, unreal.SoundClassFactory()) for name in ["Master"] + CLASSES}
    classes["Master"].set_editor_property("child_classes", [classes[n] for n in CLASSES])
    for name in CLASSES:
        classes[name].set_editor_property("parent_class", classes["Master"])
    # The interface and the music are not lowered by distance, nor stopped by the pause menu.
    for name in ("Interface", "Music"):
        p = classes[name].get_editor_property("properties")
        p.set_editor_property("is_ui_sound", True)
        p.set_editor_property("is_music", name == "Music")
        classes[name].set_editor_property("properties", p)
    mix = made("SM_Volumes", "Sounds", unreal.SoundMix, unreal.SoundMixFactory())
    mix.set_editor_property("initial_delay", 0.0)
    for a in (*classes.values(), mix):
        assets.save_loaded_asset(a, False)
    return classes, mix


def sounds(classes) -> tuple[dict[str, unreal.SoundWave], list[unreal.SoundWave]]:
    ui = bring([(ROOT / "assets" / "audio" / "ui" / f"{n}.ogg", "Sounds", n) for n in ("click", "confirm", "back", "toggle")]
        + [(ROOT / "assets" / "audio" / "world" / f"{n}.wav", "Sounds", n) for n in ("call_good", "call_bad", "call_big", "call_tick")])
    music = bring([(ROOT / "assets" / "audio" / "music" / f"{n}.mp3", "Music", n) for n in MUSIC])
    for wave in ui.values():
        wave.set_editor_property("sound_class_object", classes["Interface"])
        assets.save_loaded_asset(wave, False)
    for wave in music.values():
        wave.set_editor_property("sound_class_object", classes["Music"])
        wave.set_editor_property("compression_quality", 40)
        assets.save_loaded_asset(wave, False)
    return ui, [music[n] for n in MUSIC if n in music]


def only(names: list[str]):
    found = bring([(MADE / "Maps" / f"{n}.png", "Maps", n) for n in names])
    for texture in found.values():
        dress(texture, "Maps")
    kit = assets.load_asset(f"{DEST}/WowUiSet")
    kit.set_editor_property("map_half", {unreal.Name(k): v for k, v in MAP_HALF.items()})
    assets.save_loaded_asset(kit, False)
    unreal.log(f"UI: {len(found)} small maps")


def main():
    if sys.argv[1:]:
        return only(sys.argv[1:])
    seen = pictures()
    faces = fonts()
    classes, mix = sound_classes()
    ui, music = sounds(classes)
    path = f"{DEST}/WowUiSet"
    if assets.does_asset_exist(path):
        kit = assets.load_asset(path)
    else:
        factory = unreal.DataAssetFactory()
        factory.set_editor_property("data_asset_class", unreal.load_class(None, "/Script/WorldOfWarriors.WowUiSet"))
        kit = tools.create_asset("WowUiSet", DEST, None, factory)
    # The places' maps and the menus' large pictures are big and few are needed at a time: named only, read when one is drawn.
    kit.set_editor_property("pictures", {unreal.Name(k): v for k, v in sorted(seen.items()) if not apart(k)})
    kit.set_editor_property("maps", {unreal.Name(k): v for k, v in sorted(seen.items()) if apart(k)})
    kit.set_editor_property("regular", faces.get("PlexArabic_Regular"))
    kit.set_editor_property("bold", faces.get("PlexArabic_Bold"))
    kit.set_editor_property("signs", faces.get("DejaVuSans"))
    kit.set_editor_property("sounds", {unreal.Name(k): v for k, v in ui.items()})
    kit.set_editor_property("music", music)
    kit.set_editor_property("classes", {unreal.Name(k): v for k, v in classes.items()})
    kit.set_editor_property("mix", mix)
    kit.set_editor_property("map_half", {unreal.Name(k): v for k, v in MAP_HALF.items()})
    assets.save_loaded_asset(kit, False)
    unreal.log(f"UI: {len(seen)} pictures, {len(faces)} faces, {len(ui)} sounds, {len(music)} tracks in {path}")


main()
