using UnrealBuildTool;

public class WorldOfWarriors : ModuleRules
{
	public WorldOfWarriors(ReadOnlyTargetRules Target) : base(Target)
	{
		PCHUsage = PCHUsageMode.UseExplicitOrSharedPCHs;
		// The rules are C++17 (unreal/RulesTests builds them so); Unreal 4.27 compiles C++14 unless told.
		CppStandard = CppStandardVersion.Cpp17;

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
