# Re-packs an exported Godot APK with deflate on the big asset files (Godot stores them
# uncompressed: ~640 MB, over the ~500 MB limit). Usage: python3 repack_apk.py in.apk out.apk,
# then zipalign -P 16 -f 4 and apksigner (docs/ONBOARDING_AI.md, "Android APK").
import zipfile,sys
src,dst=sys.argv[1],sys.argv[2]
EXT=('.ctex','.scn','.res','.json','.translation','.fontdata','.sample','.tres','.gdc','.gd','.bin')
zi=zipfile.ZipFile(src); zo=zipfile.ZipFile(dst,'w')
for e in zi.infolist():
    if e.filename.startswith('META-INF/'): continue
    data=zi.read(e)
    n=zipfile.ZipInfo(e.filename,date_time=e.date_time); n.external_attr=e.external_attr
    if e.filename.startswith('assets/') and e.filename.endswith(EXT):
        n.compress_type=zipfile.ZIP_DEFLATED
        zo.writestr(n,data,compresslevel=9)
    else:
        n.compress_type=e.compress_type
        zo.writestr(n,data)
zo.close()
