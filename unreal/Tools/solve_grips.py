"""Closes the player's hands on every weapon and thing he holds, after `sh unreal/Tools/export_weapons.sh`:
    python3 unreal/Tools/solve_grips.py [name ...]
Tools/grips/grips.cpp does the pressing and closing; here is where each hand is asked to go. Writes
Tools/weapon_facts.json (read by Tools/import_weapons.py): each hand's place on the weapon and its
fingers' turns. With names, only those are solved again.

A weapon's space: its right +X, up +Y, its muzzle toward -Z, metres (as exported)."""

import json
import math
import os
import subprocess
import sys

HERE = os.path.dirname(os.path.abspath(__file__))
REPO = os.path.dirname(os.path.dirname(HERE))
EXPORT = os.path.join(REPO, "unreal", "Import", "Weapons")
RULES = os.path.join(REPO, "unreal", "Source", "WorldOfWarriors", "Rules")
TOOL = os.path.join(REPO, "unreal", "Saved", "grips")
KEPT = os.path.join(HERE, "weapon_facts.json")


def unit(v):
    n = math.sqrt(sum(x * x for x in v))
    return [x / n for x in v]


def add(a, b, by=1.0):
    return [x + y * by for x, y in zip(a, b)]


def cross(a, b):
    return [a[1] * b[2] - a[2] * b[1], a[2] * b[0] - a[0] * b[2], a[0] * b[1] - a[1] * b[0]]


def turned(v, axis, degrees):
    c, s = math.cos(math.radians(degrees)), math.sin(math.radians(degrees))
    k = unit(axis)
    d = sum(x * y for x, y in zip(k, v))
    r = cross(k, v)
    return [v[i] * c + r[i] * s + k[i] * d * (1 - c) for i in range(3)]


def ask(name, gun, side, palm, along, face, **more):
    out = ["grip", name, gun, side]
    for word, v in (("palm", palm), ("along", along), ("face", face)):
        out += [word] + ["%.5f" % x for x in v]
    for word, v in more.items():
        if v is True:
            out.append(word)
        elif word == "but":
            for part in v:
                out += [word, part]
        elif isinstance(v, (list, tuple)):
            out += [word] + ["%.5f" % x for x in v]
        else:
            out += [word, str(v)]
    return " ".join(out)


def pistol_grip(gun, top, bottom, half, trigger, **more):
    """The right hand round a grip whose middle line runs from `top` to `bottom` ((y, z) each), `half`
    as wide: the web of the thumb under its back, the first finger on the `trigger` (y, z)."""
    how = dict(low=0.036, yaw=14.0, up=14.0, back=0.004, idle=(0.026, -0.030), idle_x=0.021)
    how.update({k: more.pop(k) for k in list(more) if k in how})
    line = unit([0.0, top[0] - bottom[0], top[1] - bottom[1]])
    ahead = unit([0.0, line[2], -line[1]])
    # The hand comes from behind and a little from the right, the wrist lower than the knuckles.
    along = turned(turned(ahead, [1, 0, 0], how["up"]), [0, 1, 0], how["yaw"])
    face = turned([-1.0, 0.0, 0.0], [0, 1, 0], how["yaw"])
    palm = add(add([half, top[0], top[1]], line, -how["low"]), ahead, -how["back"])
    at = [0.0, trigger[0], trigger[1]]
    idle = [how["idle_x"], trigger[0] + how["idle"][0], trigger[1] + how["idle"][1]]
    more.setdefault("but", []).append("trigger")
    return ask(gun + ".grip", gun, "R", palm, along, face, trigger=at + idle, **more)


def under(name, gun, y, z, x=0.0, along=(0.66, 0.16, -0.73), face=(-0.12, 0.98, 0.12), **more):
    """The left hand flat under a handguard whose underside is at `y`, the fingers up its far side, the
    thumb along the near one."""
    how = dict(thumbto=[-0.25, 0.55, -0.8], open=[-14, 6, 5])
    how.update(more)
    return ask(name, gun, "L", [x, y, z], along, face, **how)


