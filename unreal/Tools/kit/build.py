"""Models a style's pieces and lays them out on a city, outside the editor.
    python3 Tools/kit/build.py cairo            -> Import/Cities/cairo/kit/{pieces,plan}.{bin,txt,json}
    python3 Tools/kit/build.py cairo 90 30 120  only the houses within 120 m of (x, z)
The pieces are kept in Saved/kit and only made again when the kit's own sources change."""

import array
import hashlib
import json
import math
import multiprocessing
import os
import sys
import time

HERE = os.path.dirname(os.path.abspath(__file__))
sys.path.insert(0, os.path.dirname(HERE))
import kit                                     # noqa: E402
from kit import place, store                   # noqa: E402

SAVED = os.path.join(os.path.dirname(os.path.dirname(HERE)), "Saved", "kit")


def _model(job):
    name, piece, state, variant, thin = job
    p = kit.style(name).pieces[piece]
    m = p.model(state, variant, thin)
    return p.key(state, variant, thin), m.parts


class _Made:
    def __init__(self, parts):
        self.parts = parts


def pieces(style):
    """Every mesh of the style, baked: (where they lie, {key: [slot, at, corners, indices, ...]}); each piece's
    `box` is set to what all its states and variants take up together."""
    os.makedirs(SAVED, exist_ok=True)
    h = hashlib.sha1()
    for f in ("mesh.py", "parts.py", "__init__.py", "tool.cpp", style.name + ".py") + tuple(q + ".py" for q in sorted(style.borrowed)):
        with open(os.path.join(HERE, f), "rb") as q:
            h.update(q.read())
    where = os.path.join(SAVED, style.name + "_pieces")
    mark = where + ".json"
    if os.path.exists(mark) and os.path.exists(where + ".bin"):
        with open(mark) as f:
            d = json.load(f)
        if d["sources"] == h.hexdigest():
            for k, b in d["boxes"].items():
                style.pieces[k].box = tuple(b)
            return where, d["index"]
    t = time.time()
    jobs = [(style.name, p.name, s, v, n) for p in style.pieces.values() for _, s, v, n in p.meshes()]
    with multiprocessing.get_context("fork").Pool() as pool:
        made = [(k, _Made(parts)) for k, parts in pool.map(_model, jobs, chunksize=1)]
    store.write(where, made)
    boxes = {}
    for (_, name, _, _, _), (_, m) in zip(jobs, made):
        for part in m.parts.values():
            if len(part.v):
                lo = [min(part.v[q::3]) for q in range(3)]
                hi = [max(part.v[q::3]) for q in range(3)]
                b = boxes.setdefault(name, lo + hi)
                boxes[name] = [min(a, c) for a, c in zip(b[:3], lo)] + [max(a, c) for a, c in zip(b[3:], hi)]
    # (Shutters folded back on the wall may lie close to the next bay's: they are not counted in full.)
    for k, b in boxes.items():
        p = style.pieces[k]
        if p.cut and "open" in p.states:
            m = p.model(next(s for s in p.states if s == "shut" or s != "open")).box_of()
            b[0], b[3] = min(m[0], b[0] + 0.22), max(m[3], b[3] - 0.22)
        p.box = tuple(b)
    index, key = {}, None
    with open(where + ".txt") as f:
        for line in f:
            w = line.split()
            if w[0] == "piece":
                key = index.setdefault(w[1], [])
            else:
                key.append([int(q) for q in w[1:]])
    with open(mark, "w") as f:
        json.dump({"sources": h.hexdigest(), "index": index, "boxes": boxes}, f)
    n = sum(s[3] for v in index.values() for s in v) // 3
    print("%s: %d pieces, %d meshes, %d triangles in %.0f s" % (style.name, len(style.pieces), len(index), n, time.time() - t))
    return where, index


def size(s):
    return 44 * s[2] + 4 * s[3]


def gather(where, index, keys, more, to):
    """The meshes `keys` (and `more`: [(name, Mesh)]) in one file of their own."""
    text = []
    with open(where + ".bin", "rb") as f, open(to + ".bin", "wb") as g:
        for k in keys:
            text.append("piece " + k)
            for s in index[k]:
                text.append("section %d %d %d %d" % (s[0], g.tell(), s[2], s[3]))
                f.seek(s[1])
                g.write(f.read(size(s)))
        for name, m in more:
            text.append("piece " + name)
            for slot, part in m.parts.items():
                text.append("section %d %d %d %d" % (store.SLOTS.index(slot), g.tell(), part.count(), len(part.i)))
                for a in (part.v, part.n, part.uv, part.uv2, part.c, part.i):
                    a.tofile(g)
    with open(to + ".txt", "w") as f:
        f.write("\n".join(text) + "\n")


def main(name, near=None):
    t = time.time()
    city = place.City(name)
    style = kit.style_of(city.record)
    if style is None:
        print("%s: no style written for %s yet" % (name, city.record.get("style")))
        return False
    where, index = pieces(style)
    layer = place.Layer(style, city, near)
    out = layer.run()
    folder = os.path.join(place.CITIES, name, "kit")
    os.makedirs(folder, exist_ok=True)
    keys = sorted({k[0] for k in out.places})
    gather(where, index, keys, [], os.path.join(folder, "pieces"))
    plan = {"style": style.name, "sources": hashlib.sha1(open(where + ".json", "rb").read()).hexdigest(), "bands": sorted(layer.bases, key=layer.bases.get)}
    with open(os.path.join(folder, "plan.bin"), "wb") as f:
        def put(a):
            at = f.tell()
            a.tofile(f)
            return at

        def section(p):
            at = f.tell()
            for a in (p.v, p.n, p.uv, p.uv2, p.c, p.i):
                a.tofile(f)
            return {"at": at, "vertices": p.count(), "indices": len(p.i)}

        plan["cuts"] = {"at": put(array.array("f", [q for c in out.cuts for q in c])), "count": len(out.cuts)}
        plan["finish"] = {"at": put(array.array("f", [q for c in out.bands for q in c])), "count": len(out.bands)}
        plan["walls"] = [dict(section(p), material=k) for k, p in out.walls.items()]
        plan["courses"] = [dict(section(m.parts["solid"]), cell=list(k), origin=[(k[0] + 0.5) * place.CELL, 0.0, (k[1] + 0.5) * place.CELL]) for k, m in out.courses.items() if m and m.parts]
        plan["places"] = [{"piece": k, "wall": w, "cell": list(c), "at": put(array.array("f", v)), "count": len(v) // 22} for (k, w, c), v in sorted(out.places.items())]
    with open(os.path.join(folder, "plan.json"), "w") as f:
        json.dump(plan, f)
    print("%s: %d pieces placed (%d kinds), %d cuts, %d finishes, %d triangles of courses, houses %s, %.0f s" % (
        name, sum(out.count.values()), len(keys), len(out.cuts), len(out.bands), sum(len(m.parts["solid"].i) for m in out.courses.values() if m and m.parts) // 3, out.characters, time.time() - t))
    return True


if __name__ == "__main__":
    names = [a for a in sys.argv[1:] if not a.lstrip("-").replace(".", "").isdigit()]
    spot = tuple(float(a) for a in sys.argv[1:] if a not in names)
    for city_name in names or ["cairo"]:
        main(city_name, spot if len(spot) == 3 else None)
