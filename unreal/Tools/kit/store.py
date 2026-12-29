"""Pieces to and from files, and the small program that draws them and bakes their occlusion (tool.cpp)."""

import os
import subprocess

HERE = os.path.dirname(os.path.abspath(__file__))
SLOTS = ("wall", "solid", "glass")


def tool():
    """The program, built when it is missing or older than its source."""
    saved = os.path.join(os.path.dirname(os.path.dirname(HERE)), "Saved", "kit")
    os.makedirs(saved, exist_ok=True)
    source, made = os.path.join(HERE, "tool.cpp"), os.path.join(saved, "tool")
    if not os.path.exists(made) or os.path.getmtime(made) < os.path.getmtime(source):
        subprocess.check_call(["clang++", "-std=c++17", "-O3", "-ffast-math", "-o", made, source])
    return made


def write(where, made, bake=True):
    """`made`: [(name, Mesh)...] into `where`.bin (corners as city.bin keeps them) and `where`.txt (what lies where)."""
    text = []
    with open(where + ".bin", "wb") as f:
        for name, m in made:
            text.append("piece " + name)
            for slot, part in m.parts.items():
                if not part.i:
                    continue
                text.append("section %d %d %d %d" % (SLOTS.index(slot), f.tell(), part.count(), len(part.i)))
                for a in (part.v, part.n, part.uv, part.uv2, part.c, part.i):
                    a.tofile(f)
    with open(where + ".txt", "w") as f:
        f.write("\n".join(text) + "\n")
    if bake:
        subprocess.check_call([tool(), "bake", where + ".bin", where + ".txt"])
