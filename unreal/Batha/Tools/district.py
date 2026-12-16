"""Run with Blender --background --factory-startup --python-exit-code 1 --python Tools/district.py."""
from pathlib import Path
from math import atan2, cos, sin, hypot, degrees, radians
from mathutils import Vector, geometry
import json
root=Path(__file__).resolve().parents[1]
source=json.loads((root.parents[1]/"data/maps/riyadh.json").read_text())
# X east, Y south, metres. Centre on the western carriageway.
def local(p): return (p[0]-440,p[1])
def clip(poly):
    for axis in (0,1):
        for sign in (-1,1):
            out=[]
            for a,b in zip(poly[-1:]+poly[:-1],poly):
                u,v=a[axis]*sign,b[axis]*sign
                if (u>250)!=(v>250):
                    t=(250-u)/(v-u)
                    out.append(tuple(x+(y-x)*t for x,y in zip(a,b)))
                if v<=250: out.append(b)
            poly=out
    return poly
def segment(a,b):
    lo,hi=0,1
    for x,y in zip(a,b):
        if x==y:
            if abs(x)>250:return
            continue
        t=sorted(((-250-x)/(y-x),(250-x)/(y-x)))
        lo,hi=max(lo,t[0]),min(hi,t[1])
    if hi>lo:return [tuple(x+(y-x)*t for x,y in zip(a,b)) for t in (lo,hi)]
boxes=[]; roofs=[]; streets=[]; footprints=[]; cars=palms=0
def box(k,x,y,z,w,d,h,yaw=0):
    assert min(w,d,h)>0
    boxes.append([k]+[round(v,4) for v in (x,y,z,w,d,h,yaw)])
def offset(p,a,x,y):
    return p[0]+x*cos(a)-y*sin(a),p[1]+x*sin(a)+y*cos(a)
for b in source['buildings']:
    p=clip(list(map(local,b['poly'])))
    if len(p)<3:continue
    h=max(3,float(b.get('height') or 6))
    footprints.append(p)
    verts=[Vector((x,y,0)) for x,y in p]
    for t in geometry.tessellate_polygon([verts]):
        tri=[p[j] if isinstance(j,int) else tuple(j[:2]) for j in t]
        roofs.append([round(v,4) for point in tri for v in (*point,h)])
    for a,e in zip(p,p[1:]+p[:1]):
        dx,dy=e[0]-a[0],e[1]-a[1]
        l=hypot(dx,dy)
        if l<.01:continue
        r=atan2(dy,dx); c=offset(a,r,l/2,0)
        box(1,*c,h/2,l+.04,.28,h,degrees(r))
        box(2,*c,h,l+.1,.42,.62,degrees(r))
        n=int(l/4)
        for i in range(n):
            for j in range(min(6,int(h/3.5))):
                box(3,*offset(a,r,l*(i+.5)/n,0),2+j*3.5,1.3,.32,1.65,degrees(r))
# Use a single continuous OSM way rather than jumping across the median.
way=next(s for s in source['streets'] if s['name']=='Al Batha' and s['kind']=='primary' and s['pts'][0][0]==397.73)
route=[local(p) for p in way['pts'] if abs(p[1])<240]
import sys
sys.path.insert(0,str(root/'Tools'))
from patrol import loop, edges, intersects, starts
patrol=loop(route)
segments=edges(patrol)
def blocks_route(pos,w,d,yaw):
    test=[0,*pos,0,w,d,0,yaw]
    return any(intersects(a,b,test) for a,b in segments)
for s in source['streets']:
    pts=list(map(local,s['pts']))
    for a,b in zip(pts,pts[1:]):
        pair=segment(a,b)
        if not pair:continue
        a,b=pair
        l=hypot(b[0]-a[0],b[1]-a[1])
        if l<.2:continue
        r=atan2(b[1]-a[1],b[0]-a[0]); w=float(s['width'])
        box(4,*offset(a,r,l/2,0),0,l+.4,w,.04,degrees(r))
        if s['name']=='Al Batha' and s['kind']=='primary':
            streets.append((a,b))
            for j in range(2,int(l)-2,8):
                box(2,*offset(a,r,j,0),.027,3,.13,.01,degrees(r))
        if w<5:continue
        for j in range(8,int(l)-3,32):
            side=1 if (j//32)%2==0 else -1
            pos=offset(a,r,j,side*(w/2-1.2))
            if max(map(abs,pos))>245:continue
            if cars<50 and l>20 and not blocks_route(pos,4.3,1.86,degrees(r)):
                box(5+cars%2,*pos,.64,4.3,1.8,.88,degrees(r))
                box(3,*pos,1.24,2.5,1.65,.66,degrees(r))
                for u in [-1.36,1.36]:
                    box(3,*offset(pos,r,u,0),.32,.63,1.86,.6,degrees(r))
                cars+=1
            if palms<90:
                x,y=offset(a,r,j+3,side*(w/2+1))
                if blocks_route((x,y),.38,.38,0):continue
                box(7,x,y,3,.38,.38,6)
                for angle in range(0,360,45):
                    box(8,*offset((x,y),radians(angle),1,0),5.9+.18*(angle%90>0),2.6,.55,.25,angle)
                palms+=1
assert len(route)>=8 and cars and palms and roofs and len(footprints)>30
assert all(abs(x)<=250 for t in roofs for x in t[:6])
data=dict(credits=source['credits'],boxes=boxes,roofs=roofs,route=route,patrol=patrol,starts=starts(route))
out=root/'Content/Trial/batha.json'
out.parent.mkdir(parents=True,exist_ok=True)
out.write_text(json.dumps(data,separators=(',',':')))
print('footprints',len(footprints),'cars',cars,'palms',palms,'boxes',len(boxes),'roof triangles',len(roofs),'route points',len(route),'bytes',out.stat().st_size)
