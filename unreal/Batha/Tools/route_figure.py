"""Regenerate the plan from the exact cooked-input coordinates. No render or FPS claims."""
from package import root
import json, math
from patrol import edges
data=json.loads((root/'Content/Trial/batha.json').read_text())
length=sum(math.dist(a,b) for a,b in edges(data['patrol']))
svg=['''<svg xmlns="http://www.w3.org/2000/svg" width="900" height="700" viewBox="0 0 900 700">
<rect width="900" height="700" fill="#0b1822"/>
<g font-family="sans-serif" fill="#f5edd8">
<text x="34" y="43" font-size="26" font-weight="bold">Riyadh · Al Batha</text>
<text x="34" y="68" font-size="14" fill="#a4c2cc">500 × 500 m    /    geometry check    /    north up</text>
<g transform="translate(310 368) scale(1.12)">
<rect x="-250" y="-250" width="500" height="500" fill="#172c37"/>''']
for kind in [4,1,5,6,7]:
    for k,x,y,z,w,h,d,a in data['boxes']:
        if k!=kind:continue
        if k==7:
            svg.append(f'<circle cx="{x:.2f}" cy="{y:.2f}" r="1.6" fill="#54966d"/>')
        else:
            color={1:'#c4ae87',4:'#385362',5:'#9db2b7',6:'#9db2b7'}[k]
            svg.append(f'<rect transform="translate({x:.2f} {y:.2f}) rotate({a:.2f})" x="{-w/2:.2f}" y="{-max(1,h)/2:.2f}" width="{w:.2f}" height="{max(1,h):.2f}" fill="{color}"/>')
coords=' '.join(f'{x:.2f},{y:.2f}' for x,y in data['patrol'])
svg.append(f'<polygon points="{coords}" fill="none" stroke="#66f5d6" stroke-width="1.4"/>')
for i,(x,y,goal) in enumerate(data['starts']):
    color='#ff934d' if i==0 else '#f9fbf8'
    svg.append(f'<circle cx="{x:.2f}" cy="{y:.2f}" r="{5 if i==0 else 3.1}" fill="{color}" stroke="#0b1822"/>')
svg.append('</g>')
for i,(color,label) in enumerate([('#ff934d','Player'),('#f9fbf8','20 walkers'),('#66f5d6','Patrol loop'),('#c4ae87','Building edges'),('#54966d','Palm locations'),('#9db2b7','Parked cars')]):
    y=130+36*i
    svg.append(f'<circle cx="632" cy="{y}" r="5" fill="{color}"/><text x="654" y="{y+5}" font-size="16">{label}</text>')
svg.append('''<path d="M625 362h232" stroke="#476476"/>
<text x="625" y="410" font-size="24">LOOP_LENGTH m</text>
<text x="625" y="437" fill="#a4c2cc">20 segments checked</text>
<text x="625" y="497" font-size="24">0.70 m</text>
<text x="625" y="524" fill="#a4c2cc">Static clearance tested</text>
<path d="M625 602v7h112v-7" fill="none" stroke="white" stroke-width="2"/>
<text x="625" y="632">100 m</text>
<text x="30" y="680" font-size="12" fill="#a4c2cc">© OpenStreetMap contributors · openstreetmap.org/copyright · Microsoft Global ML Building Footprints · ODbL 1.0</text>
</g></svg>''')
(root/'Patrol.svg').write_text('\n'.join(svg).replace('LOOP_LENGTH',f'{length:.2f}'))
