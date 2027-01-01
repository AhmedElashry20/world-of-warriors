#!/usr/bin/env python3
"""What the server and each client of a network trial held, side by side (Tools/net_test.sh).

Reads the files of one run (Source/WorldOfWarriors/Tests/WowNetTrial.cpp) and prints: how far behind the
server each client draws the others and how far off the path; how often a body was put right; the shots
each shooter saw land against what the server decided; health, rounds, weapon and score once the
line has had time; what each side sent. Usage: net_table.py <folder> [--json file]
"""
import bisect
import glob
import json
import math
import os
import sys
from collections import defaultdict


def read(folder):
    """{process: [(kind, clock, [fields])]}, a process's files one after the other."""
    out = defaultdict(list)
    for path in sorted(glob.glob(os.path.join(folder, "*.tsv")), key=lambda p: (p.rsplit("_", 1)[0], int(p.rsplit("_", 1)[1][:-4]))):
        who = os.path.basename(path).rsplit("_", 1)[0]
        with open(path, encoding="utf-8", errors="replace") as f:
            for line in f:
                part = line.rstrip("\n").split("\t")
                if len(part) >= 3 and line.endswith("\n"):
                    out[who].append((part[0], float(part[1]), part[2:]))
    return out


class Path:
    """One body's places by the server's clock."""

    def __init__(self):
        self.t, self.p = [], []

    def add(self, t, p):
        self.t.append(t)
        self.p.append(p)

    def at(self, t):
        i = bisect.bisect_left(self.t, t)
        if i == 0 or i >= len(self.t):
            return None
        a, b = self.t[i - 1], self.t[i]
        if b - a > 0.25:
            return None
        k = (t - a) / (b - a) if b > a else 0.0
        return tuple(x + (y - x) * k for x, y in zip(self.p[i - 1], self.p[i]))

    def moving(self, t, over=60.0):
        a, b = self.at(t - 0.1), self.at(t)
        return a is not None and b is not None and math.dist(a[:2], b[:2]) * 10.0 > over


def pct(values, q):
    if not values:
        return float("nan")
    v = sorted(values)
    return v[min(len(v) - 1, int(q * len(v)))]


def steps(rows):
    return [(t, f[0]) for k, t, f in rows if k == "STEP"]


def step_at(marks, t):
    now = "-"
    for at, name in marks:
        if at > t:
            break
        now = name
    return now


