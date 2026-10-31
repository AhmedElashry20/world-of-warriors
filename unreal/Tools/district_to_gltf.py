"""Turns a real district (data/maps/<name>.json, from OpenStreetMap, ODbL) into glTF 2.0 files that
Unreal imports as they are (Interchange): the blockout of the level, as in the reference videos,
where a real neighbourhood is laid out first and dressed with art after.

    python3 unreal/Tools/district_to_gltf.py riyadh            -> unreal/Import/Districts/riyadh/
    python3 unreal/Tools/district_to_gltf.py --all
    python3 unreal/Tools/district_to_gltf.py riyadh --tile 256 --out <dir>

What comes out, per district:
  tile_<i>_<j>.glb   the buildings (walls and flat roofs, real footprints and heights) and the
                     streets (at their real widths) whose middle is in that tile, plus the tile's
                     ground: one tile per World Partition cell (256 m by default).
  district.json      what the editor script places on top: street names (en/ar) with their middle
                     and direction, named buildings, the size, the style, and the credits.

Axes: glTF's (metres, Y up; x east, z south, as in the map data and the Godot test bed). Unreal's
importer turns them into its own (centimetres, Z up). UVs are in world metres (walls: along the wall
and up; roofs, streets, ground: from above), so tiling materials keep their real scale.
Material names (M_<style>_<kind>, M_Road_<kind>, M_Ground_<style>) are what import_district.py maps
to the real materials; each carries a plain blockout colour until then.

Standard library only. The output is not kept in the repository (generated; see .gitignore).
"""

from __future__ import annotations

import argparse
import json
import math
import pathlib
import struct
import sys

ROOT = pathlib.Path(__file__).resolve().parents[2]
MAPS = ROOT / "data" / "maps"
OUT = ROOT / "unreal" / "Import" / "Districts"

# Blockout colours (linear RGB), only until the real materials are mapped.
BUILDING_COLOURS = {
    "house": (0.62, 0.52, 0.40), "commercial": (0.55, 0.57, 0.60), "mosque": (0.80, 0.78, 0.72),
    "worship": (0.80, 0.78, 0.72), "fort": (0.58, 0.45, 0.32), "roof": (0.50, 0.48, 0.45),
}
ROAD_COLOURS = {"motorway": 0.05, "trunk": 0.06, "primary": 0.07, "secondary": 0.08, "tertiary": 0.09}
# Bigger roads drawn a little higher, so crossings do not flicker.
ROAD_LIFT = {"motorway": 0.06, "trunk": 0.055, "primary": 0.05, "primary_link": 0.05, "secondary": 0.045,
             "tertiary": 0.04, "residential": 0.035, "service": 0.03, "pedestrian": 0.025, "footway": 0.02, "track": 0.02}


# ---- geometry ----

def signed_area(poly: list[tuple[float, float]]) -> float:
    return 0.5 * sum(a[0] * b[1] - b[0] * a[1] for a, b in zip(poly, poly[1:] + poly[:1]))


def _clean(poly: list) -> list[tuple[float, float]]:
    """Points as tuples, no repeated neighbours, no closing duplicate."""
    out: list[tuple[float, float]] = []
    for p in poly:
        q = (float(p[0]), float(p[1]))
        if not out or math.dist(out[-1], q) > 1e-6:
            out.append(q)
    if len(out) > 1 and math.dist(out[0], out[-1]) <= 1e-6:
        out.pop()
    return out


def triangulate(poly: list[tuple[float, float]]) -> list[tuple[int, int, int]]:
    """Ear clipping. Index triangles into `poly`, counter-clockwise in (x, z) maths coordinates.
    A footprint the clipping cannot finish (self-crossing) falls back to a fan for the rest."""
    n = len(poly)
    if n < 3:
        return []
    idx = list(range(n))
    if signed_area(poly) < 0:
        idx.reverse()

    def cross(o, a, b):
        return (a[0] - o[0]) * (b[1] - o[1]) - (a[1] - o[1]) * (b[0] - o[0])

    def inside(p, a, b, c):
        return cross(a, b, p) >= -1e-12 and cross(b, c, p) >= -1e-12 and cross(c, a, p) >= -1e-12

    tris: list[tuple[int, int, int]] = []
    guard = 0
    while len(idx) > 3 and guard < 4 * n * n:
        guard += 1
        clipped = False
        for k in range(len(idx)):
            i0, i1, i2 = idx[k - 1], idx[k], idx[(k + 1) % len(idx)]
            a, b, c = poly[i0], poly[i1], poly[i2]
            if cross(a, b, c) <= 1e-12:
                continue
            if any(inside(poly[j], a, b, c) for j in idx if j not in (i0, i1, i2)):
                continue
            tris.append((i0, i1, i2))
            idx.pop(k)
            clipped = True
            break
        if not clipped:
            break
    if len(idx) >= 3:
        tris += [(idx[0], idx[k], idx[k + 1]) for k in range(1, len(idx) - 1)]
    return tris


