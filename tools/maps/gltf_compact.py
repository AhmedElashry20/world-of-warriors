"""Makes an exported city .glb smaller without changing what it draws:
- drops TANGENT (Unreal and most importers build their own from the normals and UVs);
- stores COLOR_0 as normalized 8-bit (glTF allows it; the colours are tints, 8 bits are plenty);
- writes only the buffer views still used.

    python3 tools/maps/gltf_compact.py in.glb [out.glb]      (out defaults to in, replaced)

Standard library only.
"""

from __future__ import annotations

import json
import pathlib
import struct
import sys

COMPONENTS = {"SCALAR": 1, "VEC2": 2, "VEC3": 3, "VEC4": 4, "MAT4": 16}
SIZES = {5120: 1, 5121: 1, 5122: 2, 5123: 2, 5125: 4, 5126: 4}
FORMATS = {5120: "b", 5121: "B", 5122: "h", 5123: "H", 5125: "I", 5126: "f"}


def read(path: pathlib.Path) -> tuple[dict, bytes]:
    b = path.read_bytes()
    magic, _, _ = struct.unpack("<III", b[:12])
    if magic != 0x46546C67:
        raise ValueError("not a .glb")
    jlen = struct.unpack("<I", b[12:16])[0]
    doc = json.loads(b[20:20 + jlen])
    blen = struct.unpack("<I", b[20 + jlen:24 + jlen])[0]
    return doc, b[28 + jlen:28 + jlen + blen]


def accessor_bytes(doc: dict, blob: bytes, i: int) -> bytes:
    """An accessor's values, packed tightly."""
    a = doc["accessors"][i]
    v = doc["bufferViews"][a["bufferView"]]
    width = COMPONENTS[a["type"]] * SIZES[a["componentType"]]
    stride = v.get("byteStride", width)
    start = v.get("byteOffset", 0) + a.get("byteOffset", 0)
    if stride == width:
        return blob[start:start + width * a["count"]]
    return b"".join(blob[start + k * stride:start + k * stride + width] for k in range(a["count"]))


def compact(src: pathlib.Path, dst: pathlib.Path) -> dict:
    doc, blob = read(src)
    before = len(blob)
    dropped = colours = 0
    for m in doc.get("meshes", []):
        for p in m["primitives"]:
            if "TANGENT" in p["attributes"]:
                del p["attributes"]["TANGENT"]
                dropped += 1
            c = p["attributes"].get("COLOR_0")
            if c is not None and doc["accessors"][c]["componentType"] == 5126:
                a = doc["accessors"][c]
                n = COMPONENTS[a["type"]] * a["count"]
                vals = struct.unpack(f"<{n}f", accessor_bytes(doc, blob, c))
                q = bytes(max(0, min(255, round(x * 255))) for x in vals)
                doc["accessors"].append({"componentType": 5121, "normalized": True, "count": a["count"], "type": a["type"],
                                         "_data": q})
                p["attributes"]["COLOR_0"] = len(doc["accessors"]) - 1
                colours += 1
    # Rebuild the buffer from the accessors and images still in use.
    used_acc = set()
    for m in doc.get("meshes", []):
        for p in m["primitives"]:
            used_acc.update(p["attributes"].values())
            if "indices" in p:
                used_acc.add(p["indices"])
            for t in p.get("targets", []):
                used_acc.update(t.values())
    for s in doc.get("skins", []):
        if "inverseBindMatrices" in s:
            used_acc.add(s["inverseBindMatrices"])
    for an in doc.get("animations", []):
        for smp in an["samplers"]:
            used_acc.update((smp["input"], smp["output"]))
    # (Instancing extensions keep their accessors too.)
    for nd in doc.get("nodes", []):
        for attr in nd.get("extensions", {}).get("EXT_mesh_gpu_instancing", {}).get("attributes", {}).values():
            used_acc.add(attr)
    out = bytearray()
    views: list[dict] = []
    remap: dict[int, int] = {}
    accessors: list[dict] = []

    def put(data: bytes, target: int | None) -> int:
        while len(out) % 4:
            out.append(0)
        v = {"buffer": 0, "byteOffset": len(out), "byteLength": len(data)}
        if target:
            v["target"] = target
        views.append(v)
        out.extend(data)
        return len(views) - 1

    for i, a in enumerate(doc["accessors"]):
        if i not in used_acc:
            continue
        data = a.pop("_data", None)
        if data is None:
            data = accessor_bytes(doc, blob, i)
        old_view = doc["bufferViews"][a["bufferView"]] if "bufferView" in a else {}
        a = {k: v for k, v in a.items() if k not in ("bufferView", "byteOffset")}
        a["bufferView"] = put(data, old_view.get("target", 34963 if a["type"] == "SCALAR" and a["componentType"] in (5123, 5125) else 34962))
        remap[i] = len(accessors)
        accessors.append(a)
    for img in doc.get("images", []):
        if "bufferView" in img:
            v = doc["bufferViews"][img["bufferView"]]
            img["bufferView"] = put(blob[v.get("byteOffset", 0):v.get("byteOffset", 0) + v["byteLength"]], None)
    for m in doc.get("meshes", []):
        for p in m["primitives"]:
            p["attributes"] = {k: remap[v] for k, v in p["attributes"].items()}
            if "indices" in p:
                p["indices"] = remap[p["indices"]]
            p["targets"] = [{k: remap[v] for k, v in t.items()} for t in p.get("targets", [])] or None
            if p["targets"] is None:
                del p["targets"]
    for s in doc.get("skins", []):
        if "inverseBindMatrices" in s:
            s["inverseBindMatrices"] = remap[s["inverseBindMatrices"]]
    for an in doc.get("animations", []):
        for smp in an["samplers"]:
            smp["input"], smp["output"] = remap[smp["input"]], remap[smp["output"]]
    for nd in doc.get("nodes", []):
        inst = nd.get("extensions", {}).get("EXT_mesh_gpu_instancing", {}).get("attributes")
        if inst:
            for k in inst:
                inst[k] = remap[inst[k]]
    while len(out) % 4:
        out.append(0)
    doc["accessors"], doc["bufferViews"] = accessors, views
    doc["buffers"] = [{"byteLength": len(out)}]
    js = json.dumps(doc, separators=(",", ":")).encode()
    js += b" " * (-len(js) % 4)
    dst.write_bytes(struct.pack("<III", 0x46546C67, 2, 28 + len(js) + len(out)) + struct.pack("<II", len(js), 0x4E4F534A) + js
                    + struct.pack("<II", len(out), 0x004E4942) + bytes(out))
    return {"tangents_dropped": dropped, "colours_8bit": colours, "buffer_before": before, "buffer_after": len(out)}


if __name__ == "__main__":
    if len(sys.argv) < 2:
        sys.exit(__doc__)
    src = pathlib.Path(sys.argv[1])
    r = compact(src, pathlib.Path(sys.argv[2]) if len(sys.argv) > 2 else src)
    print(f"{src.name}: {r['tangents_dropped']} tangent sets dropped, {r['colours_8bit']} colour sets to 8-bit, "
          f"{r['buffer_before'] / 1e6:.1f} MB -> {r['buffer_after'] / 1e6:.1f} MB")