def main():
    folder = sys.argv[1]
    runs = read(folder)
    server = runs.get("server", [])
    clients = sorted(k for k in runs if k != "server")
    if not server or not clients:
        print("nothing written in", folder)
        return 1
    marks = steps(server)
    result = {"folder": os.path.basename(folder.rstrip("/")), "steps": [m[1] for m in marks], "clients": {}}
    paths = defaultdict(Path)
    for kind, t, f in server:
        if kind == "AT":
            paths[f[0]].add(t, (float(f[1]), float(f[2]), float(f[3])))
    print("== %s: %s" % (result["folder"], " ".join(result["steps"])))
    for kind, t, f in server:
        if kind in ("NOTE", "CAST"):
            print("   server:", kind.lower(), " ".join(f))

    # ---- Where the others are drawn ----
    print("\nOTHERS AS DRAWN   behind the server ms | off its path cm: middle, 95%, most | steps in the drawing over 25 cm a minute")
    for c in clients:
        seen = [(t, f[0], (float(f[1]), float(f[2]), float(f[3]))) for k, t, f in runs[c] if k == "AT" and f[5] == "1"]
        live = [(t, who, p) for t, who, p in seen if step_at(marks, t) in ("walk", "run", "duel_a", "duel_b", "crowd") and paths[who].moving(t - 0.08)]
        best = None
        for lag in range(0, 420, 10):
            errs = []
            for t, who, p in live[:: max(1, len(live) // 1500)]:
                q = paths[who].at(t - lag / 1000.0)
                if q:
                    errs.append(math.dist(p, q))
            if errs:
                m = pct(errs, 0.5)
                if best is None or m < best[0]:
                    best = (m, lag, errs)
        jumps, last = 0, {}
        span = 0.0
        for t, who, p in live:
            if who in last:
                dt = t - last[who][0]
                if 0.0 < dt < 0.1:
                    span += dt
                    if math.dist(p[:2], last[who][1][:2]) > 25.0 + 800.0 * dt:
                        jumps += 1
            last[who] = (t, p)
        row = {}
        if best:
            row = {"behind_ms": best[1], "off_cm": [round(best[0], 1), round(pct(best[2], 0.95), 1), round(max(best[2]), 1)], "jumps_min": round(60.0 * jumps / max(span, 1.0), 1)}
            print("   %-6s %4d | %5.1f %6.1f %6.1f | %5.1f" % (c, row["behind_ms"], *row["off_cm"], row["jumps_min"]))
        result["clients"][c] = {"others": row}

    # ---- The own body put right ----
    print("\nOWN BODY          corrections a minute | felt pulls over 8 cm a minute, the most cm   (outside the moves the test itself makes)")
    quiet = ("walk", "run", "duel_a", "duel_b", "crowd")
    placed = [t for t, name in marks if name in ("duel_a", "duel_b", "kill")]

    def counted(t):
        return step_at(marks, t) in quiet and not any(0.0 <= t - p < 1.0 for p in placed)
    length = 0.0
    for i, (t, name) in enumerate(marks[:-1]):
        if name in quiet:
            length += marks[i + 1][0] - t - (1.0 if name in ("duel_a", "duel_b") else 0.0)
    for c in clients:
        fixes = sum(1 for k, t, f in server if k == "FIX" and f[0] == c and counted(t))
        pulls = [float(f[0]) for k, t, f in runs[c] if k == "PULL" and counted(t)]
        result["clients"][c]["own"] = {"corrections_min": round(60.0 * fixes / max(length, 1.0), 1), "pulls_min": round(60.0 * len(pulls) / max(length, 1.0), 1), "most_cm": max(pulls, default=0.0)}
        print("   %-6s %6.1f | %6.1f  %6.1f" % (c, *result["clients"][c]["own"].values()))

    # ---- The shots ----
    print("\nSHOTS             fired there, decided here, lost | the shooter saw a hit: agreed, refused | only the server hit | asked for before now ms, given ms")
    decided = {(f[0], f[1], n): f for f, n in numbered(server)}
    for c in clients:
        mine = [(f, n) for f, n in numbered(runs[c]) if f[0] == c]
        got = lost = agreed = refused = extra = 0
        asked, given = [], []
        for f, n in mine:
            d = decided.get((f[0], f[1], n))
            if d is None:
                lost += 1
                continue
            got += 1
            asked.append((float(d[5]) - float(d[3])) / 60.0 * 1000.0)
            given.append((float(d[5]) - float(d[4])) / 60.0 * 1000.0)
            if f[2] != "-":
                if d[2] == f[2]:
                    agreed += 1
                else:
                    refused += 1
            elif d[2] != "-":
                extra += 1
        twice = sum(1 for k in decided if k[0] == c) - got
        row = {"fired": len(mine), "decided": got, "lost": lost, "agreed": agreed, "refused": refused, "extra": extra, "not_shown": twice,
               "asked_ms": round(pct(asked, 0.5)) if asked else 0, "given_ms": round(pct(given, 0.5)) if given else 0}
        result["clients"][c]["shots"] = row
        share = 100.0 * refused / (agreed + refused) if agreed + refused else 0.0
        print("   %-6s %4d %4d %3d (%d only on the server) | %4d %4d (%.0f%% refused) | %3d | %4d %4d" % (c, row["fired"], got, lost, twice, agreed, refused, share, extra, row["asked_ms"], row["given_ms"]))

    # ---- What each heard and saw of the others ----
    fired = [f for k, t, f in server if k == "FIRED"]
    print("\nHEARD             shots the server told: %d, bursts: %d" % (len(fired), sum(1 for k, t, f in server if k == "BURST")))
    for c in clients:
        own = result["clients"][c]["shots"]["decided"] + result["clients"][c]["shots"]["not_shown"]
        heard = sum(1 for k, t, f in runs[c] if k == "FIRED") - result["clients"][c]["shots"]["fired"]
        bursts = sum(1 for k, t, f in runs[c] if k == "BURST")
        result["clients"][c]["heard"] = {"of_others": heard, "others_fired": len(fired) - own, "bursts": bursts}
        print("   %-6s others' shots %d of %d, bursts %d" % (c, heard, len(fired) - own, bursts))

    # ---- What each holds, a second after ----
    print("\nHELD              the same as the server's half a second to a second before (share of samples)")
    held = defaultdict(list)
    for kind, t, f in server:
        if kind == "HAS":
            held[f[0]].append((t, f[1:]))
    names = ["health", "weapon", "rounds", "spare", "grenades", "bandages", "alive"]
    for c in clients:
        good, all_ = defaultdict(int), defaultdict(int)
        odd = {}
        for kind, t, f in runs[c]:
            if kind != "HAS" or f[0] not in held:
                continue
            line = held[f[0]]
            i = bisect.bisect_left(line, (t - 1.05,))
            j = bisect.bisect_right(line, (t + 0.25,))
            near = [v for _, v in line[i:j]]
            if len(near) < 3:
                continue
            for n, name in enumerate(names):
                all_[name] += 1
                if any(v[n] == f[1 + n] for v in near):
                    good[name] += 1
                else:
                    odd.setdefault(name, (step_at(marks, t), f[0], f[1 + n], near[-1][n]))
        result["clients"][c]["held"] = {n: round(100.0 * good[n] / all_[n], 1) for n in names if all_[n]}
        print("   %-6s %s" % (c, "  ".join("%s %.1f%%" % (n, 100.0 * good[n] / all_[n]) for n in names if all_[n])))
        for n, (step, who, here, there) in odd.items():
            print("          %s differs in %s: %s has %s here, %s on the server" % (n, step, who, here, there))

    # ---- The score, at the end of the match ----
    print("\nSCORE             phase, red, blue, winner, round, things on the ground | each: team kills deaths points")

    def last_in(rows, step):
        """The game as last told while the server was in `step`."""
        game, who = None, {}
        for kind, t, f in rows:
            if step_at(marks, t) == step:
                if kind == "GAME":
                    game = f
                elif kind == "WHO":
                    who[f[0]] = f[1:5]
        return game, who
    ref = None
    for name, rows in [("server", server)] + [(c, runs[c]) for c in clients]:
        game, who = last_in(rows, "finish") if "finish" in result["steps"] else (None, {})
        if game:
            brief = (game[0], game[2], game[3], game[4], game[5], game[6], sorted((k, tuple(v)) for k, v in who.items()))
            if ref is None:
                ref = brief
            same = "" if brief == ref else "   <- NOT the server's"
            if name != "server":
                result["clients"][name]["score_same"] = brief == ref
            print("   %-6s %s | %s%s" % (name, " ".join(brief[:6]), "  ".join("%s %s" % (k, "/".join(v)) for k, v in brief[6]), same))

    # ---- The line ----
    print("\nLINE              down kB/s: middle, most | up kB/s: middle | packets a second down, up | ping ms")
    for c in clients:
        net = [f for k, t, f in runs[c] if k == "NET" and step_at(marks, t) in quiet + ("kill", "back", "throw", "heal")]
        ping = [float(f[5]) for k, t, f in runs[c] if k == "WHO" and f[0] == c and float(f[5]) > 0]
        if net:
            down, up = [int(f[1]) / 1000.0 for f in net], [int(f[2]) / 1000.0 for f in net]
            row = {"down": [round(pct(down, 0.5), 1), round(max(down), 1)], "up": round(pct(up, 0.5), 1), "packets": [round(pct([int(f[3]) for f in net], 0.5)), round(pct([int(f[4]) for f in net], 0.5))], "ping": round(pct(ping, 0.5)) if ping else 0}
            result["clients"][c]["line"] = row
            print("   %-6s %5.1f %5.1f | %5.1f | %3d %3d | %d" % (c, *row["down"], row["up"], *row["packets"], row["ping"]))
    fps = [float(f[0]) for k, t, f in server if k == "FPS"]
    print("   the server's own rate: %.0f a second" % pct(fps, 0.5))

    # ---- The parked cars: how many each process holds for burnt out, all through (whoever comes back later too).
    cars = {who: [(int(f[0]), int(f[1])) for kind, _, f in runs[who] if kind == "CARS"] for who in runs}
    if any(v and sum(v[0]) for v in cars.values()):
        print("\nPARKED CARS       standing and burnt out at the end")
        for who, v in cars.items():
            if v:
                print("   %-14s %4d %3d    (first seen: %d burnt)" % (who, v[-1][0], v[-1][1], v[0][1]))
        result["cars"] = {who: v[-1] for who, v in cars.items() if v}

    # ---- The clothes, as each machine was told and as it draws them ----
    # (A dressing in the hand or round an arm is no part of them: M_Kit.. of Combat/WowMedView.cpp.)
    worn = {who: {f[0]: (f[1], ",".join(m for m in f[2].split(",") if not m.startswith("M_Kit"))) for kind, _, f in runs[who] if kind == "WORN"} for who in runs}
    if any(worn.values()):
        print("\nWORN              each man's outfit as the server has it | on which machines the same, and drawn as on his own")
        for who in clients:
            looks = [v[1] for v in worn[who].values()]
            print("   on %-6s %d men, %d different looks" % (who, len(looks), len(set(looks))))
        for man, (wire, _) in sorted(worn.get("server", {}).items()):
            at_home = worn.get(man, {}).get(man)
            for who in clients:
                seen = worn[who].get(man)
                if seen and who != man:
                    print("   %-6s %-34s | on %s: %s, %s" % (man, wire, who, "the same" if seen[0] == wire else "OTHER (%s)" % seen[0],
                        "-" if not at_home else "drawn the same" if seen[1] == at_home[1] else "drawn OTHERWISE (%s | %s)" % (seen[1], at_home[1])))

    # ---- The doors: whether each process holds the same ones for open as the server did within that second (the street's
    # people open and shut them all the time; whoever comes back later is asked too).
    doors = {who: [(t, f[0], f[1]) for kind, t, f in runs[who] if kind == "DOORS"] for who in runs}
    told = next((v for who, v in doors.items() if who == "server"), [])
    if told:
        print("\nDOORS             hung | the same open as on the server within a second")
        for who, v in doors.items():
            asked = [(o, {x for q, n, x in told if abs(q - t) <= 1.0 and n == m}) for t, m, o in v if who != "server"]
            asked = [(o, near) for o, near in asked if near]
            if asked:
                same = sum(o in near for o, near in asked)
                print("   %-14s %4s | %d of %d" % (who, told[-1][1], same, len(asked)))
                result.setdefault("doors", {})[who] = [same, len(asked)]

    # ---- The liar ----
    liars = [c for c in clients if any(k == "LIE" for k, _, _ in runs[c])]
    lies = [(t, f[0]) for k, t, f in runs[liars[0]] if k == "LIE"] if liars else []
    if lies:
        me = liars[0]
        print("\nLIES              what the server made of them")
        result["lies"] = {}
        for i, (t, name) in enumerate(lies):
            end = min(lies[i + 1][0] if i + 1 < len(lies) else t + 4.5, t + 4.5)
            track = [(a, p) for a, p in zip(paths[me].t, paths[me].p) if t + 0.7 <= a <= end - 0.6]
            gone = sum(math.dist(a[1][:2], b[1][:2]) for a, b in zip(track, track[1:]))
            speed = gone / 100.0 / max(track[-1][0] - track[0][0], 0.1) if len(track) > 2 else 0.0
            leap = max((math.dist(a[1][:2], b[1][:2]) for a, b in zip(track, track[1:])), default=0.0)
            own = [(a, float(f[1]), float(f[2])) for k, a, f in runs[me] if k == "OWN" and t + 0.7 <= a <= end - 0.6]
            felt = sum(math.dist(a[1:], b[1:]) for a, b in zip(own, own[1:])) / 100.0 / max(own[-1][0] - own[0][0], 0.1) if len(own) > 2 else 0.0
            shots = {(f[0], f[1]) for k, a, f in server if k == "SHOT" and f[0] == me and t <= a <= end}
            hits = sum(1 for k, a, f in server if k == "SHOT" and f[0] == me and t <= a <= end and f[2] != "-")
            fixed = sum(1 for k, a, f in server if k == "FIX" and f[0] == me and t <= a <= end)
            result["lies"][name] = {"speed": round(speed, 2), "own_screen": round(felt, 2), "leap_cm": round(leap), "shots": len(shots), "hits": hits, "corrections": fixed}
            print("   %-14s ran %5.2f m/s (its own screen %6.2f), furthest in one step %4.0f cm | %3d shots, %3d hits | put right %d times" % (name, speed, felt, leap, len(shots), hits, fixed))
    if "--json" in sys.argv:
        with open(sys.argv[sys.argv.index("--json") + 1], "w", encoding="utf-8") as f:
            json.dump(result, f, indent=1)
    return 0


def numbered(rows):
    """The shots, each pellet of a frame with its number."""
    seen = defaultdict(int)
    for kind, _, f in rows:
        if kind == "SHOT":
            n = seen[(f[0], f[1])]
            seen[(f[0], f[1])] += 1
            yield f, n


if __name__ == "__main__":
    sys.exit(main())
