"""The far town keeps out of the sea.

The Godot game's skyline is satellite cells of 50 m, and its sea is carried straight out from the
district's edge to the horizon, so harbour moles and the coast past the edge came out as blocks standing
in open water (Tripoli, seen from the air). Every far block whose middle is over water is taken out of
the exported file, before Unreal reads it. Safe to run again.

  python3 Tools/dry_land.py <city> [...]      (import_city.py calls main() itself)
"""
import array
import json
import os
import sys

CELL = 8.0      # the sea's map: squares of this side (metres)


def _read(f, at, kind, count):
    f.seek(at)
    a = array.array(kind)
    a.fromfile(f, count)
    return a


def _sections(city, wanted):
    """(mesh, section, where its indices start) of the materials whose kind is `wanted`."""
    for mesh in city["meshes"]:
        for s in mesh["sections"]:
            if wanted(city["materials"][s["material"]]["kind"]):
                yield mesh, s, s["at"] + s["vertices"] * (12 + 12 + 8 + 8 + 4)


def _sea(f, city):
    """The squares under water."""
    wet = set()
    for mesh, s, at in _sections(city, lambda k: k == "city_water"):
        v, i = _read(f, s["at"], "f", s["vertices"] * 3), _read(f, at, "i", s["indices"])
        ox, _, oz = mesh["origin"]
        for t in range(0, len(i), 3):
            p = [(v[3 * k] + ox, v[3 * k + 2] + oz) for k in i[t:t + 3]]
            low, high = min(q[1] for q in p), max(q[1] for q in p)
            row = int(low // CELL)
            while row * CELL <= high:
                z = (row + 0.5) * CELL
                cut = [a[0] + (z - a[1]) * (b[0] - a[0]) / (b[1] - a[1]) for a, b in ((p[0], p[1]), (p[1], p[2]), (p[2], p[0])) if (a[1] > z) != (b[1] > z)]
                if len(cut) == 2:
                    for col in range(int(min(cut) // CELL), int(max(cut) // CELL) + 1):
                        if min(cut) <= (col + 0.5) * CELL <= max(cut):
                            wet.add((col, row))
                row += 1
    return wet


def _blocks(v, i):
    """The triangles of each standing block: those that share a corner's place."""
    head = {}

    def top(a):
        while head[a] != a:
            head[a] = head[head[a]]
            a = head[a]
        return a

    spot = [(round(v[3 * k], 2), round(v[3 * k + 1], 2), round(v[3 * k + 2], 2)) for k in range(len(v) // 3)]
    for t in range(0, len(i), 3):
        a, b, c = (spot[k] for k in i[t:t + 3])
        for q in (a, b, c):
            head.setdefault(q, q)
        head[top(b)] = top(a)
        head[top(c)] = top(a)
    out = {}
    for t in range(0, len(i), 3):
        out.setdefault(top(spot[i[t]]), []).append(t)
    return out.values()


def main(export, city):
    """Takes the far blocks that stand in water out of `city` and its arrays: how many went, of how many."""
    path = os.path.join(export, "city.bin")
    gone = seen = 0
    with open(path, "r+b") as f:
        wet = _sea(f, city)
        if not wet:
            return 0, 0
        for mesh, s, at in list(_sections(city, lambda k: k.startswith("skyline"))):
            v, i = _read(f, s["at"], "f", s["vertices"] * 3), _read(f, at, "i", s["indices"])
            ox, _, oz = mesh["origin"]
            keep = array.array("i")
            for block in _blocks(v, i):
                seen += 1
                corners = {k for t in block for k in i[t:t + 3]}
                x = [v[3 * k] for k in corners]
                z = [v[3 * k + 2] for k in corners]
                mid = ((min(x) + max(x)) / 2 + ox, (min(z) + max(z)) / 2 + oz)
                if (int(mid[0] // CELL), int(mid[1] // CELL)) in wet:
                    gone += 1
                    continue
                for t in block:
                    keep.extend(i[t:t + 3])
            if len(keep) < len(i):
                f.seek(at)
                keep.tofile(f)
                s["indices"] = len(keep)
        for mesh in city["meshes"]:
            mesh["sections"] = [s for s in mesh["sections"] if s["indices"]]
        city["meshes"] = [m for m in city["meshes"] if m["sections"]]
    if gone:
        with open(os.path.join(export, "city.json"), "w") as f:
            json.dump(city, f, ensure_ascii=False)
    return gone, seen


if __name__ == "__main__":
    here = os.path.join(os.path.dirname(os.path.dirname(os.path.abspath(__file__))), "Import", "Cities")
    for name in sys.argv[1:]:
        folder = os.path.join(here, name)
        print("%s: %d of %d far blocks stood in water" % ((name,) + main(folder, json.load(open(os.path.join(folder, "city.json"))))))
