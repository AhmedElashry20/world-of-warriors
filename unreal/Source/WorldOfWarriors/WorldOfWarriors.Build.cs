using UnrealBuildTool;

public class WorldOfWarriors : ModuleRules
{
	public WorldOfWarriors(ReadOnlyTargetRules Target) : base(Target)
	{
		PCHUsage = PCHUsageMode.UseExplicitOrSharedPCHs;
		// (Unreal 5.9 needs C++20; the rules themselves stay C++17, as unreal/RulesTests builds them.)
		CppStandard = CppStandardVersion.Cpp20;

		PublicDependencyModuleNames.AddRange(new string[]
		{
			"Core", "CoreUObject", "Engine", "InputCore", "EnhancedInput", "NetCore",
			"AIModule", "NavigationSystem", "GameplayTasks", "HTTP", "Json", "JsonUtilities", "DeveloperSettings", "PhysicsCore", "Niagara",
		});

		PrivateDependencyModuleNames.AddRange(new string[]
		{
			"Slate", "SlateCore",
		});
		// (Which gamepad is in the hands, the screen's size in the hand: Player/WowHands.cpp, UI/WowGlass.cpp.)
		PrivateDependencyModuleNames.Add("ApplicationCore");

		// The engine-neutral rules (Rules/): standard C++, shared with unreal/RulesTests.
		PublicIncludePaths.Add(ModuleDirectory);
	}
}
