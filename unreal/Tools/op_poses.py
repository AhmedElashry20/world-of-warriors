"""The body's poses for a combat operation, made by rule on whatever skeleton the look set's body has
(the Reallusion body's bone names or the engine mannequin's): sitting in the hold, waiting, standing at
the strap, the leap, falling flat, diving, the snatch of the canopy, hanging, steering, the flare, the
landing's roll and step, and the arms of someone walking with nothing in the hands. Called by
import_plane.py.

A pose is told in the soldier's own frame: (ahead, out to that arm's or leg's side, up), a direction for
each part of a limb; the bones are turned the shortest way onto them from their rest."""

import math

import unreal

EAL = unreal.EditorAssetLibrary
FPS = 30
PI = math.pi

NAMES = {
    "hip": ("CC_Base_Hip", "pelvis"), "spine1": ("CC_Base_Waist", "spine_01"), "spine2": ("CC_Base_Spine01", "spine_02"), "spine3": ("CC_Base_Spine02", "spine_04", "spine_03"),
    "neck": ("CC_Base_NeckTwist01", "neck_01"), "head": ("CC_Base_Head", "head"),
    "clav": ("CC_Base_%s_Clavicle", "clavicle_%s"), "arm": ("CC_Base_%s_Upperarm", "upperarm_%s"), "fore": ("CC_Base_%s_Forearm", "lowerarm_%s"), "hand": ("CC_Base_%s_Hand", "hand_%s"),
    "thigh": ("CC_Base_%s_Thigh", "thigh_%s"), "calf": ("CC_Base_%s_Calf", "calf_%s"), "foot": ("CC_Base_%s_Foot", "foot_%s"), "toe": ("CC_Base_%s_ToeBase", "ball_%s"),
    "mid1": ("CC_Base_%s_Mid1", "middle_01_%s"), "index1": ("CC_Base_%s_Index1", "index_01_%s"), "pinky1": ("CC_Base_%s_Pinky1", "pinky_01_%s"),
}
FINGERS = [("CC_Base_%%s_%s%d" % (f, k), "%s_0%d_%%s" % (e, k)) for f, e in (("Index", "index"), ("Mid", "middle"), ("Ring", "ring"), ("Pinky", "pinky")) for k in (1, 2, 3)]


# ---- Small mathematics (quaternions as (x, y, z, w))

def add(a, b, k=1.0):
    return tuple(p + q * k for p, q in zip(a, b))


def sub(a, b):
    return tuple(p - q for p, q in zip(a, b))


def dot(a, b):
    return sum(p * q for p, q in zip(a, b))


def cross(a, b):
    return (a[1] * b[2] - a[2] * b[1], a[2] * b[0] - a[0] * b[2], a[0] * b[1] - a[1] * b[0])


def unit(a):
    n = math.sqrt(dot(a, a))
    return tuple(p / n for p in a) if n > 1e-9 else (0.0, 0.0, 1.0)


def mul(a, b):
    """First `b`, then `a`."""
    ax, ay, az, aw = a
    bx, by, bz, bw = b
    return (aw * bx + ax * bw + ay * bz - az * by, aw * by - ax * bz + ay * bw + az * bx, aw * bz + ax * by - ay * bx + az * bw, aw * bw - ax * bx - ay * by - az * bz)


def back(q):
    return (-q[0], -q[1], -q[2], q[3])


def turn(q, v):
    u = q[:3]
    t = tuple(2 * k for k in cross(u, v))
    return add(add(v, t, q[3]), cross(u, t))


def about(axis, angle):
    a = unit(axis)
    s = math.sin(angle / 2)
    return (a[0] * s, a[1] * s, a[2] * s, math.cos(angle / 2))


def onto(a, b):
    a, b = unit(a), unit(b)
    c = dot(a, b)
    if c < -0.99999:
        return about(cross(a, (1, 0, 0)) if abs(a[0]) < 0.9 else cross(a, (0, 1, 0)), PI)
    q = cross(a, b) + (1 + c,)
    n = math.sqrt(dot(q, q))
    return tuple(k / n for k in q)


# ---- The body

