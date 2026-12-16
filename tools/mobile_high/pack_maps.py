"""Use the Blender UV layout and the native mobile source sizes for the control."""
import json,sys
from pathlib import Path
import numpy as np
from PIL import Image
out=Path(sys.argv[1])
src=Path(__file__).resolve().parents[2]/'assets/characters/nimr/textures'
tiles=json.loads((out/'tiles.json').read_text())
project=out/'bench'
project.mkdir()
manifest={}
def save(im,name):
    im.save(project/(name+'.png'))
    (project/(name+'.png.import')).write_text("""[remap]
importer="texture"
type="CompressedTexture2D"
[params]
compress/mode=2
compress/high_quality=false
compress/normal_map=0
mipmaps/generate=true
detect_3d/compress_to=0
""")
for channel in ('color','normal','orm'):
    atlas=Image.new('RGBA' if channel=='orm' else 'RGB',(4096,2048))
    for i,(slot,side) in enumerate(tiles.items()):
        stem=slot.replace('HeadMasked','Head')
        info=manifest.setdefault(slot,{})
        def read(kind):
            path=src/f'{stem}_{kind}.jpg'
            if not path.exists():return None
            image=Image.open(path).convert('RGB')
            info[kind]=image.size
            return image
        albedo=read('albedo')
        if channel=='color':
            tint={'Mark_Boots_2':(.62,.52,.4),'Mark_HeadMasked':(.74,.68,.66)}.get(slot,(1,1,1))
            tile=Image.fromarray(np.rint(np.asarray(albedo)*tint).astype('uint8'))
        elif channel=='normal':
            tile=read('normal') or Image.new('RGB',(4,4),(128,128,255))
        else:
            maps=[read(k) for k in ('ao','roughness','metallic')]
            size=max([m.size for m in maps if m]+[(4,4)])
            rough=255 if i==2 else 191 if i==7 else 204
            bands=[m.getchannel(0).resize(size) if m else Image.new('L',size,d)
                   for m,d in zip(maps,(255,rough,0))]
            tile=Image.merge('RGBA',bands+[Image.new('L',size,255 if i in (0,1,4) else 0)])
        save(tile.convert('RGB'),f'{slot}_{channel}')
        off=(1024-side)//2
        x=(np.arange(1024)-off)%side
        y=(np.arange(1024)-(1024-side-off))%side
        pixels=np.asarray(tile.resize((side,side),Image.Resampling.LANCZOS))
        atlas.paste(Image.fromarray(pixels[y[:,None],x[None,:]]),(i%4*1024,(1-i//4)*1024))
    if channel=='orm':
        # Original scalar maps are at most 512 px. Mask is one constant per tile.
        mask=Image.new('RGB',(4,2))
        for j in (0,1,4): mask.putpixel((j%4,1-j//4),(255,255,255))
        save(mask,'team_mask')
        atlas=atlas.convert('RGB').resize((2048,1024),Image.Resampling.BOX)
    save(atlas,'packed_'+channel)
(out/'maps.json').write_text(json.dumps(manifest,indent=2))
