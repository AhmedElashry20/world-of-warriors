"""Brings the pictures of the hands (Tools/draw_hands.py: unreal/Import/Hands) into the project, as
/Game/UI/Hands/T_Touch and T_Pads. Run inside the editor; running it again replaces them.

    UnrealEditor-Cmd WorldOfWarriors.uproject -run=pythonscript -script=Tools/import_hands.py
"""

import pathlib

import unreal

MADE = pathlib.Path(__file__).resolve().parents[1] / "Import" / "Hands"
DEST = "/Game/UI/Hands"

assets = unreal.get_editor_subsystem(unreal.EditorAssetSubsystem)
tools = unreal.AssetToolsHelpers.get_asset_tools()
for name in ("T_Touch", "T_Pads"):
    path = MADE / f"{name}.png"
    if not path.exists():
        raise SystemExit(f"{path} is missing: run python3 unreal/Tools/draw_hands.py first")
    task = unreal.AssetImportTask()
    task.filename, task.destination_path, task.destination_name = str(path), DEST, name
    task.replace_existing, task.automated, task.save = True, True, False
    tools.import_asset_tasks([task])
    texture = assets.load_asset(f"{DEST}/{name}")
    # (Packed: ASTC on a phone, BC7 elsewhere, a megabyte at most; smaller copies for a small screen; there
    # from the first frame it is drawn.)
    texture.set_editor_property("compression_settings", unreal.TextureCompressionSettings.TC_BC7)
    texture.set_editor_property("lod_group", unreal.TextureGroup.TEXTUREGROUP_UI)
    texture.set_editor_property("mip_gen_settings", unreal.TextureMipGenSettings.TMGS_SIMPLE_AVERAGE)
    texture.set_editor_property("filter", unreal.TextureFilter.TF_TRILINEAR)
    texture.set_editor_property("never_stream", True)
    texture.set_editor_property("srgb", True)
    for axis in ("address_x", "address_y"):
        texture.set_editor_property(axis, unreal.TextureAddress.TA_CLAMP)
    assets.save_loaded_asset(texture, False)
    print("imported", f"{DEST}/{name}", texture.blueprint_get_size_x(), texture.blueprint_get_size_y())
