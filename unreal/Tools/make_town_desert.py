"""Makes the open desert round Najd's walled town: dunes to walk over and lie behind, from the edge of
the town's own ground out, with the caravans' tracks left flat to its four gates; and says where its
boulders, palm groves, ruined farms and heaps go and where one can stand.
    python3 unreal/Tools/make_town_desert.py          (plain Python, about a minute; after export_city.sh town)
Writes TownDunes.gltf, TownFar.gltf and TownDesert.json to unreal/Import/Desert; import_city.py town brings
them in (import_town_desert.py). All of it is our own work."""

import json
import math
import os
import random

import make_desert as d

EDGE = 130.0         # the town's own ground ends here (metres from its middle, each way)
PLAY = 300.0         # the match's
NEAR, FAR = 330.0, 1050.0
TOWN = os.path.join(d.REPO, "unreal", "Import", "Cities", "town", "city.json")


def edge_of(rim, x, z):
    """The town's ground at its rim, towards (x, z). `rim`: a height a metre along its four sides."""
    r = max(abs(x), abs(z))
    x, z = x * EDGE / r, z * EDGE / r
    side = 0 if z <= -EDGE + 1e-6 else 1 if x >= EDGE - 1e-6 else 2 if z >= EDGE - 1e-6 else 3
    t = (x if side in (0, 2) else z) + EDGE
    k = min(int(t), len(rim[side]) - 2)
    return rim[side][k] + (rim[side][k + 1] - rim[side][k]) * (t - k)


def dunes(x, z, fields):
    """Crests across the north wind, a long climb and a short slip face no steeper than sand lies."""
    u, w = z * 0.94 + x * 0.34 + 34 * d.fbm(x / 160, z / 160, 3), x * 0.94 - z * 0.34
    total = 0.0
    for length, high, k in fields:
        s = (u + k + 0.16 * length * d.noise(w / (length * 0.9), k)) / length
        s -= math.floor(s)
        total += high * d.smooth(0.0, 1.0, s / 0.72 if s < 0.72 else (1 - s) / 0.28) * (0.75 + 0.8 * d.noise(w / (length * 1.7) + k, u / (length * 2.5)))
    return max(0.0, total)


def height(rim, x, z):
    r = max(abs(x), abs(z))
    y = 1.4 + 2.4 * d.fbm(x / 150, z / 150, 3)
    # Past the match the dunes grow to hills; at the end they sink under the plain.
    y += dunes(x, z, ((64.0, 5.6, 0.0), (22.0, 0.8, 40.0))) * (0.15 + 0.85 * d.smooth(6.0, 30.0, min(abs(x), abs(z))))
    big = d.smooth(300.0, 560.0, r)
    if big > 0:
        y += big * dunes(x, z, ((230.0, 19.0, 70.0),))
    y = edge_of(rim, x, z) + (y - edge_of(rim, x, z)) * d.smooth(EDGE, EDGE + 42.0, r)
    return y * d.smooth(FAR, FAR - 260.0, r) - 1.0 * d.smooth(FAR - 260.0, FAR, r)


def sheet(name, rim, inner, outer, step, down=0.0):
    """The ground from `inner` to `outer` metres from the middle, a square with a square hole."""
    n = round(2 * outer / step)
    at, v, faces = {}, [], []

    def point(i, j):
        if (i, j) not in at:
            x, z = -outer + i * step, -outer + j * step
            at[i, j] = len(v)
            v.append((x, (height(rim, x, z) if max(abs(x), abs(z)) >= EDGE else 0.0) - down, z))
        return at[i, j]

    for i in range(n):
        for j in range(n):
            mx, mz = -outer + (i + 0.5) * step, -outer + (j + 0.5) * step
            if max(abs(mx), abs(mz)) > inner:
                a, b, c, e = point(i, j), point(i + 1, j), point(i + 1, j + 1), point(i, j + 1)
                faces += [(a, c, b), (a, e, c)]
    if d.up(v, faces[0]) < 0:
        faces = [(a, c, b) for a, b, c in faces]
    d.write(name, v, faces)


