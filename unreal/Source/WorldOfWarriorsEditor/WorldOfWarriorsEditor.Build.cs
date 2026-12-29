using UnrealBuildTool;

// Editor tools only: the city importer, and the maker of the soldiers' heads. Not in the game's own builds.
public class WorldOfWarriorsEditor : ModuleRules
{
	public WorldOfWarriorsEditor(ReadOnlyTargetRules Target) : base(Target)
	{
		PCHUsage = PCHUsageMode.UseExplicitOrSharedPCHs;
		CppStandard = CppStandardVersion.Cpp20;
		PublicDependencyModuleNames.AddRange(new string[] { "Core", "CoreUObject", "Engine" });
		PrivateDependencyModuleNames.AddRange(new string[] { "UnrealEd", "Json", "MeshDescription", "StaticMeshDescription", "AssetRegistry", "NavigationSystem", "PhysicsCore", "Chaos", "WorldOfWarriors",
			// (WowFaceLibrary: a face's rig, and skeletal meshes made from nothing.)
			"ImageCore", "RigLogicModule", "SkeletalMeshDescription", "SkeletalMeshUtilitiesCommon" });
	}
}
