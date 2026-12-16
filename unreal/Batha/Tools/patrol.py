"""District metres. One directed loop, with starts equally spaced by distance."""
from math import cos,sin,radians,dist

def loop(route):
    return [(x-2.25,y) for x,y in route]+[(x+2.25,y) for x,y in reversed(route)]

def edges(points):
    return list(zip(points,points[1:]+points[:1]))

def intersects(a,b,box,pad=.70):
    _,x,y,_,w,h,_,yaw=box
    c,s=cos(radians(yaw)),sin(radians(yaw))
    def local(p):
        u,v=p[0]-x,p[1]-y
        return c*u+s*v,c*v-s*u
    lo,hi=0.,1.
    for start,end,extent in zip(local(a),local(b),(w/2+pad,h/2+pad)):
        delta=end-start
        if abs(delta)<1.e-10:
            if abs(start)>extent:return False
            continue
        entry,exit_at=sorted(((-extent-start)/delta,(extent-start)/delta))
        lo,hi=max(lo,entry),min(hi,exit_at)
        if lo>hi:return False
    return True

def starts(route):
    path=loop(route)
    segments=edges(path)
    length=sum(dist(a,b) for a,b in segments)
    player=[a+.1*(b-a) for a,b in zip(*route[:2])]
    result=[[*player,1]]
    for i in range(20):
        remaining=length*(i+.5)/20
        for j,(a,b) in enumerate(segments):
            span=dist(a,b)
            if remaining<span:
                result.append([*(u+(v-u)*remaining/span for u,v in zip(a,b)),(j+1)%len(path)])
                break
            remaining-=span
    return result
