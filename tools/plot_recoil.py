#!/usr/bin/env python3
# Draws the recoil traces (side, up in degrees) of three bursts, before and after, side by side.
import sys
from PIL import Image, ImageDraw
def load(p):
    runs=[]
    for line in open(p):
        parts=line.split()[2:]
        runs.append([tuple(map(float,x.split(','))) for x in parts])
    return runs
before=load(sys.argv[1]); after=load(sys.argv[2])
W,H=420,520
img=Image.new('RGB',(W*2+20,H),(28,28,30))
d=ImageDraw.Draw(img)
cols=[(240,90,70),(90,200,120),(90,150,250)]
allpts=[p for r in before+after for p in r]
xs=[p[0] for p in allpts]; ys=[p[1] for p in allpts]
sx=max(1e-3,max(abs(min(xs)),abs(max(xs))))*1.15; sy=max(ys)*1.1
for k,(runs,label) in enumerate([(before,'before: random'),(after,'after: a pattern')]):
    ox=k*(W+20)
    d.text((ox+12,10),label,fill=(230,230,230))
    d.line([(ox+W/2,30),(ox+W/2,H-20)],fill=(70,70,70))
    for ci,r in enumerate(runs):
        pts=[(ox+W/2+p[0]/sx*(W/2-20), H-30-p[1]/sy*(H-80)) for p in r]
        d.line(pts,fill=cols[ci],width=2)
        for q in pts: d.ellipse([q[0]-2,q[1]-2,q[0]+2,q[1]+2],fill=cols[ci])
img.save(sys.argv[3])
print('saved')
