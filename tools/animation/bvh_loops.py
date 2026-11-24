"""Clean looping clips out of long motion-capture takes (100STYLE's BVH files, CC BY 4.0, Ian Mason).

Each take is minutes of one way of moving (forwards, backwards, sideways, at a walk or a run) round a
capture floor, turning as the floor runs out. This finds, inside the take's usable frames
(Frame_Cuts.csv), one gait cycle going straight in the wanted direction at an even pace, whose last
frame comes back to its first; then

- turns every frame so the head looks along +Z on average (the way the player aims), the slow turn
  through the cycle taken out;
- takes the travel out of the hips (the cycle's mean speed and its direction kept as numbers), leaving
  their sway and bob;
- spreads the small mismatch left between the last frame and the first over the cycle, so it loops.

Writes JSON for tools/bake_bvh.gd: the skeleton (names, parents, rest offsets in metres) and per frame
the hips' place (metres) and every joint's turn (quaternion x, y, z, w; parent space).

    python3 -I tools/animation/bvh_loops.py <take.bvh> <first> <last> <direction> <gait> <out.json>

direction: forward, backward, left, right; gait: walk, run, idle (sets the cycle lengths looked at).
A last argument "mirror" writes the cycle found mirrored left for right (each take's sidesteps one
way were better than the other: the better one is used for both, so the two sides match).
"""
import json
import math
import sys

import numpy as np

FPS = 60.0
# One gait cycle (two steps), frames at 60 fps.
CYCLE = {"walk": (54, 96), "run": (36, 62), "idle": (90, 240)}
# Travel direction wanted, radians off the head's facing (+X is the body's left).
WANT = {"forward": 0.0, "backward": math.pi, "left": math.pi / 2, "right": -math.pi / 2}
# Joints whose places (relative to the hips, in the facing's frame) are compared between frames.
POSE_JOINTS = ["LeftAnkle", "RightAnkle", "LeftKnee", "RightKnee", "LeftWrist", "RightWrist", "Head", "LeftToe", "RightToe"]


def rot(axis, deg):
    a = math.radians(deg)
    c, s = math.cos(a), math.sin(a)
    if axis == "X":
        return np.array([[1, 0, 0], [0, c, -s], [0, s, c]])
    if axis == "Y":
        return np.array([[c, 0, s], [0, 1, 0], [-s, 0, c]])
    return np.array([[c, -s, 0], [s, c, 0], [0, 0, 1]])


def roty(a):
    c, s = math.cos(a), math.sin(a)
    return np.array([[c, 0, s], [0, 1, 0], [-s, 0, c]])


def parse(path):
    lines = open(path).read().split("\n")
    joints, stack, i = [], [], 0
    while not lines[i].startswith("MOTION"):
        t = lines[i].split()
        if t and t[0] in ("ROOT", "JOINT"):
            joints.append({"name": t[1], "parent": stack[-1] if stack else -1, "channels": []})
        elif t and t[0] == "End":
            joints.append({"name": None, "parent": stack[-1], "channels": []})
        elif t and t[0] == "{":
            stack.append(len(joints) - 1)
        elif t and t[0] == "}":
            stack.pop()
        elif t and t[0] == "OFFSET":
            joints[-1]["offset"] = np.array([float(v) for v in t[1:4]])
        elif t and t[0] == "CHANNELS":
            joints[-1]["channels"] = t[2:]
        i += 1
    count = int(lines[i + 1].split()[1])
    data = np.array([[float(v) for v in l.split()] for l in lines[i + 3:i + 3 + count] if l.strip()])
    return joints, data


def local_pose(joints, row):
    """Per joint (None for end sites): its turn and its place in its parent (centimetres)."""
    out, k = [], 0
    for j in joints:
        r = np.eye(3)
        t = j["offset"].copy()
        for c in j["channels"]:
            v = row[k]
            k += 1
            if c == "Xposition":
                t[0] = v
            elif c == "Yposition":
                t[1] = v
            elif c == "Zposition":
                t[2] = v
            else:
                r = r @ rot(c[0], v)
        out.append((r, t))
    return out


def world(joints, local):
    g = []
    for j, (r, t) in zip(joints, local):
        if j["parent"] < 0:
            g.append((r, t))
        else:
            pr, pt = g[j["parent"]]
            g.append((pr @ r, pt + pr @ t))
    return {j["name"]: g[i] for i, j in enumerate(joints) if j["name"]}


def heading_of(m):
    f = m @ np.array([0.0, 0.0, 1.0])
    return math.atan2(f[0], f[2])