class Body:
    def __init__(self, skeleton, idle, walk):
        ext = unreal.AnimPoseExtensions
        rest = ext.get_reference_pose(skeleton)
        self.bones = [str(n) for n in ext.get_bone_names(rest)]
        local = unreal.AnimPoseSpaces.LOCAL
        world = unreal.AnimPoseSpaces.WORLD
        q4 = lambda q: (q.x, q.y, q.z, q.w)      # noqa: E731
        v3 = lambda v: (v.x, v.y, v.z)           # noqa: E731
        self.at, self.rot, self.lat, self.lrot, self.scale, self.up_of = {}, {}, {}, {}, {}, {}
        for n in self.bones:
            t = ext.get_bone_pose(rest, n, world)
            self.at[n], self.rot[n] = v3(t.translation), q4(t.rotation)
            t = ext.get_bone_pose(rest, n, local)
            self.lat[n], self.lrot[n], self.scale[n] = v3(t.translation), q4(t.rotation), v3(t.scale3d)
        # Parents: found by the poses themselves (a bone's place in the world is its parent's times its own).
        for i, n in enumerate(self.bones):
            best = None
            for p in self.bones[:i][::-1]:
                guess = add(self.at[p], turn(self.rot[p], tuple(k * s for k, s in zip(self.lat[n], (1, 1, 1)))))
                r = mul(self.rot[p], self.lrot[n])
                if math.dist(guess, self.at[n]) < 0.02 and abs(abs(dot(r, self.rot[n])) - 1) < 1e-4:
                    best = p
                    break
            self.up_of[n] = best
        lower = {b.lower(): b for b in self.bones}

        def find(names, side=None):
            for form in names:
                full = form % (side if side is None or form.startswith("CC") else side.lower()) if "%s" in form else form
                if full.lower() in lower:
                    return lower[full.lower()]
            return None
        self.names = {k: find(v) for k, v in NAMES.items() if "%s" not in v[0]}
        for s in "LR":
            for k, v in NAMES.items():
                if "%s" in v[0]:
                    self.names[k + s] = find(v, s)
            self.names["fingers" + s] = [b for b in (find(v, s) for v in FINGERS) if b]
        lost = [k for k, v in self.names.items() if v is None and k not in ("neck", "pinky1L", "pinky1R")]
        if lost:
            raise RuntimeError("the body has no bones for %s" % ", ".join(lost))
        self.root = self.bones[0]
        # Which way the rest pose faces, and the clips (they may stand turned about from it).
        n = self.names
        self.rest_face = self.facing(lambda b: self.at[b])
        seq_pose = ext.get_anim_pose_at_frame(idle, 0, unreal.AnimPoseEvaluationOptions())
        # (Read from a walk straight ahead: a rifleman stands half turned.)
        steps = [ext.get_anim_pose_at_frame(walk, i, unreal.AnimPoseEvaluationOptions()) for i in range(0, unreal.AnimationLibrary.get_num_frames(walk), 2)]
        self.face = self.facing(lambda b: tuple(sum(c) for c in zip(*(v3(ext.get_bone_pose(p, b, world).translation) for p in steps))))
        t = ext.get_bone_pose(seq_pose, self.root, local)
        self.root_at, self.root_rot = v3(t.translation), q4(t.rotation)
        self.about = onto(self.rest_face, self.face) if dot(self.rest_face, self.face) > -0.99 else about((0, 0, 1), PI)
        self.right = cross((0, 0, 1), self.face)
        self.side_of = {}
        for s in "LR":
            self.side_of[s] = 1.0 if dot(sub(turn(self.about, self.at[n["arm" + s]]), turn(self.about, self.at[n["hip"]])), self.right) > 0 else -1.0
        self.hip_high = self.at[n["hip"]][2]
        self.leg = math.dist(self.at[n["thighL"]], self.at[n["calfL"]]) + math.dist(self.at[n["calfL"]], self.at[n["footL"]])
        # A palm's own way out, in the hand's rest: across the knuckles and along the fingers; down or in at rest.
        self.palm = {}
        for s in "LR":
            along = unit(sub(self.at[n["mid1" + s]], self.at[n["hand" + s]]))
            knuckles = sub(self.at[n["index1" + s]], self.at[(n["pinky1" + s] or n["mid1" + s])])
            p = unit(cross(along, knuckles))
            inward = unit(sub((0, 0, self.at[n["hip"]][2]), self.at[n["hand" + s]]))
            if dot(p, add(inward, (0, 0, -0.6))) < 0:
                p = tuple(-k for k in p)
            self.palm[s] = p

    def facing(self, at):
        n = self.names
        v = (0.0, 0.0, 0.0)
        for s in "LR":
            v = add(v, sub(at(n["toe" + s]), at(n["foot" + s])))
        # (Along whichever axis it is nearest: a boot points a little out.)
        return (math.copysign(1.0, v[0]), 0.0, 0.0) if abs(v[0]) > abs(v[1]) else (0.0, math.copysign(1.0, v[1]), 0.0)

    def way(self, d, side):
        """(ahead, out, up) into the component's space."""
        f, o, u = d
        return add(add(tuple(k * f for k in self.face), self.right, o * side), (0, 0, 1), u)

    def pose(self, spec):
        """{bone: (place, rotation)} against each one's parent, from what `spec` says of the body."""
        n = self.names
        aims, more, flat, curl = {}, {}, {}, {}
        # Bends of the trunk: (forward, to the right, about) in degrees, each on top of the one below.
        for part in ("hip", "spine1", "spine2", "spine3", "neck", "head"):
            if part in spec and n.get(part):
                fwd, side, yaw = (math.radians(a) for a in spec[part])
                q = mul(about((0, 0, 1), yaw), mul(about(self.face, side), about(cross((0, 0, 1), self.face), fwd)))
                more[n[part]] = q
        for s in "LR":
            k = self.side_of[s]
            for part, child in (("clav", "arm"), ("arm", "fore"), ("fore", "hand"), ("thigh", "calf"), ("calf", "foot")):
                d = spec.get(part + s, spec.get(part))
                if d:
                    aims[n[part + s]] = (n[child + s], self.way(d, k))
            d = spec.get("hand" + s, spec.get("hand"))
            if d:
                aims[n["hand" + s]] = (n["mid1" + s], self.way(d, k))
                p = spec.get("palm" + s, spec.get("palm"))
                if p:
                    flat[n["hand" + s]] = (s, self.way(p, k))
            d = spec.get("foot" + s, spec.get("foot"))
            if d:
                aims[n["foot" + s]] = (n["toe" + s], self.way(d, k))
            c = spec.get("grip" + s, spec.get("grip", 0.25))
            for b in n["fingers" + s]:
                curl[b] = (s, c)
        world, out = {}, {}
        for b in self.bones:
            up = self.up_of[b]
            if up is None:
                world[b] = (self.root_at, self.root_rot)
                out[b] = world[b]
                continue
            pat, prot = world[up]
            if b == n["hip"]:
                at = turn(self.about, self.at[b])
                o = spec.get("at", (0, 0, 0))
                at = add(add(at, self.face, o[0]), self.right, o[1])
                at = (at[0], at[1], (spec["high"] if "high" in spec else self.at[b][2]) + o[2])
                rot = mul(self.about, self.rot[b])
            else:
                at = add(pat, turn(prot, self.lat[b]))
                rot = mul(prot, self.lrot[b])
            if b in more:
                rot = mul(more[b], rot)
            if b in aims:
                child, d = aims[b]
                now = turn(rot, turn(back(self.rot[b]), sub(self.at[child], self.at[b])))
                rot = mul(onto(now, d), rot)
                if b in flat:
                    s, p = flat[b]
                    axis = unit(d)
                    have = turn(rot, turn(back(self.rot[b]), self.palm[s]))
                    flat_of = lambda v: unit(sub(v, tuple(k * dot(v, axis) for k in axis)))      # noqa: E731
                    x, y = flat_of(have), flat_of(p)
                    a = math.atan2(dot(cross(x, y), axis), dot(x, y))
                    rot = mul(about(axis, a), rot)
            if b in curl:
                s, c = curl[b]
                hand = n["hand" + s]
                palm = turn(world[hand][1], turn(back(self.rot[hand]), self.palm[s]))
                along = turn(world[hand][1], turn(back(self.rot[hand]), sub(self.at[n["mid1" + s]], self.at[hand])))
                rot = mul(about(cross(along, palm), math.radians(72) * c), rot)
            world[b] = (at, rot)
            out[b] = (turn(back(prot), sub(at, pat)), mul(back(prot), rot))
        return out


