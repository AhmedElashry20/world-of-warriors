"""Read isolated game log samples. No device serials, log lines or file paths in output."""
import json, math, re, argparse
from pathlib import Path
from package import digest

def sample(text,tier,build):
    rows=[line.split("BATHA_SAMPLE_V1 ",1)[1] for line in text.splitlines() if "BATHA_SAMPLE_V1 " in line]
    if len(rows)!=1 or "BATHA_INVALID" in text:
        raise ValueError("Expected one valid run per file")
    label,token,n,seconds,p95,p99,worst,setup=rows[0].split()
    if label!=tier or token!=build or not re.fullmatch('[a-f0-9]{32}',token):
        raise ValueError("Mismatched build pair or tier")
    count=int(n)
    duration,q95,q99,maximum,load=map(float,(seconds,p95,p99,worst,setup))
    if not (count>0 and 30<=duration<=32 and 0<q95<=q99<=maximum<=2000 and 0<=load<math.inf):
        raise ValueError("Impossible frame window")
    mean=1000*duration/count
    if mean>maximum+.001 or mean<.05*q95-.001:
        raise ValueError("Inconsistent frame times")
    return dict(game_tick_fps=round(count/duration,2),mean_ms=round(mean,3),
                p95_ms=q95,p99_ms=q99,worst_ms=maximum,scene_setup_ms=load)

def compare(folder):
    info=json.loads((folder/'Batha.json').read_text())
    result={}
    for tier in ['Low','High']:
        apk=folder/f'Batha-{tier}.apk'
        size=apk.stat().st_size
        if not 0<size<500000000 or info['profiles'][tier]!={'size':size,'sha256':digest(apk)}:
            raise ValueError('Missing or mismatched APK')
        text=(folder/f'{tier}.log').read_text(errors='replace')
        result[tier]=dict(apk_bytes=size,**sample(text,tier,info['build']))
    return result

if __name__=='__main__':
    parser=argparse.ArgumentParser()
    parser.add_argument('folder',type=Path)
    print(json.dumps(compare(parser.parse_args().folder),indent=2,allow_nan=False))
