"""Build debug artifacts from existing Godot presets. No uploads, purchases or signing secrets."""
import argparse, configparser, os, pathlib, shutil, subprocess, sys
ROOT = pathlib.Path(__file__).resolve().parents[1]
TARGETS = {"windows": ("Windows Desktop", "exe"), "android": ("Android", "apk"), "ios": ("iOS", "zip")}

def presets(path):
    cfg = configparser.ConfigParser(interpolation=None, strict=False)
    cfg.read(path, encoding="utf-8")
    return [(cfg.get(s, "platform", fallback="").strip('"'), cfg.get(s, "name", fallback="").strip('"'))
            for s in cfg.sections() if s.startswith("preset.") and s.count(".") == 1]

def main():
    ap = argparse.ArgumentParser()
    ap.add_argument("target", choices=[*TARGETS, "ps4", "ps5", "check"])
    ap.add_argument("--preset")
    ap.add_argument("--godot", default=os.getenv("GODOT","godot"))
    ap.add_argument("--out", type=pathlib.Path, default=ROOT.parent/"warriors-debug")
    a = ap.parse_args()
    available = presets(ROOT/"export_presets.cfg")
    editor = shutil.which(a.godot)
    if a.target == "check":
        print("Godot:",editor or "missing")
        for target,(platform,_) in TARGETS.items():
            print(target,[n for p,n in available if p==platform] or "missing preset")
        print("PS4 / PS5: separate approved console toolchains required")
        return
    if a.target not in TARGETS:
        sys.exit("Use the approved console port and SDK for this platform.")
    if not editor or not (ROOT/"project.godot").is_file():
        sys.exit("Project or editor unavailable")
    platform, ext = TARGETS[a.target]
    choices = [n for p,n in available if p == platform and n and (not a.preset or n == a.preset)]
    if len(choices)!=1:
        sys.exit("Choose one existing export preset with --preset (or create one in Godot).")
    if a.target=="ios" and sys.platform!="darwin":
        sys.exit("Run the iOS export on the Mac.")
    out = a.out.resolve()
    if out==ROOT or ROOT in out.parents:
        sys.exit("Select an output outside the project.")
    out.mkdir(parents=True,exist_ok=True)
    dest = out/("WorldOfWarriors-debug."+ext)
    if dest.exists():
        sys.exit("Choose another --out to keep the existing build.")
    args=[editor,"--headless","--path",str(ROOT)]
    subprocess.run(args+["--import"],check=True)
    for test in ["check_campaign_summary","check_city_badges","check_city_resolution","check_echo_journal","check_chapter_rewards"]:
        subprocess.run(args+["--script","res://tools/"+test+".gd"],check=True)
    subprocess.run(args+["--export-debug",choices[0],str(dest)],check=True)
    if not dest.is_file() or not dest.stat().st_size:
        sys.exit("No artifact produced.")
    print(dest)

if __name__=="__main__":
    main()
