#!/usr/bin/env python3
"""Repairs the water outlines of committed city maps from their own data, with no download:

    python3 -I tools/maps/repair_water.py <city> [<city> ...]      (a name of data/maps/<city>.json)

import_city.py used to close a creek's bank, cut open by the district's box, with a straight line
across the land (Deira 2.2 km, Dubai 10.5 km, Beirut 345 m). The open bank is still in the file as the
outline's points; this reads each non-sea outline, and where its closing line is bad
(import_city.bad_closing) closes the bank round the box's edge on the side with less town on it
(import_city.repair_bank), or drops it with the reason printed. Only "water" is rewritten.
Data: OpenStreetMap (c) OpenStreetMap contributors, ODbL 1.0.
"""
import json
import sys
from pathlib import Path

sys.path.insert(0, str(Path(__file__).resolve().parent))
import import_city as ic  # noqa: E402


def repair(path):
    d = json.load(open(path, encoding="utf-8"))
    half = [d["size"][0] / 2, d["size"][1] / 2]
    out, changed = [], False
    for i, w in enumerate(d.get("water", [])):
        if w.get("sea"):
            out.append(w)
            continue
        ring = ic.finish_water(w["poly"], half, d["buildings"], d["streets"], f"{Path(path).stem} water {i}")
        if ring is not w["poly"]:
            changed = True
        if ring:
            out.append(dict(w, poly=ring))
    d["water"] = out
    if changed:
        json.dump(d, open(path, "w", encoding="utf-8"), ensure_ascii=False, separators=(",", ":"))
    return changed


if __name__ == "__main__":
    root = Path(__file__).resolve().parents[2] / "data" / "maps"
    for name in sys.argv[1:]:
        print(name, "changed" if repair(root / f"{name}.json") else "unchanged")
