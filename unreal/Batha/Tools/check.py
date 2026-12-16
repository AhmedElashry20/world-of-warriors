import json,math
from package import root,config
if not __debug__:raise SystemExit("Run without -O so validation is active")
data=json.loads((root/'Content/Trial/batha.json').read_text())
assert config('Low')!=config('High')
assert len(data['credits'])==2 and len(data['roofs'])>0
assert all(len(b)==8 and 1<=b[0]<=8 and min(b[4:7])>0 and all(map(math.isfinite,b)) for b in data['boxes'])
assert all(len(t)==9 and max(abs(v) for v in t)<=250 for t in data['roofs'])
from patrol import loop,edges,intersects,starts
path=data['patrol']
assert path==[list(p) for p in loop(data['route'])]
assert data['starts']==starts(data['route']) and len(data['starts'])==21
solids=[b for b in data['boxes'] if b[0] in (1,5,6,7)]
for a,b in edges(path):
    assert math.dist(a,b)>2
    assert not any(intersects(a,b,box) for box in solids),(a,b)
points=[]
for i,(x,y,goal) in enumerate(data['starts']):
    assert all(math.dist((x,y),p)>1 for p in points)
    assert 0<=goal<len(path)
    assert not any(intersects((x,y),(x,y),box) for box in solids)
    points.append((x,y))
length=sum(math.dist(a,b) for a,b in edges(path))
assert intersects([0,0],[10,10],[7,5,5,0,.38,.38,6,45])
assert not intersects([0,0],[1,1],[7,5,5,0,.38,.38,6,45])
print(f'Pass: two profiles, {len(points)} spawns, {len(path)} patrol segments, {length:.2f} m, {len(solids)} solids')