def wrap(a):
    return (a + math.pi) % (2 * math.pi) - math.pi


def quat(m):
    """Rotation matrix -> quaternion (x, y, z, w)."""
    tr = m[0, 0] + m[1, 1] + m[2, 2]
    if tr > 0:
        s = math.sqrt(tr + 1.0) * 2
        w, x, y, z = 0.25 * s, (m[2, 1] - m[1, 2]) / s, (m[0, 2] - m[2, 0]) / s, (m[1, 0] - m[0, 1]) / s
    elif m[0, 0] > m[1, 1] and m[0, 0] > m[2, 2]:
        s = math.sqrt(1.0 + m[0, 0] - m[1, 1] - m[2, 2]) * 2
        w, x, y, z = (m[2, 1] - m[1, 2]) / s, 0.25 * s, (m[0, 1] + m[1, 0]) / s, (m[0, 2] + m[2, 0]) / s
    elif m[1, 1] > m[2, 2]:
        s = math.sqrt(1.0 + m[1, 1] - m[0, 0] - m[2, 2]) * 2
        w, x, y, z = (m[0, 2] - m[2, 0]) / s, (m[0, 1] + m[1, 0]) / s, 0.25 * s, (m[1, 2] + m[2, 1]) / s
    else:
        s = math.sqrt(1.0 + m[2, 2] - m[0, 0] - m[1, 1]) * 2
        w, x, y, z = (m[1, 0] - m[0, 1]) / s, (m[0, 2] + m[2, 0]) / s, (m[1, 2] + m[2, 1]) / s, 0.25 * s
    q = np.array([x, y, z, w])
    return q / np.linalg.norm(q)


def qmul(a, b):
    ax, ay, az, aw = a
    bx, by, bz, bw = b
    return np.array([aw * bx + ax * bw + ay * bz - az * by, aw * by - ax * bz + ay * bw + az * bx,
                     aw * bz + ax * by - ay * bx + az * bw, aw * bw - ax * bx - ay * by - az * bz])


def qinv(q):
    return np.array([-q[0], -q[1], -q[2], q[3]])


def qslerp_id(q, t):
    """Slerp from identity to q by t."""
    if q[3] < 0:
        q = -q
    ang = 2 * math.acos(min(1.0, q[3]))
    if ang < 1e-8:
        return np.array([0.0, 0.0, 0.0, 1.0])
    axis = q[:3] / math.sin(ang / 2)
    h = ang * t / 2
    return np.concatenate([axis * math.sin(h), [math.cos(h)]])


