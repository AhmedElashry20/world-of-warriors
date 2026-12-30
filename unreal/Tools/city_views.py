"""Three places to look at a district from, in the map's own metres, for Tools/look.sh and phone_look.sh:
the landmark, the longest straight street, and from above. Usage: python3 Tools/city_views.py Cairo"""

import json
import math
import os
import re
import sys

HERE = os.path.dirname(os.path.abspath(__file__))


def views(name):
    folder = re.sub(r"(?<!^)([A-Z])", r"_\1", name).lower()
    with open(os.path.join(HERE, "..", "Import", "Cities", folder, "city.json"), encoding="utf-8") as f:
        city = json.load(f)
    lx, lz = city["landmark"]["at"][:2]
    spots = [(p[0], p[2]) for p in city["streets"]]
    near = min(spots, key=lambda p: abs(math.hypot(p[0] - lx, p[1] - lz) - 38.0))
    cells = {(round(x / 4), round(z / 4)) for x, z in spots}
    best = (0, near, (lx, lz))
    for x, z in spots:
        if math.hypot(x - lx, z - lz) > 170.0:
            continue
        for k in range(36):
            dx, dz = math.cos(math.radians(k * 10)), math.sin(math.radians(k * 10))
            reach = miss = 0
            for s in range(8, 220, 4):
                qx, qz = round((x + dx * s) / 4), round((z + dz * s) / 4)
                if any((qx + i, qz + j) in cells for i in (-1, 0, 1) for j in (-1, 0, 1)):
                    reach, miss = s, 0
                else:
                    miss += 4
                    if miss > 14:
                        break
            if reach > best[0]:
                best = (reach, (x, z), (x + dx * 60, z + dz * 60))
    line = "%s,%.1f,%.1f,%.1f,%.1f,%.1f,%.1f"
    return ";".join([line % ("mark", near[0], 1.7, near[1], lx, 5.0, lz), line % ("road", best[1][0], 1.7, best[1][1], best[2][0], 2.6, best[2][1]),
                     line % ("air", lx - 90, 62.0, lz + 110, lx + 20, 0.0, lz - 20)])


if __name__ == "__main__":
    print(views(sys.argv[1] if len(sys.argv) > 1 else "Cairo"))
