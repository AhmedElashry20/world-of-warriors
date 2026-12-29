"""The body the soldier falls with (limbs, weights, how far each joint goes), made on his mesh:
    UnrealEditor-Cmd WorldOfWarriors.uproject -run=pythonscript -script="Tools/import_soldier_limbs.py"
Makes /Game/Soldier/Meshes/PA_Soldier, which Project Settings > World of Warriors Look names. Run it
again after Tools/import_soldier.py when the skeleton has changed."""

import unreal

HOME, NAME = "/Game/Soldier/Meshes", "PA_Soldier"
EAL = unreal.EditorAssetLibrary

mesh = unreal.load_asset(HOME + "/SK_Body")
path = "%s/%s" % (HOME, NAME)
asset = unreal.load_asset(path) if EAL.does_asset_exist(path) else None
if not asset:
    # (An empty one: a copy of the import's own, filled anew.)
    asset = EAL.duplicate_asset(mesh.get_editor_property("physics_asset").get_path_name().split(".")[0], path)
if unreal.WowSoldierLibrary.make_limbs(asset, mesh):
    EAL.save_loaded_asset(asset, False)
    unreal.log_warning("[limbs] made " + path)
else:
    unreal.log_error("[limbs] not made")