# ---- The poses. Each: seconds, whether it goes round, and what the body does at time t (0 to 1).

def wave(t, k=1, a=0.0):
    return math.sin(2 * PI * (k * t + a))


def sit(body):
    high = 44.0 + 11.0

    def at(t):
        b, w = wave(t, 1), wave(t, 3, 0.2)
        return dict(high=high, at=(-6, 0, 0.3 * w), hip=(-12, 0, 0), spine1=(8 + b, 0, 0), spine2=(8 + b, 0, 0), spine3=(7 + 0.8 * w, 1.2 * wave(t, 2), 0), neck=(-3, 0, 0), head=(-5 + 2 * wave(t, 1, 0.3), 2 * w, 14 * wave(t, 1, 0.1)),
                    clav=(0.05, 1, 0.04), arm=(0.42, 0.24, -0.86), fore=(0.82, -0.26, -0.42), hand=(0.88, -0.30, -0.36), palm=(-0.2, -0.25, -1), grip=0.45,
                    thigh=(0.95, 0.24, -0.06), calf=(0.06, 0.05, -1), foot=(1, 0.16, -0.32))
    return 5.0, True, at


def wait(body):
    def at(t):
        b, w = wave(t, 2), wave(t, 1)
        return dict(at=(0, 1.6 * w, -1.6), hip=(0, 1.2 * w, 0), spine1=(2 + b, -0.7 * w, 0), spine2=(2, -0.7 * w, 0), spine3=(3 + b, 0, 5 * wave(t, 1, 0.2)), neck=(0, 0, 4 * w), head=(-2, 0, 13 * wave(t, 1, 0.15)),
                    clav=(0.1, 1, 0.02), arm=(0.22, 0.34, -0.90), fore=(0.70, -0.62, 0.40), hand=(0.35, -0.80, 0.52), palm=(-1, -0.2, 0.1), grip=0.85,
                    thigh=(0.05, 0.10, -1), calf=(-0.07, 0.03, -1), foot=(1, 0.22, -0.45))
    return 4.0, True, at


