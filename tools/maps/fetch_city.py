#!/usr/bin/env python3
"""Downloads the open map data for one city district (see CITIES in import_city.py):

    python3 -I tools/maps/fetch_city.py <city> <out_dir>

writes into <out_dir> (a new, empty folder):
  osm.json        OpenStreetMap streets, buildings, landmarks, walls, water (Overpass, out tags geom)
  relations.json  buildings mapped as multipolygon relations, with their members (out body geom)
  tile.csv.gz     the Microsoft Global ML Building Footprints tile holding the district
                  (resumed until it is complete: these files are 15-100 MB)
then prints the import command. Both sources are ODbL 1.0: keep the credits in CREDITS.md.
"""
import csv
import gzip
import io
import json
import math
import subprocess
import sys
import time
import urllib.parse
from pathlib import Path

sys.path.insert(0, str(Path(__file__).resolve().parent))
from import_city import CITIES  # noqa: E402

AGENT = "WorldOfWarriors-map-import/0.1"
OVERPASS = "https://overpass-api.de/api/interpreter"
LINKS = "https://minedbuildings.z5.web.core.windows.net/global-buildings/dataset-links.csv"
# Microsoft's region name for each city's country.
REGION = {"riyadh": "KingdomofSaudiArabia", "cairo": "Egypt", "damascus": "Syria",
          "dubai": "UnitedArabEmirates", "abudhabi": "UnitedArabEmirates", "tripoli": "Libya", "algiers": "Algeria", "beirut": "Lebanon", "khartoum": "Sudan"}


def get(url, data=None):
    """Through curl: it uses the system's certificates (a python.org Python may have none set up)."""
    cmd = ["curl", "-s", "-f", "-m", "300", "-A", AGENT, url]
    if data is not None:
        cmd[1:1] = ["--data-binary", "@-"]
    return subprocess.run(cmd, input=data, capture_output=True, check=True).stdout


def overpass(query, path):
    for attempt in range(4):
        body = get(OVERPASS, urllib.parse.urlencode({"data": query}).encode())
        try:
            json.loads(body)
            path.write_bytes(body)
            return
        except ValueError:
            time.sleep(20 * (attempt + 1))  # busy: an empty or HTML answer
    raise SystemExit(f"Overpass did not answer for {path.name}")


def quadkey(lat, lon, z=9):
    x = (lon + 180) / 360
    s = math.sin(math.radians(lat))
    y = 0.5 - math.log((1 + s) / (1 - s)) / (4 * math.pi)
    n = 2 ** z
    tx, ty = int(x * n), int(y * n)
    q = ""
    for i in range(z, 0, -1):
        m = 1 << (i - 1)
        q += str((1 if tx & m else 0) + (2 if ty & m else 0))
    return q


def download_resumed(url, path):
    for attempt in range(10):
        before = path.stat().st_size if path.exists() else 0
        # -C -: carry on from what is already there (a slow line cuts long downloads short).
        subprocess.run(["curl", "-s", "-C", "-", "-m", "1200", "-A", AGENT, "-o", str(path), url])
        try:
            with gzip.open(path, "rb") as g:
                while g.read(1 << 20):
                    pass
            return
        except (EOFError, OSError):
            if path.stat().st_size == before:
                raise SystemExit("the tile stopped growing before it was complete")
    raise SystemExit("the tile is still incomplete after 10 tries")


def main():
    city, out = sys.argv[1], Path(sys.argv[2])
    meta = CITIES[city]
    out.mkdir(parents=True, exist_ok=True)
    s, w, n, e = meta["bbox"]
    b = f"{s},{w},{n},{e}"
    overpass(f'[out:json][timeout:90];(way["building"]({b});way["highway"]({b});nwr["historic"]({b});'
             f'nwr["amenity"="place_of_worship"]({b});way["landuse"]({b});way["leisure"]({b});'
             f'way["natural"~"water|grassland|scrub|heath|wood|bare_rock|scree|rock|shingle"]({b});way["waterway"]({b});relation["building"]({b}););out tags geom;',
             out / "osm.json")
    overpass(f'[out:json][timeout:90];(relation["building"]({b});relation["historic"~"fort|castle"]({b}););out body geom;',
             out / "relations.json")
    q = quadkey((s + n) / 2, (w + e) / 2)
    rows = list(csv.DictReader(io.StringIO(get(LINKS).decode())))
    hit = [r for r in rows if r["QuadKey"] == q and r["Location"] == REGION[city]]
    if not hit:
        raise SystemExit(f"no footprint tile for quadkey {q} in {REGION[city]}")
    print(f"footprints: {hit[0]['Size']} from {hit[0]['Url']}")
    download_resumed(hit[0]["Url"], out / "tile.csv.gz")
    print(f"python3 -I tools/maps/import_city.py {city} {out}/osm.json {out}/tile.csv.gz data/maps/{city}.json {out}/relations.json")


if __name__ == "__main__":
    main()