def things(rim):
    rand = random.Random(1744)      # (the first Saudi state's year)
    ground = lambda x, z: height(rim, x, z)
    slope = lambda x, z: math.hypot(ground(x + 1, z) - ground(x - 1, z), ground(x, z + 1) - ground(x, z - 1)) / 2
    out = {k: [] for k in ("stand", "boulders", "palms", "walls", "heaps", "plants", "loot")}
    taken = []

    def free(x, z, room):
        return all(math.hypot(x - a, z - b) > room + c for a, b, c in taken)

    def low(tries, room, inner=150.0, outer=PLAY - 20):
        """A hollow between the dunes, off the tracks."""
        best = None
        for _ in range(tries):
            x, z = rand.uniform(-outer, outer), rand.uniform(-outer, outer)
            if inner < max(abs(x), abs(z)) and min(abs(x), abs(z)) > 14 and free(x, z, room) and slope(x, z) < 0.16:
                if best is None or ground(x, z) < best[0]:
                    best = (ground(x, z), x, z)
        return best and best[1:]

    # Farms left to fall down: a yard of worn mud walls with gaps in it, some with a grove beside.
    for k in range(13):
        at = low(60, 26)
        if not at:
            continue
        taken.append((*at, 18.0))
        turn = rand.uniform(0, math.pi)
        c, s = math.cos(turn), math.sin(turn)
        nx, nz = rand.randint(3, 5), rand.randint(2, 4)
        for i, (px, pz, along) in enumerate([(q - (nx - 1) / 2, e * nz / 2, 0) for q in range(nx) for e in (-1, 1)] + [(e * nx / 2, q - (nz - 1) / 2, 1) for q in range(nz) for e in (-1, 1)]):
            if rand.random() < 0.28:
                continue
            u, w = px * 2.9, pz * 2.9
            x, z = at[0] + u * c - w * s, at[1] + u * s + w * c
            out["walls"].append([x, ground(x, z), z, turn + along * math.pi / 2, rand.uniform(0.95, 1.7)])
        out["loot"] += [[at[0] + a, ground(at[0] + a, at[1] + b) + 0.1, at[1] + b] for a, b in ((-1.6, 0.8), (1.4, -0.9), (0.2, 1.7))]
        for _ in range(rand.randint(1, 3)):
            a, r = rand.uniform(0, 2 * math.pi), rand.uniform(7, 12)
            x, z = at[0] + math.cos(a) * r, at[1] + math.sin(a) * r
            out["heaps"].append([x, ground(x, z), z, rand.uniform(0, 6.28), rand.uniform(0.9, 1.3)])
        if k % 2 == 0:
            for _ in range(rand.randint(6, 12)):
                a, r = rand.uniform(0, 2 * math.pi), rand.uniform(10, 21)
                x, z = at[0] + math.cos(a) * r, at[1] + math.sin(a) * r
                out["palms"].append([x, ground(x, z) - 0.1, z, rand.uniform(0.85, 1.25)])
    # Rocks in twos and threes: something to run to every few seconds.
    for _ in range(105):
        at = low(3, 7, EDGE + 14)
        if not at:
            continue
        taken.append((*at, 3.0))
        for _ in range(rand.randint(1, 4)):
            x, z = at[0] + rand.gauss(0, 1.8), at[1] + rand.gauss(0, 1.8)
            out["boulders"].append([x, ground(x, z), z, rand.uniform(0, 360), rand.triangular(0.4, 1.7, 0.8)])
    # Tufts and bushes in the hollows and by the tracks; and past the match, where they only are seen.
    for _ in range(5200):
        x, z = rand.uniform(-470, 470), rand.uniform(-470, 470)
        if max(abs(x), abs(z)) > EDGE + 3 and slope(x, z) < 0.22 and d.noise(x / 26, z / 26) > -0.05:
            out["plants"].append([x, ground(x, z), z, rand.uniform(0, 360), rand.uniform(0.6, 1.5)])
    step = 13.0
    n = int(PLAY / step)
    for i in range(-n, n + 1):
        for j in range(-n, n + 1):
            x, z = i * step + rand.uniform(-3, 3), j * step + rand.uniform(-3, 3)
            if EDGE + 3 < max(abs(x), abs(z)) < PLAY - 8 and slope(x, z) < 0.35:
                out["stand"].append([x, ground(x, z), z])
    return {k: [[round(q, 3) for q in p] for p in v] for k, v in out.items()}


if __name__ == "__main__":
    with open(TOWN, encoding="utf-8") as f:
        rim = json.load(f)["rim"]
    sheet("TownDunes", rim, EDGE, NEAR, 2.5)
    # (Coarser, and a hand lower where the two overlap.)
    sheet("TownFar", rim, NEAR - 10.0, FAR, 10.0, 0.35)
    made = things(rim)
    with open(os.path.join(d.OUT, "TownDesert.json"), "w") as f:
        json.dump(dict(made, play=PLAY), f)
    print("the town's desert: " + ", ".join("%d %s" % (len(v), k) for k, v in made.items()))