# ---- The commander before the plane: his feet apart and still, his arms and his head saying it.

FEET = dict(thigh=(0.02, 0.17, -1), calf=(-0.04, 0.12, -1), foot=(1, 0.24, -0.45), grip=0.3)
BEHIND = dict(clav=(-0.12, 1, 0.0), arm=(-0.30, 0.42, -0.86), fore=(-0.52, -0.70, -0.42), hand=(-0.35, -0.90, -0.10), palm=(-1, 0.1, 0.1), grip=0.5)


def side(name, **parts):
    """Those parts, for one side only."""
    return {k + name: v for k, v in parts.items()}


def mix(a, b, k):
    return tuple(p + (q - p) * k for p, q in zip(a, b))


def chief(what):
    def look(t, turn_):
        b, w = wave(t, 2), wave(t, 1)
        return dict(FEET, at=(0, 1.2 * w, -2.0), hip=(0, 0.9 * w, 0), spine1=(1 + b, -0.5 * w, 0), spine2=(1, -0.5 * w, 0), spine3=(2 + b, 0, 0.4 * turn_), neck=(0, 0, 0.3 * turn_), head=(-1, 0, turn_))

    def rest(t):
        # Hands behind his back, looking along the row.
        return dict(look(t, 24 * wave(t, 1, 0.1)), **BEHIND)

    def call(t):
        # Come here: the right arm out, its hand drawing them in, twice.
        k = 0.5 + 0.5 * wave(t, 2, -0.25)
        return dict(look(t, 10 * wave(t, 1)), **side("L", **BEHIND), **side("R", clav=(0.15, 1, 0.10), arm=mix((0.72, 0.46, 0.10), (0.60, 0.50, -0.05), k), fore=mix((0.86, 0.10, 0.48), (0.05, -0.30, 0.95), k),
                    hand=mix((0.92, 0.05, 0.30), (-0.62, -0.30, 0.72), k), palm=mix((-0.3, -0.2, 1), (-1, -0.2, -0.4), k), grip=0.15 + 0.25 * k))

    def talk(t):
        # Both hands before him, beating what he says; never the two alike.
        a, c = 0.5 + 0.5 * wave(t, 3), 0.5 + 0.5 * wave(t, 2, 0.3)
        return dict(look(t, 16 * wave(t, 1, 0.2)), **side("R", clav=(0.12, 1, 0.04), arm=(0.36, 0.34, -0.86 + 0.10 * a), fore=mix((0.90, -0.12, 0.05), (0.80, -0.06, 0.58), a), hand=mix((0.95, -0.10, -0.12), (0.88, 0.04, 0.46), a), palm=(-0.05, -0.9, 0.3), grip=0.18),
                    **side("L", clav=(0.10, 1, 0.02), arm=(0.30, 0.36, -0.88), fore=mix((0.84, -0.30, 0.02), (0.78, -0.10, 0.44), c), hand=mix((0.90, -0.34, 0.0), (0.88, -0.05, 0.38), c), palm=(0.0, -0.45, 0.85), grip=0.28))

    def show(t):
        # The ground they go to, laid out with a flat hand from one side to the other.
        k = wave(t, 1)
        return dict(look(t, 20 * k), **side("L", **BEHIND), **side("R", clav=(0.16, 1, 0.06), arm=(0.62, 0.40 + 0.22 * k, -0.52), fore=(0.88, 0.10 + 0.46 * k, 0.10), hand=(0.92, 0.12 + 0.50 * k, -0.02), palm=(0, 0, -1), grip=0.06))

    def ring(t):
        # What closes in from every side: both arms wide, and in.
        k = 0.5 + 0.5 * wave(t, 1, -0.25)
        arm, fore, hand = mix((0.30, 0.88, -0.10), (0.62, 0.36, -0.50), k), mix((0.62, 0.72, 0.22), (0.84, -0.42, 0.16), k), mix((0.80, 0.55, 0.15), (0.72, -0.68, 0.05), k)
        return dict(look(t, 8 * wave(t, 1, 0.1)), clav=(0.12, 1, 0.08), arm=arm, fore=fore, hand=hand, palm=(0.1, -1, 0.1), grip=0.12)

    def go(t):
        # Behind him, to the plane: the right arm thrown back over the shoulder, pointing, and again.
        k = 0.5 + 0.5 * wave(t, 2, -0.25)
        return dict(look(t, 12), **side("L", **BEHIND), **side("R", clav=(-0.10, 1, 0.22), arm=mix((0.10, 0.92, 0.18), (-0.34, 0.86, 0.36), k), fore=mix((0.30, 0.60, 0.74), (-0.72, 0.58, 0.34), k), hand=mix((0.10, 0.40, 0.90), (-0.86, 0.46, 0.18), k), palm=(0.3, -0.2, -0.9), grip=0.45))
    seconds = dict(rest=6.0, call=2.4, talk=5.0, show=4.2, ring=3.4, go=1.8)
    return seconds[what], True, dict(rest=rest, call=call, talk=talk, show=show, ring=ring, go=go)[what]


