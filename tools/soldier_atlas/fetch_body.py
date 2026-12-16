"""Materialize public asset pointers in a disposable sparse checkout."""
import concurrent.futures
import hashlib
import os
import pathlib
import re
import urllib.request

ROOT = pathlib.Path(__file__).resolve().parents[2]
NAMES = ['Kitel_1','Pants_1','Head','Helmet1','Plate_1','Gloves_1','Pouches_1','Boots_2']
FILES = ['nimr.fbx'] + [f'textures/Mark_{key}_albedo.jpg' for key in NAMES]
for key in NAMES:
    for kind in ['normal','roughness','ao','metallic']:
        name=f'textures/Mark_{key}_{kind}.jpg'
        if (ROOT/'assets/characters/nimr'/name).is_file(): FILES.append(name)
for stem in ['Mark_Kitel_1','Mark_Pants_1']:
    for team in [0,1]:
        name=f'textures/{stem}_albedo_team{team}.jpg'
        if (ROOT/'assets/characters/nimr'/name).is_file(): FILES.append(name)
SOURCE = 'https://media.githubusercontent.com/media/AhmedElashry20/world-of-warriors/'

def verified(payload, size, digest):
    return len(payload)==size and hashlib.sha256(payload).hexdigest()==digest

def read_asset(name, revision):
    file = (ROOT/'assets/characters/nimr'/name).resolve()
    pointer = file.read_bytes()
    match = re.fullmatch(rb'version https://git-lfs.github.com/spec/v1\s+oid sha256:([0-9a-f]{64})\s+size (\d+)\s*',pointer)
    if not match:
        if pointer.startswith(b'Kaydara FBX Binary'):return file,pointer
        raise ValueError(f'{name}: expected an unmodified source pointer')
    size = int(match[2])
    if not 0<size<=16000000:
        raise ValueError(f'{name}: unexpected size')
    url = SOURCE + revision + '/' + file.relative_to(ROOT).as_posix()
    with urllib.request.urlopen(url,timeout=30) as response:
        data = response.read(size+1)
    if not verified(data,size,match[1].decode()):
        raise ValueError(f'{name}: content does not match source pointer')
    print(name,len(data),flush=True)
    return file,data

if __name__=='__main__':
    revision=os.environ['GITHUB_SHA']
    if not re.fullmatch('[a-f0-9]{40}',revision) or os.environ.get('GITHUB_ACTIONS')!='true':
        raise SystemExit('Only use in a disposable checkout')
    with concurrent.futures.ThreadPoolExecutor(max_workers=3) as pool:
        assets=list(pool.map(lambda name:read_asset(name,revision),FILES))
    for file,data in assets:
        file.write_bytes(data)