def round_it(name, gun, side, top, bottom, half, low, yaw=12.0, up=10.0, x=0.0, **more):
    """A hand round something standing (a magazine, a grenade), its palm on the hand's own side, the
    fingers round its front."""
    line = unit([0.0, top[0] - bottom[0], top[1] - bottom[1]])
    ahead = unit([0.0, line[2], -line[1]])
    way = 1.0 if side == "R" else -1.0
    along = turned(turned(ahead, [1, 0, 0], up), [0, 1, 0], yaw * way)
    face = turned([-way, 0.0, 0.0], [0, 1, 0], yaw * way)
    return ask(name, gun, side, add([x + way * half, top[0], top[1]], line, -low), along, face, **more)


# The points are read off the models (Tools/export_weapons.sh prints their boxes).
ASKED = [
    pistol_grip("carbine", (-0.003, 0.129), (-0.089, 0.170), 0.0155, (-0.0165, 0.0885), low=0.044),
    under("carbine.fore", "carbine", 0.0268, -0.215),
    pistol_grip("ak47", (0.047, -0.012), (-0.060, 0.016), 0.0145, (0.0365, -0.0635)),
    under("ak47.fore", "ak47", 0.0642, -0.325),
    pistol_grip("mp5", (0.050, -0.024), (-0.032, 0.012), 0.0160, (0.0345, -0.0690), low=0.043),
    under("mp5.fore", "mp5", 0.0915, -0.270),
    pistol_grip("m14", (0.018, -0.020), (-0.038, 0.022), 0.0190, (-0.0215, -0.0710), up=36.0, low=0.030),
    under("m14.fore", "m14", 0.0110, -0.330),
    pistol_grip("m700_scope", (-0.004, 0.017), (-0.066, 0.064), 0.0170, (-0.0310, -0.0395), up=36.0, low=0.032),
    under("m700_scope.fore", "m700_scope", -0.0065, -0.290),
    pistol_grip("lmg", (0.021, -0.008), (-0.053, 0.030), 0.0150, (0.0110, -0.0465)),
    under("lmg.fore", "lmg", 0.0111, -0.330),
    pistol_grip("shotgun", (-0.030, 0.156), (-0.130, 0.188), 0.0166, (-0.0470, 0.0890)),
    under("shotgun.fore", "shotgun", -0.0400, -0.175),
    pistol_grip("m1911", (0.042, -0.010), (-0.053, 0.017),  0.0110, (0.0260, -0.0490),  low=0.054, yaw=34.0, back=0.020, up=20.0, idle=(0.022, -0.026), idle_x=0.012),
    ask("m1911.fore", "m1911", "L", [-0.036, -0.018, -0.016], [0.36, -0.36, -0.86], [0.96, 0.1, 0.27], thumbto=[0.12, 0.05, -0.99],
        **{"with": "m1911.grip"}),
    pistol_grip("mac10", (0.024, 0.003), (-0.050, 0.009), 0.0165, (0.0225, -0.0375), but=["mag"], idle=(0.024, -0.024)),
    ask("mac10.fore", "mac10", "L", [-0.036, -0.020, -0.006], [0.32, -0.42, -0.85], [0.97, 0.1, 0.25], thumbto=[0.1, 0.35, -0.93],
        **{"with": "mac10.grip"}),
    pistol_grip("tec9", (0.046, -0.017), (-0.041, 0.012), 0.0145, (0.0400, -0.0665), low=0.056),
    ask("tec9.fore", "tec9", "L", [-0.018, -0.035, -0.118], [0.30, 0.12, -0.94], [0.95, 0.0, 0.3], thumbto=[0.2, 0.7, -0.6]),

    # The left hand on the magazine (the weapon round it left out: it is held as it comes and goes).
    round_it("carbine.mag", "carbine", "L", (-0.010, 0.017), (-0.130, -0.003), 0.0125, 0.082),
    round_it("ak47.mag", "ak47", "L", (0.040, -0.158), (-0.120, -0.262), 0.0155, 0.085),
    round_it("mp5.mag", "mp5", "L", (0.058, -0.158), (-0.075, -0.231), 0.0137, 0.095),
    round_it("m14.mag", "m14", "L", (-0.012, -0.199), (-0.102, -0.202), 0.0142, 0.052),
    ask("m700_scope.mag", "m700_scope", "L", [-0.004, -0.0185, -0.140], [0.70, 0.30, -0.64], [-0.25, 0.95, 0.15], open=[0, 20, 10], most=[45, 60, 40]),
    ask("lmg.mag", "lmg", "L", [-0.012, -0.0858, -0.115], [0.80, 0.10, -0.58], [-0.10, 0.99, 0.05], open=[-14, 6, 5]),
    round_it("tec9.mag", "tec9", "L", (0.000, -0.1217), (-0.139, -0.1217), 0.0101, 0.090),
    round_it("mac10.mag", "mac10", "L", (-0.045, -0.004), (-0.167, -0.004), 0.0131, 0.070),
    round_it("m1911.mag", "m1911", "L", (0.060, -0.018), (-0.068, 0.027), 0.0083, 0.090, up=20.0, but=["body", "slide", "hammer"]),
    # The palm under it, driving it home.
    ask("m1911.seat", "m1911", "L", [-0.004, -0.0700, 0.022], [0.42, 0.42, -0.80], [0.05, 0.88, 0.47], held=True, open=[18, 28, 18], loose=0.5),
    ask("mac10.seat", "mac10", "L", [0.000, -0.1680, -0.004], [0.42, 0.20, -0.88], [0.05, 0.97, 0.22], held=True, open=[18, 28, 18], loose=0.5),
    # On the cocking handle, the bolt or the slide.
    ask("carbine.handle", "carbine", "L", [-0.030, 0.098, 0.176], [0.62, -0.42, -0.66], [0.25, -0.72, 0.64], held=True, open=[42, 78, 45], loose=0.0, set=[0.2, -0.3, 0.0, 0.5, 0.3]),
    ask("ak47.handle", "ak47", "R", [0.058, 0.126, -0.206], [-0.30, 0.10, -0.95], [-0.80, -0.50, 0.25], held=True, open=[48, 62, 35], loose=0.0, set=[0.4, 0.2, 0.0, 0.35, 0.3]),
    ask("mp5.handle", "mp5", "L", [-0.062, 0.163, -0.268], [0.52, 0.10, -0.85], [0.82, -0.25, 0.50], held=True, open=[40, 80, 50], loose=0.0),
    ask("m14.handle", "m14", "L", [-0.075, 0.062, -0.176], [0.42, 0.05, -0.90], [0.88, -0.22, 0.42], held=True, open=[38, 80, 50], loose=0.0),
    ask("lmg.handle", "lmg", "R", [0.066, 0.102, -0.158], [-0.30, 0.10, -0.95], [-0.80, -0.50, 0.25], held=True, open=[48, 62, 35], loose=0.0, set=[0.4, 0.2, 0.0, 0.35, 0.3]),
    ask("tec9.handle", "tec9", "L", [-0.060, 0.122, -0.098], [0.45, 0.02, -0.89], [0.86, -0.25, 0.44], held=True, open=[38, 80, 50], loose=0.0),
    ask("mac10.handle", "mac10", "L", [-0.012, 0.142, 0.020], [0.70, -0.20, -0.69], [0.05, -0.95, 0.30], held=True, open=[42, 72, 45], loose=0.0),
    ask("m1911.handle", "m1911", "L", [-0.002, 0.0905, 0.004], [0.90, -0.10, -0.42], [0.0, -0.98, 0.18], open=[10, 25, 10], thumbto=[0.0, -0.6, 0.8]),
    ask("m700_scope.handle", "m700_scope", "R", [0.052, 0.012, -0.030], [-0.30, 0.10, -0.95], [-0.80, -0.50, 0.25], held=True, open=[48, 62, 35], loose=0.0, set=[0.4, 0.2, 0.0, 0.35, 0.3]),
    # A shell between the finger ends, held to the loading port.
    ask("shotgun.shell", "shotgun", "L", [-0.012, -0.088, 0.075], [0.40, 0.42, -0.81], [0.10, 0.87, 0.48], open=[10, 20, 10], most=[60, 80, 45], but=["body", "pump"], thumbto=[0.5, 0.75, -0.4], loose=0.6),
    # What else the hands hold, in its own space.
    round_it("frag.hold", "frag", "L", (0.0, 0.0), (-0.05, 0.0), 0.0327, 0.004, yaw=6.0, but=["pin"], thumbto=[0.4, 0.6, -0.7]),
    round_it("smoke.hold", "smoke", "L", (0.0, 0.0), (-0.05, 0.0), 0.0290, 0.000, yaw=6.0, but=["pin"], thumbto=[0.4, 0.6, -0.7]),
    round_it("flash.hold", "flash", "L", (0.0, 0.0), (-0.05, 0.0), 0.0215, 0.000, yaw=6.0, but=["pin"], thumbto=[0.4, 0.6, -0.7]),
    round_it("bandage.hold", "bandage", "R", (0.036, 0.0), (-0.036, 0.0), 0.0215, 0.036, up=0.0, but=["wound", "tail"]),
    round_it("injector.hold", "injector", "R", (0.086, 0.0), (0.0, 0.0), 0.0145, 0.046, up=0.0),
    round_it("bottle.hold", "bottle", "R", (0.04, 0.0), (-0.04, 0.0), 0.0240, 0.050, up=0.0),
    # Closed on nothing: a fist, a hand at rest.
    ask("fist.r", "frag", "R", [0.5, 0, 0], [0, 0, -1], [-1, 0, 0], held=True, open=[82, 98, 62], loose=0.0, thumb="over"),
    ask("fist.l", "frag", "L", [0.5, 0, 0], [0, 0, -1], [1, 0, 0], held=True, open=[82, 98, 62], loose=0.0, thumb="over"),
    ask("ease.r", "frag", "R", [0.5, 0, 0], [0, 0, -1], [-1, 0, 0], held=True, open=[22, 34, 20], loose=0.0, thumb="rest", spread=2.5),
    ask("ease.l", "frag", "L", [0.5, 0, 0], [0, 0, -1], [1, 0, 0], held=True, open=[22, 34, 20], loose=0.0, thumb="rest", spread=2.5),
]
# What the game is told of each weapon besides (Wow::Arms::Book).
FACTS = ("kind", "muzzle", "sight", "mag", "trigger", "eject", "parts")
# The scoped rifle is held as the plain one.
SAME = {"m14_scope": "m14"}