def stand(body):
    def at(t):
        b, w = wave(t, 3), wave(t, 2, 0.1)
        return dict(at=(-2, 2.2 * w, -4.5 + 0.5 * b), hip=(4, 1.5 * w, 0), spine1=(3, -1.0 * w, 0), spine2=(3, -1.0 * w, 0), spine3=(3 + b, 0, -4), neck=(0, 0, 3), head=(-6, 1.5 * w, 6 * wave(t, 1)),
                    clavL=(0.1, 0.9, 0.42), armL=(0.30, 0.42 + 0.03 * w, 0.86), foreL=(0.10, -0.12, 0.99), handL=(0.20, -0.05, 0.98), palmL=(0.9, -0.4, 0), gripL=0.95,
                    clavR=(0.1, 1, 0.02), armR=(0.20, 0.30, -0.93), foreR=(0.76, -0.55, 0.32), handR=(0.45, -0.80, 0.38), palmR=(-1, -0.2, 0.2), gripR=0.85,
                    thigh=(0.24, 0.22, -0.95), calf=(-0.26, 0.10, -0.96), foot=(1, 0.26, -0.45))
    return 4.0, True, at


def leap(body):
    def at(t):
        k = min(1.0, t * 1.6)
        mix = lambda a, b: tuple(p + (q - p) * k for p, q in zip(a, b))      # noqa: E731
        return dict(at=(4 * k, 0, -2), hip=(10 * (1 - k), 0, 0), spine1=(6 - 12 * k, 0, 0), spine2=(6 - 14 * k, 0, 0), spine3=(5 - 14 * k, 0, 0), neck=(-6, 0, 0), head=(-14, 0, 0),
                    arm=mix((0.35, 0.55, -0.5), (-0.12, 0.94, 0.26)), fore=mix((0.85, 0.1, 0.3), (0.05, 0.42, 0.90)), hand=mix((0.8, 0.1, 0.5), (0.18, 0.30, 0.93)), palm=(1, 0, -0.2), grip=0.12,
                    thighL=mix((0.72, 0.12, -0.68), (0.10, 0.30, -0.95)), calfL=mix((-0.45, 0.05, -0.9), (-0.66, 0.08, -0.74)), thighR=mix((-0.30, 0.12, -0.95), (-0.12, 0.30, -0.95)), calfR=mix((-0.62, 0.05, -0.78), (-0.72, 0.08, -0.68)), foot=(0.35, 0.1, -0.92))
    return 0.8, False, at


