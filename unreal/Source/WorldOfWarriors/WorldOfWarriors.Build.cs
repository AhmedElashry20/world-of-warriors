using UnrealBuildTool;

public class WorldOfWarriors : ModuleRules
{
	public WorldOfWarriors(ReadOnlyTargetRules Target) : base(Target)
	{
		PCHUsage = PCHUsageMode.UseExplicitOrSharedPCHs;

		PublicDependencyModuleNames.AddRange(new string[]
		{
			"Core", "CoreUObject", "Engine", "InputCore", "EnhancedInput", "NetCore",
			"AIModule", "NavigationSystem", "GameplayTasks", "HTTP", "Json", "JsonUtilities", "DeveloperSettings", "PhysicsCore", "Niagara",
		});

		PrivateDependencyModuleNames.AddRange(new string[]
		{
			"Slate", "SlateCore",
		});

		// The engine-neutral rules (Rules/): standard C++, shared with unreal/RulesTests.
		PublicIncludePaths.Add(ModuleDirectory);
	}
}
