using UnrealBuildTool;
public class BathaEditorTarget : TargetRules {
    public BathaEditorTarget(TargetInfo target) : base(target) {
        Type = TargetType.Editor;
        DefaultBuildSettings = BuildSettingsVersion.V5;
        ExtraModuleNames.Add("Batha");
    }
}
