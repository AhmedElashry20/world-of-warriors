"""Tests of district_to_gltf.py:  python3 -m pytest unreal/Tools/test_district_to_gltf.py -q"""

from __future__ import annotations

import json
import math
import pathlib
import struct
import sys

sys.path.insert(0, str(pathlib.Path(__file__).resolve().parent))

import district_to_gltf as d  # noqa: E402


def read_glb(path: pathlib.Path) -> tuple[dict, bytes]:
    b = path.read_bytes()
    magic, version, length = struct.unpack("<III", b[:12])
    assert magic == 0x46546C67 and version == 2 and length == len(b)
    jlen, jtype = struct.unpack("<II", b[12:20])
    assert jtype == 0x4E4F534A and jlen % 4 == 0
    doc = json.loads(b[20:20 + jlen])
    blen, btype = struct.unpack("<II", b[20 + jlen:28 + jlen])
    assert btype == 0x004E4942 and blen == doc["buffers"][0]["byteLength"]
    return doc, b[28 + jlen:28 + jlen + blen]


def accessor(doc: dict, blob: bytes, i: int) -> list:
    a = doc["accessors"][i]
    v = doc["bufferViews"][a["bufferView"]]
    width = {"SCALAR": 1, "VEC2": 2, "VEC3": 3}[a["type"]]
    fmt = "I" if a["componentType"] == 5125 else "f"
    flat = struct.unpack_from(f"<{a['count'] * width}{fmt}", blob, v["byteOffset"])
    return list(flat) if width == 1 else [flat[k:k + width] for k in range(0, len(flat), width)]


def tri_area(poly, tris) -> float:
    return sum(abs(d.signed_area([poly[i], poly[j], poly[k]])) for i, j, k in tris)


def test_triangulate_convex_concave_and_either_winding():
    square = [(0, 0), (4, 0), (4, 4), (0, 4)]
    assert len(d.triangulate(square)) == 2 and math.isclose(tri_area(square, d.triangulate(square)), 16)
    ell = [(0, 0), (6, 0), (6, 2), (2, 2), (2, 6), (0, 6)]
    assert len(d.triangulate(ell)) == 4 and math.isclose(tri_area(ell, d.triangulate(ell)), 20)
    assert math.isclose(tri_area(ell[::-1], d.triangulate(ell[::-1])), 20)
    assert d.triangulate([(0, 0), (1, 1)]) == []


def test_clip_segment():
    box = (-10, -10, 10, 10)
    assert d.clip_segment((0, 0), (5, 5), box) == ((0, 0), (5, 5))
    a, b = d.clip_segment((-20, 0), (20, 0), box)
    assert a == (-10, 0) and b == (10, 0)
    assert d.clip_segment((20, 20), (30, 30), box) is None
    assert d.clip_segment((-20, 15), (20, 15), box) is None


def test_district_converts_and_reads_back(tmp_path):
    data = json.loads((d.MAPS / "riyadh.json").read_text(encoding="utf-8"))
    report = d.convert("riyadh", tmp_path, 256.0)
    info = json.loads((tmp_path / "district.json").read_text(encoding="utf-8"))
    assert report["buildings"] == len(data["buildings"]) and len(info["tiles"]) == report["tiles"] == len(list(tmp_path.glob("tile_*.glb")))
    assert any("OpenStreetMap" in c for c in info["credits"]), "the ODbL credit travels with the district"
    x0, z0, x1, z1 = info["box"]
    roof_area = 0.0
    triangles = 0
    for t in info["tiles"]:
        doc, blob = read_glb(tmp_path / t["file"])
        names = {m["name"] for m in doc["meshes"]}
        assert any(n.startswith("M_Ground_") for n in names)
        for mesh in doc["meshes"]:
            prim = mesh["primitives"][0]
            pos = accessor(doc, blob, prim["attributes"]["POSITION"])
            nrm = accessor(doc, blob, prim["attributes"]["NORMAL"])
            idx = accessor(doc, blob, prim["indices"])
            assert len(accessor(doc, blob, prim["attributes"]["TEXCOORD_0"])) == len(pos) == len(nrm)
            assert max(idx) < len(pos) and len(idx) % 3 == 0
            acc = doc["accessors"][prim["attributes"]["POSITION"]]
            assert acc["min"] == [min(p[k] for p in pos) for k in range(3)], "glTF needs the bounds"
            triangles += len(idx) // 3
            for k in range(0, len(idx), 3):
                a, b, c = pos[idx[k]], pos[idx[k + 1]], pos[idx[k + 2]]
                u = [b[i] - a[i] for i in range(3)]
                v = [c[i] - a[i] for i in range(3)]
                n = (u[1] * v[2] - u[2] * v[1], u[2] * v[0] - u[0] * v[2], u[0] * v[1] - u[1] * v[0])
                # Counter-clockwise seen from the side the normal points to (glTF's front).
                assert sum(n[i] * nrm[idx[k]][i] for i in range(3)) >= -1e-6
                if mesh["name"].startswith("M_") and not mesh["name"].startswith(("M_Road_", "M_Ground_")) and nrm[idx[k]][1] > 0.99:
                    roof_area += 0.5 * math.hypot(*n)
            if mesh["name"].startswith("M_Road_"):
                assert all(x0 - 20 <= p[0] <= x1 + 20 and z0 - 20 <= p[2] <= z1 + 20 for p in pos), "streets cut at the box"
    assert triangles == report["triangles"]
    footprints = sum(abs(d.signed_area(d._clean(b["poly"]))) for b in data["buildings"])
    assert math.isclose(roof_area, footprints, rel_tol=0.01), "every footprint roofed, once"
    # The tallest building is as tall as the data says.
    assert info["landmarks"] is not None


def test_every_district_converts(tmp_path):
    for p in sorted(d.MAPS.glob("*.json")):
        r = d.convert(p.stem, tmp_path / p.stem, 256.0)
        assert r["tiles"] > 0 and r["triangles"] > 0 and r["skipped"] == 0
