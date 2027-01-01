using UnrealBuildTool;

public class WorldOfWarriors : ModuleRules
{
	public WorldOfWarriors(ReadOnlyTargetRules Target) : base(Target)
	{
		PCHUsage = PCHUsageMode.UseExplicitOrSharedPCHs;
		// (Unreal 5.9 needs C++20; the rules themselves stay C++17, as unreal/RulesTests builds them.)
		CppStandard = CppStandardVersion.Cpp20;
		// Each file compiled by itself: many hands write here, and what one file names for itself (its
		// constants, its `using`) must not meet the next one's.
		bUseUnity = false;

		PublicDependencyModuleNames.AddRange(new string[]
		{
			"Core", "CoreUObject", "Engine", "InputCore", "EnhancedInput", "NetCore",
			"AIModule", "NavigationSystem", "GameplayTasks", "HTTP", "Json", "JsonUtilities", "DeveloperSettings", "PhysicsCore",
		});

		PrivateDependencyModuleNames.AddRange(new string[]
		{
			"Slate", "SlateCore", "RenderCore", "RHI",
			// Playing together: words on the local network, pings, the talk button.
			"Sockets", "Networking", "AudioMixer", "AudioCaptureCore",
			// Cities fetched from inside the game (Online/WowPacks.cpp).
			"PakFile",
		});
		// (Which gamepad is in the hands, the screen's size in the hand: Player/WowHands.cpp, UI/WowGlass.cpp.)
		PrivateDependencyModuleNames.Add("ApplicationCore");

		// The engine-neutral rules (Rules/): standard C++, shared with unreal/RulesTests.
		PublicIncludePaths.Add(ModuleDirectory);
	}
}
