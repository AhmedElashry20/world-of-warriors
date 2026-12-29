"""Cuts the heights a district needs out of the free elevation tiles, small enough to keep in the repository.

  python3 Tools/cut_heights.py <folder of tiles> [city ...]      (default: every row of Tools/data/relief.json)

The tiles are SRTM, 1 arc-second (public domain), as the AWS open data terrain tiles give them:
  https://s3.amazonaws.com/elevation-tiles-prod/skadi/N31/N31E035.hgt.gz
They are not kept here. For each city two grids are written to Tools/data/heights/<city>.gz: a fine one round
the district (every sample, some 27 m) and a coarse one out to the horizon (every eighth), both big-endian
int16, north up, their places in the line of text before them. A sample no tile has is the nearest one that is.
"""
import array
import gzip
import json
import math
import os
import re
import sys

HERE = os.path.dirname(os.path.abspath(__file__))
REPO = os.path.dirname(os.path.dirname(HERE))
SIDE = 3601                 # a tile's samples each way: one degree, both edges in it
FINE, COARSE = 4600.0, 24000.0   # how far each grid goes from the district's middle (metres)
STEP = 8                    # the coarse grid's samples are this many of the fine one's apart


def frame(city):
    """The district's middle and the metres in a degree each way, as tools/maps/import_city.py's Frame has them."""
    text = open(os.path.join(REPO, "tools", "maps", "import_city.py"), encoding="utf-8").read()
    box = re.search(r'"%s": \{.*?"bbox": \(([^)]*)\)' % city, text, re.S)
    s, w, n, e = (float(k) for k in box.group(1).split(","))
    lat = (s + n) / 2
    return lat, (w + e) / 2, 111320.0 * math.cos(math.radians(lat)), 110540.0


class Tiles:
    def __init__(self, folder):
        self.folder, self.have = folder, {}

    def tile(self, lat, lon):
        name = "%s%02d%s%03d" % ("N" if lat >= 0 else "S", abs(lat), "E" if lon >= 0 else "W", abs(lon))
        if name not in self.have:
            path = os.path.join(self.folder, name + ".hgt.gz")
            a = None
            if os.path.exists(path):
                a = array.array("h")
                with gzip.open(path) as f:
                    a.frombytes(f.read())
                a.byteswap()
            self.have[name] = a
        return self.have[name]

    def at(self, row, col):
        """`row` seconds north of the equator, `col` seconds east of Greenwich (None: no tile, or a hole in it)."""
        lat, lon = row // 3600, col // 3600
        a = self.tile(lat, lon)
        if a is None:
            return None
        v = a[(3600 - (row - lat * 3600)) * SIDE + col - lon * 3600]
        return None if v < -500 else v


def grid(tiles, lat, lon, kx, kz, reach, step):
    r0, r1 = int((lat - reach / kz) * 3600) // step * step, int((lat + reach / kz) * 3600) // step * step + step
    c0, c1 = int((lon - reach / kx) * 3600) // step * step, int((lon + reach / kx) * 3600) // step * step + step
    rows, missing = [], 0
    for r in range(r1, r0 - 1, -step):
        row = [tiles.at(r, c) for c in range(c0, c1 + 1, step)]
        missing += row.count(None)
        last = next((v for v in row if v is not None), None)
        for k, v in enumerate(row):
            if v is None:
                row[k] = last
            else:
                last = v
        rows.append(row)
    known = [k for k, r in enumerate(rows) if r[0] is not None]
    for k, r in enumerate(rows):
        if r[0] is None:
            rows[k] = rows[min(known, key=lambda q: abs(q - k))]
    a = array.array("h", [v for r in rows for v in r])
    return {"north": r1, "west": c0, "step": step, "rows": len(rows), "columns": len(rows[0])}, a, missing


def main(folder, cities):
    tiles = Tiles(folder)
    os.makedirs(os.path.join(HERE, "data", "heights"), exist_ok=True)
    for city in cities:
        lat, lon, kx, kz = frame(city)
        fine, a, m1 = grid(tiles, lat, lon, kx, kz, FINE, 1)
        far, b, m2 = grid(tiles, lat, lon, kx, kz, COARSE, STEP)
        head = json.dumps({"lat": lat, "lon": lon, "fine": fine, "far": far, "source": "SRTM 1 arc-second (public domain), AWS open data terrain tiles"})
        a.byteswap()
        b.byteswap()
        path = os.path.join(HERE, "data", "heights", city + ".gz")
        with open(path, "wb") as f, gzip.GzipFile("", "wb", 9, f, 0) as z:
            z.write(head.encode() + b"\n" + a.tobytes() + b.tobytes())
        print("%s: %d x %d and %d x %d samples, %d missing, %.0f kB" % (city, fine["columns"], fine["rows"], far["columns"], far["rows"], m1 + m2, os.path.getsize(path) / 1e3))


if __name__ == "__main__":
    with open(os.path.join(HERE, "data", "relief.json"), encoding="utf-8") as f:
        table = json.load(f)
    main(sys.argv[1], sys.argv[2:] or [c for c in table["cities"]])
