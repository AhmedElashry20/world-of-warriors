"""The game's own cars (assets/vehicles/own), dressed as each city drives them: Cairo's black-and-white taxi and its
microbus with a loaded roof, the yellow taxis of Damascus, Amman and Khartoum, the Gulf's pickup under its load."""

import array
import json
import math
import os
import random
import struct

from kit import TAU, Shape, add, at, rgb, shade
from market import GALV, IRON, crate, full_sack, gas

HOME = os.path.join(os.path.dirname(os.path.abspath(__file__)), "..", "..", "..", "assets", "vehicles", "own")


def glb(name):
    """The near parts of a car: [(its place in the file's order: places, normals, uv, faces, "Body" | "Glass")]."""
    with open(os.path.join(HOME, name, name + ".glb"), "rb") as f:
        b = f.read()
    n = struct.unpack("<I", b[12:16])[0]
    j, data = json.loads(b[20:20 + n]), b[28 + n:]

    def rows(k):
        a = j["accessors"][k]
        v = j["bufferViews"][a["bufferView"]]
        start = v.get("byteOffset", 0) + a.get("byteOffset", 0)
        kind, wide = {5123: ("H", 2), 5125: ("I", 4), 5126: ("f", 4)}[a["componentType"]]
        many = {"SCALAR": 1, "VEC2": 2, "VEC3": 3, "VEC4": 4}[a["type"]]
        assert v.get("byteStride", 0) in (0, wide * many)
        x = array.array(kind)
        x.frombytes(data[start:start + a["count"] * many * wide])
        return [tuple(x[i:i + many]) for i in range(0, len(x), many)] if many > 1 else list(x)

    out = []
    for node in j["nodes"]:
        if "mesh" not in node or not node.get("name", "").startswith("near"):
            continue
        for p in j["meshes"][node["mesh"]]["primitives"]:
            a = p["attributes"]
            out.append((rows(a["POSITION"]), rows(a["NORMAL"]), rows(a["TEXCOORD_0"]), rows(p["indices"]), j["materials"][p["material"]]["name"]))
    return out


def car(name, called=None):
    """A car as a shape: its body in the instance's paint (material `car_<name>`), its glass dark. It looks along +z."""
    s = Shape(called or name, "metal")
    for v, n, uv, faces, part in glb(name):
        s.of("car_" + name if part == "Body" else "glass", (1, 1, 1) if part == "Body" else "#0c0e10", 1.0)
        base = None
        for p, d, t in zip(v, n, uv):
            k = s.corner(p, d, t, sway=0.0)
            base = k if base is None else base
        s.sections[s.mat].i += [base + k for k in faces]
    lo, hi = s.bounds()
    w, h, d = hi[0] - lo[0], hi[1], hi[2] - lo[2]
    s.size = (w, h, d)
    if name in ("sedan", "classic"):
        s.stop((0, 0.52, 0), (w * 0.94, 0.72, d * 0.97)).stop((0, h * 0.8, -0.12 if name == "sedan" else 0.0), (w * 0.76, h * 0.4, d * 0.46))
    elif name == "minibus":
        s.stop((0, 0.2 + (h - 0.2) / 2, -0.12), (w * 0.93, h - 0.24, d * 0.9)).stop((0, 0.6, 0), (w * 0.93, 0.7, d * 0.97))
    else:
        s.stop((0, 0.62, 0), (w * 0.92, 0.8, d * 0.97)).stop((0, h * 0.8, 0.15), (w * 0.76, h * 0.4, d * 0.36))
    return s


def roof(s, name):
    """The height of the roof, and where its middle is."""
    return {"sedan": (1.45, -0.1), "classic": (1.49, 0.0), "minibus": (2.07, -0.1), "pickup": (1.69, 0.12)}[name]


def rack(s, y, z, w, d):
    s.of("metal", "#5a5a56")
    for x in (-w / 2, w / 2):
        s.pole((x, y + 0.13, z - d / 2), (x, y + 0.13, z + d / 2), 0.012, 6)
        for q in (-0.42, 0, 0.42):
            s.pole((x, y - 0.03, z + q * d), (x, y + 0.13, z + q * d), 0.011, 6)
    for i in range(6):
        q = z - d / 2 + d * i / 5
        s.pole((-w / 2, y + 0.07 if 0 < i < 5 else y + 0.13, q), (w / 2, y + 0.07 if 0 < i < 5 else y + 0.13, q), 0.01, 6)


def taxi_lamp(s, y, z, col, light="#ffe08a"):
    s.of("plastic", col)
    s.box((0, y + 0.02, z), (0.34, 0.03, 0.14), 0.006)
    s.of("glow", light)
    s.box((0, y + 0.1, z), (0.3, 0.13, 0.11), 0.03)


