using UnrealBuildTool;
public class BathaTarget : TargetRules {
    public BathaTarget(TargetInfo target) : base(target) {
        Type = TargetType.Game;
        DefaultBuildSettings = BuildSettingsVersion.V5;
        ExtraModuleNames.Add("Batha");
    }
}