def solve(names):
    subprocess.run(["clang++", "-std=c++20", "-O2", "-I", RULES, os.path.join(HERE, "grips", "grips.cpp"), "-o", TOOL], check=True)
    with open(os.path.join(EXPORT, "weapons.json"), encoding="utf-8") as f:
        said = json.load(f)
    with open(os.path.join(EXPORT, "bones.txt"), "w", encoding="utf-8") as f:
        for b in said["arms"]["bones"]:
            f.write(" ".join([b["name"], str(b["parent"])] + ["%.7f" % x for k in ("at", "x", "y", "z", "end") for x in b[k]]) + "\n")
    want = [a for a in ASKED if not names or any(a.split()[1].startswith(n) for n in names)]
    asked, found = os.path.join(EXPORT, "asked.txt"), os.path.join(EXPORT, "found.txt")
    with open(asked, "w", encoding="utf-8") as f:
        f.write("\n".join(want) + "\n")
    subprocess.run([TOOL, EXPORT, asked, found], check=True)
    kept = {}
    if names and os.path.exists(KEPT):
        with open(KEPT, encoding="utf-8") as f:
            kept = json.load(f)["grips"]
    with open(found, encoding="utf-8") as f:
        for line in f:
            p = line.split()
            v = [round(float(x), 5) for x in p[2:]]
            kept[p[0]] = {"side": p[1], "at": v[0:3], "turn": v[3:7], "fingers": [v[7 + i * 4:11 + i * 4] for i in range(15)]}
    for gun, other in SAME.items():
        for name in [n for n in kept if n.split(".")[0] == other]:
            kept[gun + "." + name.split(".")[1]] = kept[name]
    def short(v):
        return round(v, 5) if isinstance(v, float) else [short(x) for x in v] if isinstance(v, list) else v
    guns = {k: {n: short(v) for n, v in g.items() if n in FACTS or n.endswith("_box")} for k, g in said["guns"].items()}
    bones = [{n: short(b[n]) for n in ("name", "parent", "at", "x", "y", "z")} for b in said["arms"]["bones"]]
    lines = ['"guns": {\n%s\n}' % ",\n".join('"%s": %s' % (k, json.dumps(guns[k])) for k in sorted(guns)),
             '"arms": {"bones": [\n%s\n]}' % ",\n".join(json.dumps(b) for b in bones),
             '"grips": {\n%s\n}' % ",\n".join('"%s": %s' % (k, json.dumps(kept[k])) for k in sorted(kept))]
    with open(KEPT, "w", encoding="utf-8") as f:
        f.write("{\n" + ",\n".join(lines) + "\n}\n")


if __name__ == "__main__":
    solve(sys.argv[1:])
