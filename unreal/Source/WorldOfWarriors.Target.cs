using UnrealBuildTool;

// The game (client with a listen server), Windows / Android / iOS.
public class WorldOfWarriorsTarget : TargetRules
{
	public WorldOfWarriorsTarget(TargetInfo Target) : base(Target)
	{
		Type = TargetType.Game;
		DefaultBuildSettings = BuildSettingsVersion.Latest;
		IncludeOrderVersion = EngineIncludeOrderVersion.Latest;
		ExtraModuleNames.Add("WorldOfWarriors");
	}
}