class Mesh:
    """Positions, normals, UVs and triangles of one material."""

    def __init__(self, material: str) -> None:
        self.material = material
        self.pos: list[tuple[float, float, float]] = []
        self.nrm: list[tuple[float, float, float]] = []
        self.uv: list[tuple[float, float]] = []
        self.tri: list[tuple[int, int, int]] = []

    def quad(self, a, b, c, d, normal, uvs) -> None:
        """a b c d in order round the quad; faces `normal`."""
        base = len(self.pos)
        self.pos += [a, b, c, d]
        self.nrm += [normal] * 4
        self.uv += uvs
        self._face(base, base + 1, base + 2, normal)
        self._face(base, base + 2, base + 3, normal)

    def _face(self, i, j, k, normal) -> None:
        a, b, c = self.pos[i], self.pos[j], self.pos[k]
        u = (b[0] - a[0], b[1] - a[1], b[2] - a[2])
        v = (c[0] - a[0], c[1] - a[1], c[2] - a[2])
        n = (u[1] * v[2] - u[2] * v[1], u[2] * v[0] - u[0] * v[2], u[0] * v[1] - u[1] * v[0])
        # glTF: counter-clockwise seen from the front.
        self.tri.append((i, j, k) if n[0] * normal[0] + n[1] * normal[1] + n[2] * normal[2] >= 0 else (i, k, j))

    def flat(self, poly: list[tuple[float, float]], y: float) -> None:
        """A horizontal polygon facing up."""
        base = len(self.pos)
        for x, z in poly:
            self.pos.append((x, y, z))
            self.nrm.append((0.0, 1.0, 0.0))
            self.uv.append((x, z))
        for i, j, k in triangulate(poly):
            self._face(base + i, base + j, base + k, (0.0, 1.0, 0.0))

    def empty(self) -> bool:
        return not self.tri


def add_building(mesh: Mesh, poly: list[tuple[float, float]], height: float) -> None:
    if signed_area(poly) < 0:
        poly = poly[::-1]
    run = 0.0
    for a, b in zip(poly, poly[1:] + poly[:1]):
        dx, dz = b[0] - a[0], b[1] - a[1]
        length = math.hypot(dx, dz)
        if length < 1e-4:
            continue
        # Counter-clockwise in (x, z) maths coordinates: outward is to the right of the edge.
        normal = (dz / length, 0.0, -dx / length)
        mesh.quad((a[0], 0.0, a[1]), (b[0], 0.0, b[1]), (b[0], height, b[1]), (a[0], height, a[1]), normal,
                  [(run, 0.0), (run + length, 0.0), (run + length, height), (run, height)])
        run += length
    mesh.flat(poly, height)


def add_street(mesh: Mesh, pts: list[tuple[float, float]], width: float, lift: float) -> None:
    half = width / 2
    along = 0.0
    for a, b in zip(pts, pts[1:]):
        dx, dz = b[0] - a[0], b[1] - a[1]
        length = math.hypot(dx, dz)
        if length < 1e-4:
            continue
        sx, sz = -dz / length * half, dx / length * half
        # Each piece a little longer at both ends, so bends have no gaps.
        ex, ez = dx / length * half * 0.5, dz / length * half * 0.5
        a2, b2 = (a[0] - ex, a[1] - ez), (b[0] + ex, b[1] + ez)
        mesh.quad((a2[0] + sx, lift, a2[1] + sz), (b2[0] + sx, lift, b2[1] + sz), (b2[0] - sx, lift, b2[1] - sz),
                  (a2[0] - sx, lift, a2[1] - sz), (0.0, 1.0, 0.0),
                  [(0.0, along), (0.0, along + length), (width, along + length), (width, along)])
        along += length


def clip_segment(a, b, box):
    """The part of segment a-b inside box (x0, z0, x1, z1), or None (Liang-Barsky)."""
    x0, z0, x1, z1 = box
    dx, dz = b[0] - a[0], b[1] - a[1]
    t0, t1 = 0.0, 1.0
    for p, q in ((-dx, a[0] - x0), (dx, x1 - a[0]), (-dz, a[1] - z0), (dz, z1 - a[1])):
        if abs(p) < 1e-12:
            if q < 0:
                return None
            continue
        t = q / p
        if p < 0:
            t0 = max(t0, t)
        else:
            t1 = min(t1, t)
        if t0 > t1:
            return None
    return (a[0] + t0 * dx, a[1] + t0 * dz), (a[0] + t1 * dx, a[1] + t1 * dz)


# ---- glTF ----

