using UnrealBuildTool;

public class WorldOfWarriorsEditorTarget : TargetRules
{
	public WorldOfWarriorsEditorTarget(TargetInfo Target) : base(Target)
	{
		Type = TargetType.Editor;
		DefaultBuildSettings = BuildSettingsVersion.Latest;
		ExtraModuleNames.Add("WorldOfWarriors");
	}
}
