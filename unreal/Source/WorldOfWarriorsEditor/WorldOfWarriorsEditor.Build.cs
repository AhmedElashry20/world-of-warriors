using UnrealBuildTool;

// Editor tools only: the city importer. Not in the game's own builds.
public class WorldOfWarriorsEditor : ModuleRules
{
	public WorldOfWarriorsEditor(ReadOnlyTargetRules Target) : base(Target)
	{
		PCHUsage = PCHUsageMode.UseExplicitOrSharedPCHs;
		CppStandard = CppStandardVersion.Cpp20;
		PublicDependencyModuleNames.AddRange(new string[] { "Core", "CoreUObject", "Engine" });
		PrivateDependencyModuleNames.AddRange(new string[] { "UnrealEd", "Json", "MeshDescription", "StaticMeshDescription", "AssetRegistry", "NavigationSystem", "PhysicsCore", "Chaos", "ImageCore", "WorldOfWarriors" });
	}
}
