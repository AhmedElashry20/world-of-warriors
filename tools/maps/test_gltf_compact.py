"""Tests of gltf_compact.py:  python3 -m pytest tools/maps/test_gltf_compact.py -q"""

from __future__ import annotations

import json
import pathlib
import struct
import sys

sys.path.insert(0, str(pathlib.Path(__file__).resolve().parent))

import gltf_compact as g  # noqa: E402


def make_glb(path: pathlib.Path) -> None:
    """One triangle with a tangent, float colours and an image, the way Godot's exporter writes them."""
    pos = [(0, 0, 0), (1, 0, 0), (0, 0, 1)]
    nrm = [(0, 1, 0)] * 3
    tan = [(1, 0, 0, 1)] * 3
    col = [(1.0, 0.5, 0.0, 1.0), (0.2, 0.4, 0.6, 1.0), (0.0, 0.0, 0.0, 0.0)]
    img = b"\xff\xd8fakejpeg\xff\xd9"
    blob = bytearray()
    views, accs = [], []

    def add(data: bytes, comp: int, count: int, typ: str, extra=None) -> int:
        while len(blob) % 4:
            blob.append(0)
        views.append({"buffer": 0, "byteOffset": len(blob), "byteLength": len(data)})
        blob.extend(data)
        a = {"bufferView": len(views) - 1, "componentType": comp, "count": count, "type": typ}
        a.update(extra or {})
        accs.append(a)
        return len(accs) - 1

    p = add(struct.pack("<9f", *[c for v in pos for c in v]), 5126, 3, "VEC3", {"min": [0, 0, 0], "max": [1, 0, 1]})
    n = add(struct.pack("<9f", *[c for v in nrm for c in v]), 5126, 3, "VEC3")
    t = add(struct.pack("<12f", *[c for v in tan for c in v]), 5126, 3, "VEC4")
    c = add(struct.pack("<12f", *[x for v in col for x in v]), 5126, 3, "VEC4")
    i = add(struct.pack("<3I", 0, 1, 2), 5125, 3, "SCALAR")
    while len(blob) % 4:
        blob.append(0)
    views.append({"buffer": 0, "byteOffset": len(blob), "byteLength": len(img)})
    blob.extend(img)
    while len(blob) % 4:
        blob.append(0)
    doc = {"asset": {"version": "2.0"}, "scene": 0, "scenes": [{"nodes": [0]}], "nodes": [{"mesh": 0}],
           "meshes": [{"primitives": [{"attributes": {"POSITION": p, "NORMAL": n, "TANGENT": t, "COLOR_0": c}, "indices": i}]}],
           "images": [{"bufferView": len(views) - 1, "mimeType": "image/jpeg"}], "accessors": accs, "bufferViews": views,
           "buffers": [{"byteLength": len(blob)}]}
    js = json.dumps(doc).encode()
    js += b" " * (-len(js) % 4)
    path.write_bytes(struct.pack("<III", 0x46546C67, 2, 28 + len(js) + len(blob)) + struct.pack("<II", len(js), 0x4E4F534A) + js
                     + struct.pack("<II", len(blob), 0x004E4942) + bytes(blob))


def test_compact_keeps_the_drawing(tmp_path):
    src, dst = tmp_path / "in.glb", tmp_path / "out.glb"
    make_glb(src)
    r = g.compact(src, dst)
    assert r["tangents_dropped"] == 1 and r["colours_8bit"] == 1 and r["buffer_after"] < r["buffer_before"]
    doc, blob = g.read(dst)
    prim = doc["meshes"][0]["primitives"][0]
    assert set(prim["attributes"]) == {"POSITION", "NORMAL", "COLOR_0"}
    pos = struct.unpack("<9f", g.accessor_bytes(doc, blob, prim["attributes"]["POSITION"]))
    assert pos == (0, 0, 0, 1, 0, 0, 0, 0, 1)
    assert doc["accessors"][prim["attributes"]["POSITION"]]["max"] == [1, 0, 1]
    ca = doc["accessors"][prim["attributes"]["COLOR_0"]]
    assert ca["componentType"] == 5121 and ca["normalized"] is True
    assert list(g.accessor_bytes(doc, blob, prim["attributes"]["COLOR_0"])) == [255, 128, 0, 255, 51, 102, 153, 255, 0, 0, 0, 0]
    assert struct.unpack("<3I", g.accessor_bytes(doc, blob, prim["indices"])) == (0, 1, 2)
    v = doc["bufferViews"][doc["images"][0]["bufferView"]]
    assert blob[v["byteOffset"]:v["byteOffset"] + v["byteLength"]] == b"\xff\xd8fakejpeg\xff\xd9", "images kept as they were"
    assert all(view["byteOffset"] % 4 == 0 for view in doc["bufferViews"])
    assert len(dst.read_bytes()) == struct.unpack("<III", dst.read_bytes()[:12])[2]
