"""Build separate self-contained development APKs in disposable copies."""
from pathlib import Path
import sys,tempfile,shutil,subprocess
root=Path(__file__).resolve().parents[1]
profiles={'Low':(.8,512,1),'High':(1.0,2048,2)}
def config(tier):
    scale,res,cascades=profiles[tier]
    return f"""
[SystemSettings]
r.MobileContentScaleFactor={scale}
r.Shadow.MaxResolution={res}
r.Shadow.CSM.MaxCascades={cascades}
r.MobileMSAA={1 if tier=='Low' else 4}
"""
def main():
    uat=Path(sys.argv[1]).resolve()
    if not uat.is_file():raise SystemExit("RunUAT missing")
    subprocess.run(['blender','-b','--factory-startup','--python-exit-code','1','-P',str(root/'Tools/district.py')],check=True)
    subprocess.run([sys.executable,'-B',str(root/'Tools/check.py')],check=True)
    for tier in profiles:
        with tempfile.TemporaryDirectory() as td:
            work=Path(td)/'Batha'
            shutil.copytree(root,work,ignore=shutil.ignore_patterns('Binaries','Saved','Intermediate','DerivedDataCache'))
            with (work/'Config/DefaultEngine.ini').open('a') as f:f.write(config(tier))
            out=Path(td)/'archive'
            subprocess.run([str(uat),'BuildCookRun','-project='+str(work/'Batha.uproject'),'-platform=Android','-cookflavor=ASTC','-clientconfig=Development','-build','-cook','-stage','-pak','-package','-archive','-archivedirectory='+str(out),'-unattended','-nop4'],check=True)
            apks=list(out.rglob('*.apk'))
            if len(apks)!=1 or list(out.rglob('*.obb')):raise SystemExit('Expected one self-contained APK')
            size=apks[0].stat().st_size
            print(tier,size)
            if not 0<size<500000000:raise SystemExit('APK size gate failed')
            dest=Path.cwd()/('Batha-'+tier+'.apk')
            with dest.open('xb') as dst,apks[0].open('rb') as src:shutil.copyfileobj(src,dst)
if __name__=='__main__':main()
