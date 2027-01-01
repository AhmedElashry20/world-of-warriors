"""Brings in the wardrobe: the cloths' prints and the cities' patterns (assets/textures/city, our own work;
docs/ASSETS.md), the store's cards (python3 Tools/wardrobe_cards.py first), and the wardrobe's node into the
soldier's and the weapons' master materials (Tools/dyed.py). In the editor's Python:
    UnrealEditor-Cmd WorldOfWarriors.uproject -run=pythonscript -script="Tools/import_wardrobe.py" -AllowCommandletRendering
The parachute's own colours are in its material: Tools/import_plane.py looks."""

import os
import sys

import unreal

HERE = os.path.dirname(os.path.abspath(__file__))
sys.path.insert(0, HERE)
import dyed  # noqa: E402

UNREAL = os.path.dirname(HERE)
REPO = os.path.dirname(UNREAL)
MADE = os.path.join(UNREAL, "Import", "Wardrobe")
HOME = "/Game/Wardrobe"
EAL = unreal.EditorAssetLibrary
MEL = unreal.MaterialEditingLibrary
TOOLS = unreal.AssetToolsHelpers.get_asset_tools()
T = unreal.TextureCompressionSettings


def say(text):
    unreal.log_warning("[wardrobe] " + text)


def picture(source, folder, name, **props):
    task = unreal.AssetImportTask()
    for k, v in dict(filename=source, destination_path=folder, destination_name=name, automated=True, replace_existing=True, save=False).items():
        task.set_editor_property(k, v)
    TOOLS.import_asset_tasks([task])
    t = EAL.load_asset("%s/%s" % (folder, name))
    if not t:
        dyed.wrong("no picture " + source)
        return None
    for k, v in props.items():
        t.set_editor_property(k, v)
    EAL.save_loaded_asset(t)
    return t


def main():
    n = 0
    for f in sorted(os.listdir(MADE)):
        name, kind = os.path.splitext(f)
        if kind == ".png":
            # (A cloth's print is a grey; a weapon's pattern a picture.)
            grey = not name.startswith("Gun_")
            n += bool(picture(os.path.join(MADE, f), HOME, "T_" + name, srgb=not grey, compression_settings=T.TC_MASKS if grey else T.TC_DEFAULT))
    say("%d prints" % n)
    n = 0
    for f in sorted(os.listdir(os.path.join(MADE, "Cards"))):
        name, kind = os.path.splitext(f)
        if kind == ".png":
            n += bool(picture(os.path.join(MADE, "Cards", f), HOME + "/Cards", "C_" + name, srgb=True, compression_settings=T.TC_BC7, mip_gen_settings=unreal.TextureMipGenSettings.TMGS_NO_MIPMAPS,
                              lod_group=unreal.TextureGroup.TEXTUREGROUP_UI, never_stream=True))
    say("%d cards" % n)
    for path in (dyed.CLOTH, dyed.GUN, dyed.ARMS):
        m = EAL.load_asset(path)
        if not m:
            dyed.wrong("no " + path)
        elif dyed.given(m):
            for e in MEL.recompile_material(m) or []:
                dyed.wrong("%s: %s" % (path, e))
            EAL.save_loaded_asset(m)
            say("%s takes the wardrobe's colours" % path)
        else:
            say("%s has them already" % path)


main()
