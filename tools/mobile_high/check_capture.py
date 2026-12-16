"""Reject blanks, frozen motion, missing geometry or duplicate materials."""
import json,sys
from pathlib import Path
from PIL import Image
import numpy as np
root=Path(sys.argv[1])
stats=json.loads((root/'bench.json').read_text())
geometry=json.loads((root/'geometry.json').read_text())
def read(name):
    return np.asarray(Image.open(root/(name+'.png')).convert('RGB'),dtype=np.int16)
def changed(a,b):
    return np.max(np.abs(a-b),axis=2)>12
report={}
issues=[]
for i,target in enumerate((20000,8000,3000)):
    k=f'lod{i}_still'
    n=geometry[i]['triangles']
    if abs(n-target)>target*.03 or abs(stats[k]['primitives']-stats['empty']['primitives']-n)>n*.03:issues.append(k)
if stats['before_still_surfaces']!=8 or stats['body_still_surfaces']!=1:issues.append('material slots')
for part in ('face','vest','boots'):
    src=read('before_still_'+part)
    dst=read('body_still_'+part)
    foreground=changed(src,src[0,0])|changed(dst,dst[0,0])
    if foreground.mean()<.05:issues.append(part)
    report[part]=dict(pixels=int(foreground.sum()),mae=float(np.abs(src-dst)[foreground].mean()),over12=int(changed(src,dst).sum()))
    if report[part]['mae']>7:issues.append('shading '+part)
teams=read('units_10')
red,green,blue=teams.transpose(2,0,1)
report['team_pixels']=[int(((red-blue>30)&(red-green>18)).sum()),int(((blue-red>27)&(blue-green>12)).sum())]
if min(report['team_pixels'])<300:issues.append('team colors')
if stats['before_still']['draws']!=8 or stats['body_still']['draws']!=1:issues.append('draws')
for clip in ['idle','run']:
    src=read(clip+'0')
    deltas=[int(changed(read(clip+str(i)),src).sum()) for i in range(1,8)]
    report[clip]=deltas
    if min(deltas)<20 or len(set(stats[clip]))<3:issues.append(clip)
for n in (1,10,30):
    k='units_'+str(n)
    if stats[k]['draws']-stats['empty']['draws']!=n or stats[k]['primitives']-stats['empty']['primitives']!=n*geometry[0]['triangles']:issues.append(k)
if not all(t[4] for t in stats['textures'].values()):issues.append('compression')
report['issues']=issues
(root/'checks.json').write_text(json.dumps(report,indent=2))
print(report)
if issues:raise SystemExit(1)
