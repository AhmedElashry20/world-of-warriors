import json,math
from package import root,config
data=json.loads((root/'Content/Trial/batha.json').read_text())
assert config('Low')!=config('High')
assert len(data['credits'])==2 and len(data['roofs'])>0
assert all(len(b)==8 and 1<=b[0]<=8 and min(b[4:7])>0 and all(map(math.isfinite,b)) for b in data['boxes'])
assert all(len(t)==9 and max(abs(v) for v in t)<=250 for t in data['roofs'])
points=[]
for i in range(21):
    path=data['route']
    k=0 if not i else ((i-1)//2)%(len(path)-1)
    f=.1 if not i else (.85 if i>18 else .35)
    x,y=[a+f*(b-a) for a,b in zip(path[k],path[k+1])]
    x+=0 if not i else (-2.25 if i%2 else 2.25)
    assert all(math.dist((x,y),p)>1 for p in points)
    for kind,cx,cy,z,w,d,h,deg in data['boxes']:
        if kind not in (1,5,6,7):continue
        a=math.radians(deg)
        u,v=x-cx,y-cy
        assert abs(u*math.cos(a)+v*math.sin(a))>w/2+.45 or abs(v*math.cos(a)-u*math.sin(a))>d/2+.45,(i,kind,x,y)
    points.append((x,y))
print('Pass: geometry, two profiles, 21 spawn clearances')