def free(body):
    def at(t):
        a, b, c = wave(t, 5), wave(t, 7, 0.3), wave(t, 2, 0.1)
        return dict(hip=(-6 + 0.8 * a, 1.2 * c, 0), spine1=(-7, 0, 0), spine2=(-9 + 0.7 * b, 0, 0), spine3=(-9, -1.2 * c, 0), neck=(-20, 0, 0), head=(-30 + b, 0, 6 * c),
                    clav=(-0.12, 1, 0.12), armL=(-0.20 + 0.03 * a, 0.95, 0.22 + 0.05 * c), armR=(-0.20 + 0.03 * b, 0.95, 0.22 - 0.05 * c), foreL=(-0.08 + 0.05 * b, 0.30, 0.95), foreR=(-0.08 + 0.05 * a, 0.30, 0.95),
                    handL=(0.10 + 0.10 * a, 0.22, 0.97), handR=(0.10 + 0.10 * b, 0.22, 0.97), palm=(1, 0, -0.1), grip=0.10,
                    thighL=(-0.10 + 0.02 * b, 0.36, -0.93), thighR=(-0.10 + 0.02 * a, 0.36, -0.93), calfL=(-0.72 + 0.05 * a, 0.16, -0.68), calfR=(-0.72 + 0.05 * b, 0.16, -0.68), foot=(-0.30, 0.10, -0.95))
    return 2.0, True, at


def dive(body):
    def at(t):
        a, b = wave(t, 6), wave(t, 8, 0.4)
        return dict(hip=(2, 0, 0), spine1=(1, 0, 0), spine2=(-2 + 0.5 * a, 0, 0), spine3=(-3, 0, 0), neck=(-12, 0, 0), head=(-20 + 0.8 * b, 0, 0),
                    clav=(-0.22, 1, -0.10), armL=(-0.30, 0.34 + 0.02 * a, -0.89), armR=(-0.30, 0.34 + 0.02 * b, -0.89), foreL=(-0.22, 0.20 + 0.03 * b, -0.95), foreR=(-0.22, 0.20 + 0.03 * a, -0.95),
                    hand=(-0.12, 0.12, -0.98), palm=(0.1, -1, 0), grip=0.06, thighL=(-0.03 + 0.015 * b, 0.11, -0.99), thighR=(-0.03 + 0.015 * a, 0.11, -0.99), calfL=(-0.17, 0.05, -0.98), calfR=(-0.17, 0.05, -0.98), foot=(-0.12, 0.05, -0.99))
    return 2.0, True, at


UP = dict(clav=(0.05, 0.85, 0.55), arm=(0.26, 0.42, 0.87), fore=(0.10, -0.30, 0.95), hand=(0.12, -0.10, 0.99), palm=(0.75, -0.6, 0), grip=0.95)


def snatch(body):
    def at(t):
        k = math.exp(-t * 3.0) * math.cos(t * 9)
        return dict(UP, hip=(-10 - 16 * k, 0, 0), spine1=(5 + 8 * k, 0, 0), spine2=(5 + 8 * k, 0, 0), spine3=(4, 0, 0), neck=(4, 0, 0), head=(-4 + 10 * k, 0, 0),
                    arm=(0.30 + 0.2 * k, 0.55, 0.78), fore=(0.20, -0.22, 0.95), thighL=(0.40 + 0.45 * k, 0.16, -0.88), thighR=(0.22 + 0.5 * k, 0.18, -0.95), calfL=(-0.20 + 0.3 * k, 0.05, -0.97), calfR=(-0.34 + 0.3 * k, 0.05, -0.94), foot=(0.75, 0.10, -0.68))
    return 1.3, False, at


