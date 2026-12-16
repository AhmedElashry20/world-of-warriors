using UnrealBuildTool;

// The dedicated, authoritative server (PROJECT_NOTES.md section 5). Building it needs the engine built
// from source (Epic's GitHub), not the Launcher's engine.
public class WorldOfWarriorsServerTarget : TargetRules
{
	public WorldOfWarriorsServerTarget(TargetInfo Target) : base(Target)
	{
		Type = TargetType.Server;
		DefaultBuildSettings = BuildSettingsVersion.Latest;
		ExtraModuleNames.Add("WorldOfWarriors");
	}
}
