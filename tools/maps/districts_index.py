#!/usr/bin/env python3
"""Writes data/world/districts.json: where each playable district (import_city.py's CITIES) is on
the Arab world's map, for the game's WorldDistricts and the Unreal rules' Wow::World::Districts.

  python3 -I tools/maps/districts_index.py

Each: {"key", "city", "city_ar", "district", "district_ar", "at": [lat, lon]} (the middle of its
bounds), in CITIES' order. Run it again after adding a district."""
import importlib.util
import json
import pathlib

HERE = pathlib.Path(__file__).resolve().parent


def main():
    spec = importlib.util.spec_from_file_location("import_city", HERE / "import_city.py")
    ic = importlib.util.module_from_spec(spec)
    spec.loader.exec_module(ic)
    out = []
    for key, meta in ic.CITIES.items():
        s, w, n, e = meta["bbox"]
        out.append({"key": key, "city": meta["city"], "city_ar": meta["city_ar"], "district": meta["district"],
                    "district_ar": meta["district_ar"], "at": [round((s + n) / 2, 5), round((w + e) / 2, 5)]})
    path = HERE.parent.parent / "data" / "world" / "districts.json"
    with open(path, "w", encoding="utf-8") as f:
        json.dump({"districts": out}, f, ensure_ascii=False, indent=1)
        f.write("\n")
    print(f"{len(out)} districts -> {path}")


if __name__ == "__main__":
    main()