def write_glb(path: pathlib.Path, meshes: list[Mesh], colours: dict[str, tuple[float, float, float]]) -> dict:
    """One node and mesh per material. Returns counts for the report."""
    blob = bytearray()
    views, accessors, gl_meshes, nodes, materials = [], [], [], [], []

    def view(data: bytes, target: int) -> int:
        while len(blob) % 4:
            blob.append(0)
        views.append({"buffer": 0, "byteOffset": len(blob), "byteLength": len(data), "target": target})
        blob.extend(data)
        return len(views) - 1

    def floats(rows, width: int, with_bounds: bool) -> int:
        data = struct.pack(f"<{len(rows) * width}f", *[c for r in rows for c in r])
        acc = {"bufferView": view(data, 34962), "componentType": 5126, "count": len(rows), "type": {2: "VEC2", 3: "VEC3"}[width]}
        if with_bounds:
            # The bounds of the stored (32-bit) values, as validators compare them.
            stored = struct.unpack(f"<{len(rows) * width}f", data)
            acc["min"] = [min(stored[i::width]) for i in range(width)]
            acc["max"] = [max(stored[i::width]) for i in range(width)]
        accessors.append(acc)
        return len(accessors) - 1

    triangles = 0
    for m in meshes:
        if m.empty():
            continue
        if m.material not in [x["name"] for x in materials]:
            r, g, b = colours.get(m.material, (0.5, 0.5, 0.5))
            materials.append({"name": m.material, "pbrMetallicRoughness": {"baseColorFactor": [r, g, b, 1.0], "metallicFactor": 0.0,
                                                                            "roughnessFactor": 0.9}})
        flat = [i for t in m.tri for i in t]
        idata = struct.pack(f"<{len(flat)}I", *flat)
        accessors.append({"bufferView": view(idata, 34963), "componentType": 5125, "count": len(flat), "type": "SCALAR"})
        index = len(accessors) - 1
        attrs = {"POSITION": floats(m.pos, 3, True), "NORMAL": floats(m.nrm, 3, False), "TEXCOORD_0": floats(m.uv, 2, False)}
        mat = [x["name"] for x in materials].index(m.material)
        gl_meshes.append({"name": m.material, "primitives": [{"attributes": attrs, "indices": index, "material": mat}]})
        nodes.append({"name": m.material, "mesh": len(gl_meshes) - 1})
        triangles += len(m.tri)
    while len(blob) % 4:
        blob.append(0)
    doc = {"asset": {"version": "2.0", "generator": "World of Warriors district_to_gltf.py"},
           "scene": 0, "scenes": [{"nodes": list(range(len(nodes)))}], "nodes": nodes, "meshes": gl_meshes,
           "materials": materials, "accessors": accessors, "bufferViews": views, "buffers": [{"byteLength": len(blob)}]}
    js = json.dumps(doc, separators=(",", ":")).encode()
    js += b" " * (-len(js) % 4)
    out = struct.pack("<III", 0x46546C67, 2, 12 + 8 + len(js) + 8 + len(blob))
    out += struct.pack("<II", len(js), 0x4E4F534A) + js + struct.pack("<II", len(blob), 0x004E4942) + bytes(blob)
    path.write_bytes(out)
    return {"meshes": len(gl_meshes), "triangles": triangles}


# ---- the district ----

