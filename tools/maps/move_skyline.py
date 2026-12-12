#!/usr/bin/env python3
"""Moves a district's skyline file (tools/maps/skyline.py) onto its map's new bounds after
import_city.py's CITIES box for it changed, without the city's .osm.pbf:

    python3 -I tools/maps/move_skyline.py <district key> <old south> <old west> <old north> <old east>

Both files are in local metres round their box's centre, so a bigger or moved box left the far city
where the old one put it (Tripoli's skyline blocks stood in its harbour, 450 m off). The grid and the
tall buildings are shifted by the old centre's place in the new frame, and the squares now inside the
district are emptied (the district's own buildings stand there).
"""
import importlib.util
import json
import sys
from pathlib import Path

HERE = Path(__file__).resolve().parent
spec = importlib.util.spec_from_file_location("import_city", HERE / "import_city.py")
ic = importlib.util.module_from_spec(spec)
spec.loader.exec_module(ic)


def main():
    key = sys.argv[1]
    old = [float(v) for v in sys.argv[2:6]]
    new = ic.Frame(ic.CITIES[key]["bbox"])
    dx, dz = new.xz((old[0] + old[2]) / 2, (old[1] + old[3]) / 2)
    path = HERE.parent.parent / "data" / "maps" / f"{key}_skyline.json"
    sky = json.loads(path.read_text())
    ox, oz = sky["origin"][0] + dx, sky["origin"][1] + dz
    sky["origin"] = [round(ox, 2), round(oz, 2)]
    for t in sky["tall"]:
        t["poly"] = [[round(p[0] + dx, 1), round(p[1] + dz, 1)] for p in t["poly"]]
    hx, hz = new.size()[0] / 2, new.size()[1] / 2
    cell, cols = sky["cell"], sky["cols"]
    emptied = 0
    for r in range(sky["rows"]):
        for c in range(cols):
            cx, cz = ox + (c + 0.5) * cell, oz + (r + 0.5) * cell
            if abs(cx) < hx and abs(cz) < hz and sky["built"][r * cols + c] > 0:
                sky["built"][r * cols + c] = 0
                sky["height"][r * cols + c] = 0
                emptied += 1
    # Lone squares with no built square round them dropped: in the sea off Tripoli's harbour they
    # stood as white blocks on the water (moles and ships OSM maps as buildings).
    rows = sky["rows"]
    built = list(sky["built"])
    lone = 0
    for r in range(rows):
        for c in range(cols):
            if built[r * cols + c] <= 0:
                continue
            if not any(0 <= r + i < rows and 0 <= c + j < cols and (i or j) and built[(r + i) * cols + c + j] > 0
                       for i in (-1, 0, 1) for j in (-1, 0, 1)):
                sky["built"][r * cols + c] = 0
                sky["height"][r * cols + c] = 0
                lone += 1
    print(f"{key}: {lone} lone squares dropped")
    sky["tall"] = [t for t in sky["tall"] if not all(abs(p[0]) < hx and abs(p[1]) < hz for p in t["poly"])]
    path.write_text(json.dumps(sky, ensure_ascii=False, separators=(",", ":")))
    print(f"{key}: skyline moved {dx:.0f}, {dz:.0f} m; {emptied} squares now inside the district emptied")


if __name__ == "__main__":
    main()
