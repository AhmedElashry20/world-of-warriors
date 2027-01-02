"""The pictures that are never streamed (always whole in memory) put in groups of their own, so that a phone gets them
smaller (Config/DefaultDeviceProfiles.ini, [Android DeviceProfile]) and a computer as they are:
- TEXTUREGROUP_Project01: the menus' large pictures (modes, missions, cities);
- TEXTUREGROUP_Project02: the streets' layered surfaces (every look of a stall, a car, a sack in one picture);
- TEXTUREGROUP_Effects: fire, smoke, blasts, holes.
And the menus' large pictures are only named in the interface's set, not held by it: read when one is drawn.
The importers (import_ui.py, import_fx.py, street_materials.py) do the same for what they bring in; this does it for what
is there already. Run: UnrealEditor-Cmd <project> -run=pythonscript -script=Tools/phone_pictures.py
"""
import unreal

GROUP = unreal.TextureGroup
EAL = unreal.EditorAssetLibrary
SET = "/Game/UI/WowUiSet"


def group_of(path: str):
    """The group of a picture that is never streamed, None where it stays as it is."""
    name = path.split("/")[-1].split(".")[0]
    if path.startswith("/Game/UI/Art/art_") and name not in ("art_menu", "art_loading"):
        return GROUP.TEXTUREGROUP_PROJECT01
    if name in ("T_StreetGrain", "T_StreetRelief"):
        return GROUP.TEXTUREGROUP_PROJECT02
    return None


def main():
    n = 0
    for folder in ("/Game/UI/Art", "/Game/Streets/Textures", "/Game/Fx"):
        for path in EAL.list_assets(folder, recursive=False):
            t = EAL.load_asset(path)
            if not isinstance(t, unreal.Texture):
                continue
            effect = folder == "/Game/Fx" and isinstance(t, unreal.Texture2D) and t.get_editor_property("never_stream") and t.blueprint_get_size_x() > 512
            want = GROUP.TEXTUREGROUP_EFFECTS if effect else group_of(path)
            if want is not None and t.get_editor_property("lod_group") != want:
                t.set_editor_property("lod_group", want)
                EAL.save_loaded_asset(t, False)
                n += 1
                unreal.log("[phone pictures] %s: %s" % (path.split(".")[0], want.name))
    kit = EAL.load_asset(SET)
    held, named = dict(kit.get_editor_property("pictures")), dict(kit.get_editor_property("maps"))
    art = [k for k in held if str(k).startswith("art_")]
    for k in art:
        named[k] = held.pop(k)
    if art:
        kit.set_editor_property("pictures", held)
        kit.set_editor_property("maps", named)
        EAL.save_loaded_asset(kit, False)
    unreal.log("[phone pictures] %d regrouped, %d of the menus' now only named, %d held, %d named. Done" % (n, len(art), len(held), len(named)))


if __name__ == "__main__":
    main()