def hang(body, pull=(0.0, 0.0), legs=0.0, seconds=4.0):
    """Under the canopy: hands on the toggles (`pull`: how far down each is, left and right)."""
    def side(p):
        # From over the head down past the ear to the hip.
        table = ((0.0, (0.26, 0.42, 0.87), (0.10, -0.30, 0.95)), (0.5, (0.20, 0.86, -0.10), (0.30, -0.12, 0.95)), (1.0, (0.02, 0.44, -0.90), (0.52, 0.10, -0.42)))
        for (a, u0, f0), (b, u1, f1) in zip(table, table[1:]):
            if p <= b:
                k = (p - a) / (b - a)
                return tuple(x + (y - x) * k for x, y in zip(u0, u1)), tuple(x + (y - x) * k for x, y in zip(f0, f1))
        return table[-1][1:]

    def at(t):
        w, b = wave(t, 1), wave(t, 2, 0.2)
        out = dict(UP, hip=(-5 - 10 * legs, 1.0 * w, 0), spine1=(3 + b * 0.5, 0, 0), spine2=(3, 0, 0), spine3=(2, 4 * (pull[1] - pull[0]), 5 * (pull[1] - pull[0])), neck=(3, 0, 0), head=(6 - 4 * legs, 0, 16 * (pull[1] - pull[0]) + 5 * wave(t, 1, 0.3)),
                   thighL=(0.22 + 0.55 * legs + 0.03 * w, 0.14, -0.96), thighR=(0.10 + 0.62 * legs - 0.03 * w, 0.16, -0.98), calfL=(-0.24 + 0.34 * legs + 0.04 * b, 0.04, -0.96), calfR=(-0.36 + 0.40 * legs - 0.04 * b, 0.05, -0.93), foot=(0.80, 0.12, -0.60 + 0.3 * legs))
        for s, p in zip("LR", pull):
            u, f = side(min(1.0, p + 0.02 * wave(t, 2, 0.4 if s == "L" else 0.0)))
            out["arm" + s], out["fore" + s], out["hand" + s] = u, f, add(f, (0.05, 0.05, 0.0))
            out["clav" + s] = (0.05, 0.9, 0.55 - 0.6 * p)
            out["palm" + s] = (0.75, -0.6, 0) if p < 0.7 else (-0.2, -0.7, -0.7)
        return out
    return seconds, True, at


def tuck(body):
    def at(t):
        return dict(at=(0, 0, 0), high=52.0, hip=(20, 0, 0), spine1=(18, 4, 0), spine2=(18, 4, 0), spine3=(18, 4, 0), neck=(16, 0, 0), head=(20, 0, 0),
                    clav=(0.35, 0.95, 0), arm=(0.72, 0.30, -0.62), fore=(0.50, -0.80, -0.20), hand=(0.3, -0.9, -0.3), palm=(-1, 0, 0), grip=0.5,
                    thigh=(0.86, 0.12, 0.34), calf=(-0.55, 0.0, -0.80), foot=(0.80, 0.05, -0.60))
    return 0.9, False, at


def step(body):
    def at(t):
        # Taken on one leg, the knees giving, and up into a stride.
        k = math.sin(PI * min(1.0, t * 1.15)) ** 0.8
        return dict(at=(-4 * k, 0, -21 * k), hip=(10 * k, 0, 0), spine1=(6 * k, 0, 0), spine2=(6 * k, 0, 0), spine3=(5 * k, 0, 0), head=(-10 * k, 0, 0), clav=(0.05, 1, 0.04),
                    armL=(0.30 * k, 0.46, -0.80), armR=(-0.30 * k, 0.50, -0.80), fore=(0.75, 0.05, -0.30 + 0.2 * k), hand=(0.85, 0, -0.2), palm=(0, -1, -0.2), grip=0.4,
                    thighL=(0.55 * k + 0.05, 0.12, -0.84), calfL=(-0.46 * k, 0.03, -0.88), thighR=(0.42 * k - 0.06, 0.15, -0.88), calfR=(-0.80 * k - 0.05, 0.03, -0.80), foot=(1, 0.14, -0.45))
    return 0.5, False, at