def main():
    path, first, last, direction, gait, out_path = sys.argv[1], int(sys.argv[2]), int(sys.argv[3]), sys.argv[4], sys.argv[5], sys.argv[6]
    mirror = len(sys.argv) > 7 and sys.argv[7] == "mirror"
    joints, data = parse(path)
    last = min(last, len(data) - 1)
    locs = [local_pose(joints, data[f]) for f in range(len(data))]
    worlds = [world(joints, l) for l in locs]
    head = np.array([heading_of(w["Head"][0]) for w in worlds])
    hips = np.array([w["Hips"][1] for w in worlds]) / 100.0
    # The pose seen from the hips, in the head's frame: what has to match between a cycle's ends.
    feats = []
    for f, w in enumerate(worlds):
        undo = roty(-head[f])
        v = [undo @ (w[n][1] - w["Hips"][1]) / 100.0 for n in POSE_JOINTS]
        v.append(np.array([0.0, w["Hips"][1][1] / 100.0, 0.0]))
        feats.append(np.concatenate(v))
    feats = np.array(feats)
    lo, hi = CYCLE[gait]
    best = None
    for a in range(first, last - hi - 2):
        for n in range(lo, hi + 1):
            b = a + n
            pose = float(np.sum((feats[a] - feats[b]) ** 2) + np.sum(((feats[a + 1] - feats[a]) - (feats[b + 1] - feats[b])) ** 2) * 25.0)
            # Straight: the facing turns little through the cycle and keeps steady.
            turn = np.unwrap(head[a:b + 1])
            bend = float(np.std(turn - np.linspace(turn[0], turn[-1], n + 1))) + abs(turn[-1] - turn[0]) * 0.5
            travel = hips[b] - hips[a]
            dist = math.hypot(travel[0], travel[2])
            if gait == "idle":
                cost = pose + bend * 0.5 + dist * 0.5
            else:
                if dist < 0.3:
                    continue
                mean_head = math.atan2(np.mean(np.sin(head[a:b + 1])), np.mean(np.cos(head[a:b + 1])))
                off = abs(wrap(math.atan2(travel[0], travel[2]) - mean_head - WANT[direction]))
                cost = pose + bend * 2.0 + off * 0.6
            if best is None or cost < best[0]:
                best = (cost, a, b, pose, bend)
    cost, a, b, pose, bend = best
    n = b - a
    # Each frame turned by the facing's trend through the cycle, then all so the head's mean is +Z.
    turn = np.unwrap(head[a:b + 1])
    trend = np.linspace(turn[0], turn[-1], n + 1)
    mean_off = math.atan2(np.mean(np.sin(turn - trend)), np.mean(np.cos(turn - trend)))
    frames = []
    for i in range(n + 1):
        f = a + i
        undo = roty(-(trend[i] + mean_off))
        r_root, _ = locs[f][0]
        root_rot = undo @ r_root
        p = undo @ (hips[f] - hips[a])
        frames.append({"root": root_rot, "pos": p, "local": [locs[f][j][0] for j in range(1, len(joints))]})
    # Travel taken out of the hips, linearly from the first frame to the last.
    travel = frames[n]["pos"] - frames[0]["pos"]
    for i in range(n + 1):
        frames[i]["pos"] = frames[i]["pos"] - travel * (i / n)
        frames[i]["pos"][1] = hips[a + i][1] - hips[a][1] * 0.0  # height kept absolute
    for i in range(n + 1):
        frames[i]["pos"][0] -= frames[0]["pos"][0]
        frames[i]["pos"][2] -= frames[0]["pos"][2]
    speed = math.hypot(travel[0], travel[2]) / (n / FPS)
    angle = math.degrees(math.atan2(travel[0], travel[2]))
    # The mismatch between the last frame and the first, spread over the cycle (quaternions).
    qs = [[quat(fr["root"])] + [quat(m) for m in fr["local"]] for fr in frames]
    count = len(qs[0])
    for j in range(count):
        for i in range(n + 1):
            if np.dot(qs[i][j], qs[0][j]) < 0:
                qs[i][j] = -qs[i][j]
        delta = qmul(qs[0][j], qinv(qs[n][j]))
        for i in range(n + 1):
            qs[i][j] = qmul(qslerp_id(delta, i / n), qs[i][j])
            qs[i][j] /= np.linalg.norm(qs[i][j])
    dy = frames[0]["pos"][1] - frames[n]["pos"][1]
    for i in range(n + 1):
        frames[i]["pos"][1] += dy * (i / n)
    names = [j["name"] for j in joints]
    # End sites dropped: their parents keep their own index order.
    keep = [i for i, j in enumerate(joints) if j["name"]]
    index_of = {old: new for new, old in enumerate(keep)}
    skeleton = [{"name": joints[i]["name"], "parent": index_of.get(joints[i]["parent"], -1),
                 "offset": (joints[i]["offset"] / 100.0).tolist()} for i in keep]
    out_frames = []
    names = [skeleton[k]["name"] for k in range(len(skeleton))]
    partner = [names.index(nm.replace("Left", "@").replace("Right", "Left").replace("@", "Right")) if ("Left" in nm or "Right" in nm) else k
               for k, nm in enumerate(names)]
    for i in range(n + 1):
        q = [qs[i][0]] + [qs[i][j] for j in range(1, count)]
        q = [q[k] for k in keep]
        pos = frames[i]["pos"].tolist()
        if mirror:
            # Across the body's middle (x -> -x): each joint takes its partner's turn, mirrored.
            q = [np.array([q[partner[k]][0], -q[partner[k]][1], -q[partner[k]][2], q[partner[k]][3]]) for k in range(len(q))]
            pos = [-pos[0], pos[1], pos[2]]
        out_frames.append({"pos": pos, "rot": [list(map(float, v)) for v in q]})
    if mirror:
        angle = -angle
    json.dump({"source": path.split("/")[-1] + (" (mirrored)" if mirror else ""), "first": a, "last": b, "fps": FPS, "speed": speed, "angle": angle,
               "skeleton": skeleton, "frames": out_frames}, open(out_path, "w"))
    print("LOOP %s%s %s %s: frames %d..%d (%.2f s), %.2f m/s at %.0f deg off the facing, pose mismatch %.4f, turn %.3f"
          % (path.split("/")[-1], " mirrored" if mirror else "", direction, gait, a, b, n / FPS, speed, angle, pose, bend))


if __name__ == "__main__":
    main()