def taxi_cairo():
    """White, a chequered band along its sides, its roof rack with a suitcase and a rug."""
    s = car("classic", "taxi_cairo")
    w = s.size[0]
    for sx in (-1, 1):
        for i in range(22):
            for j in range(2):
                s.of("paint", "#15161a" if (i + j) % 2 else "#e8e8e4")
                s.box((sx * (w / 2 - 0.036), 0.66 + j * 0.055, -1.0 + i * 0.09), (0.006, 0.055, 0.09), 0.0)
    y, z = roof(s, "classic")
    rack(s, y - 0.01, z + 0.05, 1.1, 1.3)
    taxi_lamp(s, y + 0.0, 0.72, "#15161a")
    s.of("leather", "#6a3a20")
    s.box((-0.12, y + 0.2, -0.05), (0.72, 0.22, 0.5), 0.03)
    s.of("metal", GALV)
    s.box((-0.12, y + 0.2, 0.203), (0.1, 0.04, 0.015), 0.004)
    s.of("carpet_plain", "#8a2a2a")
    s.pole((0.38, y + 0.18, -0.5), (0.38, y + 0.18, 0.55), 0.09, 12)
    return s


def taxi_yellow():
    """The yellow taxi of Damascus, Amman and Khartoum."""
    s = car("sedan", "taxi_yellow")
    y, z = roof(s, "sedan")
    taxi_lamp(s, y - 0.01, z + 0.25, "#15161a", "#fff0b0")
    for sx in (-1, 1):
        for i in range(16):
            s.of("paint", "#15161a" if i % 2 else "#e8c020")
            s.box((sx * (s.size[0] / 2 - 0.066), 0.79, -0.9 + i * 0.11), (0.006, 0.05, 0.11), 0.0)
    return s


def taxi_gulf():
    """The Gulf's cream taxi with its coloured roof."""
    s = car("sedan", "taxi_gulf")
    y, z = roof(s, "sedan")
    taxi_lamp(s, y - 0.01, z + 0.25, "#a82018", "#ffffff")
    return s


def microbus():
    """Cairo's microbus: a rack piled with sacks, crates and a water tank under a net of rope."""
    s = car("minibus", "microbus")
    r = random.Random(7300)
    y, z = roof(s, "minibus")
    rack(s, y - 0.02, z, 1.25, 3.2)
    y += 0.09
    for i in range(3):
        full_sack(s, (-0.25 + r.uniform(-0.05, 0.05), y, -1.2 + i * 0.5), r, 0.9, 0.46, yaw=r.uniform(-10, 10))
    crate(s, (0.0, y, 0.55), 0.52, 0.38, 0.29, r)
    crate(s, (0.02, y + 0.29, 0.55), 0.52, 0.38, 0.29, r)
    s.of("plastic", "#2f6ab0")
    s.pole((0.3, y + 0.2, 0.95), (0.3, y + 0.2, 1.5), 0.2, 16)
    s.of("sack", "#c8b890")
    for q in (-1.3, -0.8, -0.3, 0.45, 1.2):
        s.tube([(-0.62, y + 0.02, q), (-0.35, y + 0.42, q + 0.03), (0.1, y + 0.5 if q > 0 else y + 0.33, q), (0.45, y + 0.38, q - 0.04), (0.62, y + 0.02, q)], 0.007, 5)
    for sx in (-1, 1):
        s.of("paint", "#2f6ab0")
        s.box((sx * (s.size[0] / 2 - 0.05), 0.94, -0.2), (0.006, 0.09, 3.2), 0.0)
        s.of("paint", "#c83a2a")
        s.box((sx * (s.size[0] / 2 - 0.05), 0.86, -0.2), (0.006, 0.03, 3.2), 0.0)
    return s


def pickup_loaded(k):
    """The pickup with its load: 0 gas bottles, 1 sacks and crates, 2 watermelons."""
    from market import melon
    s = car("pickup", "pickup_load_%d" % k)
    r = random.Random(7400 + k)
    y = 0.72
    if k == 0:
        for i in range(4):
            for j in range(5):
                gas(s, ((i - 1.5) * 0.33, y, -2.2 + j * 0.33), r.choice(("#2f6fa0", "#3a7a5a", "#9a9a94")), r)
    elif k == 1:
        for i in range(2):
            for j in range(3):
                full_sack(s, ((i - 0.5) * 0.62, y, -2.15 + j * 0.44), r, 0.66, 0.44, yaw=90 + r.uniform(-8, 8))
        for i in range(2):
            crate(s, ((i - 0.5) * 0.6, y + 0.22, -1.9), 0.52, 0.38, 0.29, r)
        for i in range(2):
            full_sack(s, ((i - 0.5) * 0.5, y + 0.21, -1.35), r, 0.66, 0.44, yaw=r.uniform(-20, 20))
    else:
        for i in range(5):
            for j in range(6):
                for q in range(2):
                    if q and not (0 < i < 4 and 0 < j < 5):
                        continue
                    m = r.uniform(0.11, 0.14)
                    melon(s, ((i - 2) * 0.26, y + m + q * 0.19, -2.25 + j * 0.27), m, r)
    return s


def make():
    out = [car("sedan"), car("classic"), car("minibus"), car("pickup"), taxi_cairo(), taxi_yellow(), taxi_gulf(), microbus()] + [pickup_loaded(k) for k in range(3)]
    return out