def swing(body, clip, far, bend):
    """Empty hands: each arm goes with the other side's leg, read from the body's own walk."""
    ext = unreal.AnimPoseExtensions
    frames = unreal.AnimationLibrary.get_num_frames(clip)
    n = body.names
    ahead = []
    for i in range(frames + 1):
        p = ext.get_anim_pose_at_frame(clip, min(i, frames), unreal.AnimPoseEvaluationOptions())
        f = [ext.get_bone_pose(p, n["foot" + s], unreal.AnimPoseSpaces.WORLD).translation for s in "LR"]
        d = f[0] - f[1]
        ahead.append(dot((d.x, d.y, d.z), body.face))
    most = max(1.0, max(abs(a) for a in ahead))

    def at(t):
        u = t * frames
        i = min(int(u), frames - 1)
        a = (ahead[i] + (ahead[i + 1] - ahead[i]) * (u - i)) / most
        out = dict(hip=(0, 0, 0), spine1=(3, 0, 0), spine2=(3, 0, 5 * a), spine3=(3, 0, 5 * a), head=(-4, 0, -8 * a), clav=(0.02, 1, 0.02), palm=(0.0, -1, -0.1), grip=0.45)
        for s, k in (("L", -a), ("R", a)):
            f = far * k
            out["arm" + s] = (f, 0.20, -0.95)
            out["fore" + s] = (f + bend * (1.0 + 0.35 * k), 0.02, -1.0 + 0.55 * bend)
            out["hand" + s] = (f + bend, -0.05, -1.0 + 0.5 * bend)
        return out
    return max(0.3, frames / 30.0), True, at


def write(body, skeleton, preview, folder, name, seconds, loops, at):
    path = "%s/%s" % (folder, name)
    if EAL.does_asset_exist(path):
        EAL.delete_asset(path)
    factory = unreal.AnimSequenceFactory()
    factory.set_editor_property("target_skeleton", skeleton)
    factory.set_editor_property("preview_skeletal_mesh", preview)
    seq = unreal.AssetToolsHelpers.get_asset_tools().create_asset(name, folder, unreal.AnimSequence, factory)
    c = seq.controller
    frames = max(2, round(seconds * FPS))
    c.open_bracket("pose")
    c.set_frame_rate(unreal.FrameRate(FPS, 1))
    c.set_number_of_frames(unreal.FrameNumber(frames))
    keys = {b: ([], [], []) for b in body.bones}
    for i in range(frames + 1):
        made = body.pose(at(i / frames))
        for b, (p, q) in made.items():
            k = keys[b]
            if k[1] and dot(k[1][-1], q) < 0:
                q = tuple(-v for v in q)
            k[0].append(p)
            k[1].append(q)
            k[2].append(body.scale[b])
    for b, (p, q, s) in keys.items():
        c.add_bone_curve(b)
        c.set_bone_track_keys(b, [unreal.Vector(*v) for v in p], [unreal.Quat(*v) for v in q], [unreal.Vector(*v) for v in s])
    c.close_bracket()
    seq.set_editor_property("loop", loops)
    EAL.save_loaded_asset(seq)
    return seq


def make(folder, say):
    the_set = unreal.load_asset("/Game/Soldier/WowLookSet")
    preview = the_set.get_editor_property("body")
    if not preview:
        say("no body in the look set: no poses made")
        return {}
    skeleton = preview.get_editor_property("skeleton")
    clips = {str(k): v for k, v in the_set.get_editor_property("body_clips").items()}
    pick = lambda *names: next((clips[k] for form in ("rifle_%s", "%s", "pistol_%s") for k in (form % n for n in names) if k in clips), None)      # noqa: E731
    idle, walk, run = pick("ease", "idle"), pick("walk_f", "jog_f", "run"), pick("sprint", "run", "jog_f")
    body = Body(skeleton, idle, walk)
    say("the body: %d bones, faces %s at rest and %s in its clips, hips %.0f cm up" % (len(body.bones), body.rest_face, body.face, body.hip_high))
    poses = {
        "plane_sit": sit(body), "plane_wait": wait(body), "plane_stand": stand(body), "fall_exit": leap(body), "fall_free": free(body), "fall_dive": dive(body),
        "chute_open": snatch(body), "chute_hang": hang(body, (0.05, 0.05)), "chute_left": hang(body, (0.62, 0.0)), "chute_right": hang(body, (0.0, 0.62)), "chute_flare": hang(body, (1.0, 1.0), 0.75, 2.0),
        "land_roll": tuck(body), "land_step": step(body), "free_walk": swing(body, walk, 0.34, 0.22), "free_run": swing(body, run, 0.62, 0.85),
        **{"chief_" + n: chief(n) for n in ("rest", "call", "talk", "show", "ring", "go")},
    }
    return {n: write(body, skeleton, preview, folder, n, *p) for n, p in poses.items()}