def convert(name: str, out_dir: pathlib.Path, tile: float = 256.0) -> dict:
    data = json.loads((MAPS / f"{name}.json").read_text(encoding="utf-8"))
    style = data.get("style", "generic")
    out_dir.mkdir(parents=True, exist_ok=True)
    for old in out_dir.glob("tile_*.glb"):
        old.unlink()
    tiles: dict[tuple[int, int], dict[str, Mesh]] = {}

    def cell(x: float, z: float) -> tuple[int, int]:
        return (math.floor(x / tile), math.floor(z / tile))

    def mesh(key: tuple[int, int], material: str) -> Mesh:
        return tiles.setdefault(key, {}).setdefault(material, Mesh(material))

    # The district's box: its size about the middle, or its buildings, whichever is wider, and a
    # margin. Streets are cut at it (OpenStreetMap ways run on far beyond the district).
    w, h = (data.get("size") or [0.0, 0.0])
    xs = [float(p[0]) for b in data["buildings"] for p in b["poly"]] or [0.0]
    zs = [float(p[1]) for b in data["buildings"] for p in b["poly"]] or [0.0]
    margin = 40.0
    box = (min(-w / 2, min(xs)) - margin, min(-h / 2, min(zs)) - margin, max(w / 2, max(xs)) + margin, max(h / 2, max(zs)) + margin)
    colours: dict[str, tuple[float, float, float]] = {}
    named, skipped = [], 0
    for b in data["buildings"]:
        poly = _clean(b["poly"])
        if len(poly) < 3 or abs(signed_area(poly)) < 1.0:
            skipped += 1
            continue
        kind = b.get("kind", "house")
        material = f"M_{style}_{kind}"
        colours[material] = BUILDING_COLOURS.get(kind, (0.6, 0.55, 0.5))
        cx, cz = sum(p[0] for p in poly) / len(poly), sum(p[1] for p in poly) / len(poly)
        add_building(mesh(cell(cx, cz), material), poly, float(b.get("height", 6.0)))
        if b.get("name") or b.get("name_ar"):
            named.append({"name": b.get("name", ""), "name_ar": b.get("name_ar", ""), "kind": kind, "at": [round(cx, 2), round(cz, 2)],
                          "height": b.get("height", 6.0)})
    labels = []
    for s in data["streets"]:
        pts = _clean(s["pts"])
        if len(pts) < 2:
            continue
        kind = s.get("kind", "residential")
        material = f"M_Road_{kind}"
        g = ROAD_COLOURS.get(kind, 0.12)
        colours[material] = (g, g, g * 1.05) if kind not in ("pedestrian", "footway", "track") else (0.45, 0.40, 0.33)
        kept = []
        for a, b2 in zip(pts, pts[1:]):
            seg = clip_segment(a, b2, box)
            if seg is None or math.dist(*seg) < 0.05:
                continue
            kept.append(seg)
            add_street(mesh(cell((seg[0][0] + seg[1][0]) / 2, (seg[0][1] + seg[1][1]) / 2), material), list(seg),
                       float(s.get("width", 6.0)), ROAD_LIFT.get(kind, 0.03))
        if kept and (s.get("name") or s.get("name_ar")):
            a, b2 = kept[len(kept) // 2]
            labels.append({"name": s.get("name", ""), "name_ar": s.get("name_ar", ""), "kind": kind,
                           "at": [round((a[0] + b2[0]) / 2, 2), round((a[1] + b2[1]) / 2, 2)],
                           "heading": round(math.degrees(math.atan2(b2[0] - a[0], -(b2[1] - a[1]))) % 360, 1)})
    # The ground under every tile that has something (and the ones between, so there are no holes).
    if tiles:
        i0, i1 = min(k[0] for k in tiles), max(k[0] for k in tiles)
        j0, j1 = min(k[1] for k in tiles), max(k[1] for k in tiles)
        ground = f"M_Ground_{style}"
        colours[ground] = (0.55, 0.47, 0.36)
        for i in range(i0, i1 + 1):
            for j in range(j0, j1 + 1):
                x0, z0 = i * tile, j * tile
                mesh((i, j), ground).quad((x0, 0.0, z0), (x0 + tile, 0.0, z0), (x0 + tile, 0.0, z0 + tile), (x0, 0.0, z0 + tile),
                                         (0.0, 1.0, 0.0), [(x0, z0), (x0 + tile, z0), (x0 + tile, z0 + tile), (x0, z0 + tile)])
    report = {"tiles": 0, "triangles": 0, "buildings": len(data["buildings"]) - skipped, "skipped": skipped,
              "streets": len(data["streets"])}
    files = []
    for (i, j), mats in sorted(tiles.items()):
        fname = f"tile_{i}_{j}.glb"
        r = write_glb(out_dir / fname, list(mats.values()), colours)
        files.append({"file": fname, "cell": [i, j], "origin": [i * tile, j * tile], "triangles": r["triangles"]})
        report["tiles"] += 1
        report["triangles"] += r["triangles"]
    (out_dir / "district.json").write_text(json.dumps({
        "_doc": "Made by unreal/Tools/district_to_gltf.py; placed by unreal/Tools/import_district.py. Metres, x east, z south.",
        "district": name, "city": data.get("city", ""), "city_ar": data.get("city_ar", ""), "name": data.get("district", ""),
        "name_ar": data.get("district_ar", ""), "style": style, "size": data.get("size"), "box": [round(v, 2) for v in box], "tile": tile, "tiles": files,
        "streets": labels, "landmarks": named, "credits": data.get("credits", [])}, ensure_ascii=False, indent=1), encoding="utf-8")
    return report


def main(argv: list[str]) -> int:
    ap = argparse.ArgumentParser(description=__doc__.split("\n\n")[0])
    ap.add_argument("names", nargs="*")
    ap.add_argument("--all", action="store_true")
    ap.add_argument("--tile", type=float, default=256.0)
    ap.add_argument("--out", type=pathlib.Path, default=OUT)
    a = ap.parse_args(argv)
    names = sorted(p.stem for p in MAPS.glob("*.json")) if a.all else a.names
    if not names:
        ap.error("name a district, or --all")
    for n in names:
        r = convert(n, a.out / n, a.tile)
        print(f"{n}: {r['tiles']} tiles, {r['buildings']} buildings ({r['skipped']} skipped), {r['streets']} streets, "
              f"{r['triangles']} triangles")
    return 0


if __name__ == "__main__":
    sys.exit(main(sys.argv[1:]))
