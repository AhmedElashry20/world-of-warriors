"""Makes the streets' things: shapes, printed sheets and surfaces, into unreal/Import/Streets (not in git). Then
Tools/import_streets.py turns them into assets of the game (/Game/Streets, which are in git) and sets them out.

    python3 Tools/make_streets.py [shapes] [pictures]        (with neither: both)

Plain Python for the shapes; numpy and Pillow for the surfaces; macOS's own `swift` for the Arabic lettering."""

import os
import subprocess
import sys
import time

HERE = os.path.dirname(os.path.abspath(__file__))
REPO = os.path.join(HERE, "..", "..")
OUT = os.path.join(HERE, "..", "Import", "Streets")
sys.path.insert(0, os.path.join(HERE, "streets"))


def shapes():
    import importlib

    from kit import write
    every = []
    for name in ("market", "street", "above", "shops", "cars", "landmarks", "uppers", "loose", "sold", "mosque", "canopy"):
        if os.path.exists(os.path.join(HERE, "streets", name + ".py")):
            every += importlib.import_module(name).make()
    names = [s.name for s in every]
    assert len(set(names)) == len(names), "two shapes of one name: %s" % sorted({n for n in names if names.count(n) > 1})
    write(every, os.path.join(OUT, "streets"))
    print("%d shapes, %d triangles" % (len(every), sum(len(x.i) // 3 for s in every for x in s.sections.values())))


def pictures():
    import textures
    textures.array(REPO, OUT)
    textures.carpets(OUT)
    subprocess.check_call(["swift", os.path.join(HERE, "streets", "print_sheet.swift"), os.path.join(REPO, "assets", "fonts"),
                           os.path.join(HERE, "streets", "fonts"), os.path.join(HERE, "streets", "photos"), os.path.join(OUT, "print.png"), os.path.join(OUT, "form.png")])
    print("pictures in %s" % os.path.normpath(OUT))


if __name__ == "__main__":
    os.makedirs(OUT, exist_ok=True)
    started = time.time()
    if len(sys.argv) < 2 or "shapes" in sys.argv:
        shapes()
    if len(sys.argv) < 2 or "pictures" in sys.argv:
        pictures()
    print("%.0f s" % (time.time() - started))
