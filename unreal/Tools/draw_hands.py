"""Draws what the hands need on the screen into two pictures, each used whole by one draw call:

- unreal/Import/Hands/T_Touch.png: the phone's round buttons: our own line icons (assets/ui/icons_line),
  the discs and rings behind them, the stick, and the few icons the set does not have.
- unreal/Import/Hands/T_Pads.png: the gamepad's buttons: the four shapes, the letters' discs, the bumpers,
  triggers, sticks and directions, for a pad with shapes, with letters, or with neither.

    python3 unreal/Tools/draw_hands.py     # then Tools/import_hands.py inside the editor

Standard library only; nothing is read but our own icons, nothing is downloaded. The cells' order is also
written to Source/WorldOfWarriors/UI/WowHandsCells.inl, so the code and the pictures cannot disagree.
"""

from __future__ import annotations

import math
import pathlib
import struct
import zlib

ROOT = pathlib.Path(__file__).resolve().parents[2]
OUT = ROOT / "unreal" / "Import" / "Hands"
CELLS = ROOT / "unreal" / "Source" / "WorldOfWarriors" / "UI" / "WowHandsCells.inl"
SIDE, CELL = 1024, 128

# The cell's name and the icon it is made from.
ICONS = {
    "fire": "btn_fire", "aim": "btn_aim", "jump": "btn_jump", "crouch": "btn_kneel", "prone": "btn_lie", "reload": "hud_reload",
    "grenade": "btn_throw", "smoke": "grenade_smoke", "flash": "flashbang", "swap": "btn_switch_weapon", "fists": "btn_fist",
    "use": "btn_interact", "pickup": "hud_pickup", "enter": "hud_vehicle_enter", "revive": "hud_revive", "heal": "btn_heal",
    "boost": "btn_boost", "pause": "btn_settings", "map": "btn_map", "view": "btn_view", "look": "btn_look", "lean_l": "btn_peek_left",
    "lean_r": "btn_peek_right", "bag": "btn_inventory", "talk": "btn_mic", "run": "btn_sprint", "keep": "btn_auto_run",
}


# ---------------------------------------------------------------- PNG

def write_png(path: pathlib.Path, w: int, h: int, rgba: bytearray):
    path.parent.mkdir(parents=True, exist_ok=True)
    chunk = lambda t, d: struct.pack(">I", len(d)) + t + d + struct.pack(">I", zlib.crc32(t + d))
    rows = b"".join(b"\x00" + bytes(rgba[y * w * 4:(y + 1) * w * 4]) for y in range(h))
    path.write_bytes(b"\x89PNG\r\n\x1a\n" + chunk(b"IHDR", struct.pack(">IIBBBBB", w, h, 8, 6, 0, 0, 0)) + chunk(b"IDAT", zlib.compress(rows, 9)) + chunk(b"IEND", b""))


def read_alpha(path: pathlib.Path) -> tuple[int, int, list[bytearray]]:
    """The alpha of an 8-bit RGBA picture, row by row."""
    raw = path.read_bytes()
    at, idat, w, h = 8, b"", 0, 0
    while at < len(raw):
        n, kind = struct.unpack(">I4s", raw[at:at + 8])
        d = raw[at + 8:at + 8 + n]
        if kind == b"IHDR":
            w, h, depth, colour, _, _, laced = struct.unpack(">IIBBBBB", d)
            if (depth, colour, laced) != (8, 6, 0):
                raise SystemExit(f"{path.name}: not an 8-bit RGBA picture")
        elif kind == b"IDAT":
            idat += d
        at += n + 12
    data, line, before, rows = zlib.decompress(idat), w * 4, bytearray(w * 4), []
    for y in range(h):
        kind, row = data[y * (line + 1)], bytearray(data[y * (line + 1) + 1:(y + 1) * (line + 1)])
        for x in range(line):
            a = row[x - 4] if x >= 4 else 0
            b = before[x]
            if kind == 1:
                row[x] = (row[x] + a) & 255
            elif kind == 2:
                row[x] = (row[x] + b) & 255
            elif kind == 3:
                row[x] = (row[x] + (a + b) // 2) & 255
            elif kind == 4:
                c = before[x - 4] if x >= 4 else 0
                pa, pb, pc = abs(b - c), abs(a - c), abs(a + b - 2 * c)
                row[x] = (row[x] + (a if pa <= pb and pa <= pc else b if pb <= pc else c)) & 255
        rows.append(row[3::4])
        before = row
    return w, h, rows


# ---------------------------------------------------------------- Shapes, each a distance from its edge (below 0: inside)
# In a cell of 128, its middle (0, 0), y down.

def disc(r, x=0.0, y=0.0):
    return lambda px, py: math.hypot(px - x, py - y) - r


def ring(r, half, x=0.0, y=0.0):
    return lambda px, py: abs(math.hypot(px - x, py - y) - r) - half


def stroke(pts, half, close=False):
    path = list(pts) + ([pts[0]] if close else [])

    def d(px, py):
        best = 1e9
        for (ax, ay), (bx, by) in zip(path, path[1:]):
            vx, vy = bx - ax, by - ay
            t = max(0.0, min(1.0, ((px - ax) * vx + (py - ay) * vy) / max(vx * vx + vy * vy, 1e-9)))
            best = min(best, math.hypot(px - ax - vx * t, py - ay - vy * t))
        return best - half
    return d


def box(w, h, r, x=0.0, y=0.0):
    """Half sizes w and h, corners of radius r."""
    def d(px, py):
        qx, qy = abs(px - x) - w + r, abs(py - y) - h + r
        return math.hypot(max(qx, 0.0), max(qy, 0.0)) + min(max(qx, qy), 0.0) - r
    return d


def poly(pts):
    def d(px, py):
        best, inside = 1e9, False
        ax, ay = pts[-1]
        for bx, by in pts:
            vx, vy = bx - ax, by - ay
            t = max(0.0, min(1.0, ((px - ax) * vx + (py - ay) * vy) / max(vx * vx + vy * vy, 1e-9)))
            best = min(best, math.hypot(px - ax - vx * t, py - ay - vy * t))
            if (ay > py) != (by > py) and px < (bx - ax) * (py - ay) / (by - ay) + ax:
                inside = not inside
            ax, ay = bx, by
        return -best if inside else best
    return d


def join(*parts):
    return lambda px, py: min(p(px, py) for p in parts)


def cut(a, *parts):
    return lambda px, py: max(a(px, py), *(-p(px, py) for p in parts))


def both(a, b):
    return lambda px, py: max(a(px, py), b(px, py))


def edge(a, half):
    """Only its outline."""
    return lambda px, py: abs(a(px, py)) - half


def arc(r, half, a0, a1, x=0.0, y=0.0):
    n = max(4, int(abs(a1 - a0) / 8))
    return stroke([(x + r * math.cos(math.radians(a0 + (a1 - a0) * i / n)), y + r * math.sin(math.radians(a0 + (a1 - a0) * i / n))) for i in range(n + 1)], half)


class Sheet:
    def __init__(self, height=SIDE):
        self.height = height
        self.px = bytearray(b"\xff\xff\xff\x00" * (SIDE * height))
        self.names: list[str] = []

    def _start(self, name):
        i = len(self.names)
        if i >= (SIDE // CELL) * (self.height // CELL):
            raise SystemExit("the sheet is full")
        self.names.append(name)
        return (i % (SIDE // CELL)) * CELL, (i // (SIDE // CELL)) * CELL

    def _put(self, x, y, a):
        self.px[(y * SIDE + x) * 4 + 3] = max(0, min(255, int(a * 255 + 0.5)))

    def shape(self, name, d, fade=1.0):
        """`fade`: how many pixels its edge takes."""
        x0, y0 = self._start(name)
        for y in range(CELL):
            for x in range(CELL):
                v = d(x + 0.5 - CELL / 2, y + 0.5 - CELL / 2)
                if v < fade:
                    self._put(x0 + x, y0 + y, 0.5 - v / fade if v > -fade else 1.0)

    def soft(self, name, f):
        x0, y0 = self._start(name)
        for y in range(CELL):
            for x in range(CELL):
                self._put(x0 + x, y0 + y, f(math.hypot(x + 0.5 - CELL / 2, y + 0.5 - CELL / 2)))

    def icon(self, name, path, margin=6):
        x0, y0 = self._start(name)
        w, h, rows = read_alpha(path)
        # Its ink made to fill the cell (the icons stand differently in their squares).
        xs = [x for x in range(w) if any(r[x] > 24 for r in rows)]
        ys = [y for y, r in enumerate(rows) if max(r) > 24]
        side = max(xs[-1] - xs[0], ys[-1] - ys[0]) + 1
        cx, cy, room = (xs[0] + xs[-1] + 1) / 2, (ys[0] + ys[-1] + 1) / 2, CELL - 2 * margin
        step = side / room
        for y in range(room):
            for x in range(room):
                # (The mean of what falls in the pixel, on a grid finer than the source.)
                total, n = 0.0, max(2, math.ceil(step * 1.5))
                for j in range(n):
                    for i in range(n):
                        sx, sy = int(cx - side / 2 + (x + (i + 0.5) / n) * step), int(cy - side / 2 + (y + (j + 0.5) / n) * step)
                        if 0 <= sx < w and 0 <= sy < h:
                            total += rows[sy][sx]
                self._put(x0 + margin + x, y0 + margin + y, total / (n * n * 255.0))

    def save(self, name):
        write_png(OUT / f"{name}.png", SIDE, self.height, self.px)
        print("wrote", (OUT / f"{name}.png").relative_to(ROOT), len(self.names), "cells")


def touch() -> Sheet:
    s = Sheet()
    s.shape("disc", disc(61))
    s.shape("ring", ring(59.5, 1.6))
    s.shape("ring_bold", ring(58, 3.6))
    s.soft("glow", lambda r: max(0.0, 1.0 - r / 62.0) ** 2)
    s.soft("shade", lambda r: 0.0 if r > 62 else min(1.0, (62 - r) / 6.0) * (0.55 + 0.45 * (r / 62.0) ** 2))
    s.shape("chevrons", join(stroke([(-26, 8), (0, -18), (26, 8)], 5), stroke([(-26, 34), (0, 8), (26, 34)], 5)))
    s.shape("lock", join(box(26, 20, 6, 0, 16), cut(arc(17, 5, 180, 360, 0, -4), box(40, 20, 0, 0, 24))))
    s.shape("cross_out", join(stroke([(-24, -24), (24, 24)], 5), stroke([(-24, 24), (24, -24)], 5)))
    # Ours: the goggles, a loaf for food, a flask for water (the set has none).
    s.shape("goggles", join(ring(19, 4.5, -25, 6), ring(19, 4.5, 25, 6), disc(7, -25, 6), disc(7, 25, 6), stroke([(-7, 2), (7, 2)], 4.5),
                            stroke([(-44, -2), (-54, -16)], 4.5), stroke([(44, -2), (54, -16)], 4.5), stroke([(-54, -26), (54, -26)], 5)))
    s.shape("eat", join(edge(box(48, 26, 24, 0, 6), 4.5), *(stroke([(x - 7, 12), (x + 7, -8)], 4) for x in (-24, 0, 24))))
    s.shape("drink", join(edge(box(26, 34, 14, 0, 14), 4.5), box(11, 8, 2, 0, -30), stroke([(-14, -42), (14, -42)], 5), both(box(21, 29, 10, 0, 14), box(40, 16, 0, 0, 30))))
    for name, icon in ICONS.items():
        s.icon(name, ROOT / "assets" / "ui" / "icons_line" / f"{icon}.png")
    return s


def pads() -> Sheet:
    s = Sheet(SIDE // 2)
    # What stands behind a letter or a shape: the round button, the bumper, the trigger (the left ones' mirror
    # is drawn by turning the cell over), the stick from above, the small round one.
    s.shape("round", disc(56))
    s.shape("round_edge", ring(54, 3))
    bumper = box(58, 26, 22)
    s.shape("bumper", bumper)
    s.shape("bumper_edge", edge(box(56, 24, 20), 3))
    trigger = poly([(-50, 40), (-50, -6), (-44, -26), (-30, -42), (-8, -50), (50, -50), (50, 40), (42, 48), (-42, 48)])
    s.shape("trigger", trigger)
    s.shape("trigger_edge", lambda x, y: abs(trigger(x, y) + 3) - 3)
    s.shape("stick", join(ring(54, 3), disc(38)))
    s.shape("stick_press", join(ring(54, 3), disc(38), poly([(-12, -62), (12, -62), (0, -46)])))
    s.shape("pill", box(44, 24, 24))
    # The four shapes.
    s.shape("shape_down", join(stroke([(-22, -22), (22, 22)], 5), stroke([(-22, 22), (22, -22)], 5)))
    s.shape("shape_right", ring(26, 5))
    s.shape("shape_left", stroke([(-22, -22), (22, -22), (22, 22), (-22, 22)], 5, True))
    s.shape("shape_up", stroke([(0, -28), (28, 19), (-28, 19)], 5, True))
    # A pad with neither: the four buttons, the one meant filled.
    spots = {"down": (0, 32), "right": (32, 0), "left": (-32, 0), "up": (0, -32)}
    for name, (x, y) in spots.items():
        s.shape(f"face_{name}", join(disc(19, x, y), *(ring(16, 2.5, *at) for n, at in spots.items() if n != name)))
    # The directions: the cross, the arm meant filled.
    a, b = 17, 52
    cross = poly([(-a, -b), (a, -b), (a, -a), (b, -a), (b, a), (a, a), (a, b), (-a, b), (-a, a), (-b, a), (-b, -a), (-a, -a)])
    line = lambda x, y: abs(cross(x, y) + 2.5) - 2.5
    arms = {"pad_up": poly([(-a, -b), (a, -b), (a, -a), (0, -2), (-a, -a)]), "pad_down": poly([(-a, b), (a, b), (a, a), (0, 2), (-a, a)]),
            "pad_left": poly([(-b, -a), (-b, a), (-a, a), (-2, 0), (-a, -a)]), "pad_right": poly([(b, -a), (b, a), (a, a), (2, 0), (a, -a)])}
    for name, arm in arms.items():
        s.shape(name, join(line, arm))
    s.shape("pad_all", line)
    # The two small ones in the middle.
    s.shape("menu", join(*(stroke([(-24, y), (24, y)], 4.5) for y in (-16, 0, 16))))
    s.shape("windows", join(edge(box(20, 15, 2, -8, -7), 4), cut(edge(box(20, 15, 2, 9, 8), 4), box(24, 19, 2, -8, -7))))
    s.shape("dots", join(disc(6, -22, 0), disc(6, 0, 0), disc(6, 22, 0)))
    # The gamepad itself, and a finger, a mouse: which hand a setting is for.
    body = poly([(-34, -26), (34, -26), (50, -14), (58, 26), (48, 38), (38, 34), (22, 14), (-22, 14), (-38, 34), (-48, 38), (-58, 26), (-50, -14)])
    s.shape("gamepad", cut(body, disc(7, -26, -6), disc(5, 26, -14), disc(5, 34, -6), disc(5, 18, -6), disc(5, 26, 2)))
    s.shape("finger", join(stroke([(-4, 10), (-4, -30)], 9), poly([(-13, 6), (30, 6), (34, 14), (28, 46), (-6, 46), (-30, 18), (-24, 10), (-13, 18)]), arc(22, 3.5, 200, 340, -4, -30)))
    s.shape("mouse", join(edge(box(26, 40, 26), 4.5), stroke([(0, -26), (0, -10)], 5)))
    return s


def main():
    sheets = {"Touch": touch(), "Pads": pads()}
    lines = ["// The cells of T_Touch and T_Pads, in their order (written by Tools/draw_hands.py: not by hand).",
             f"static constexpr int32 CellsAcross = {SIDE // CELL};", ""]
    for name, s in sheets.items():
        s.save(f"T_{name}")
        lines.append(f"static const TCHAR* const {name}Cells[] = {{")
        for i in range(0, len(s.names), 8):
            lines.append("\t" + " ".join(f'TEXT("{n}"),' for n in s.names[i:i + 8]))
        lines += ["};", f"static constexpr int32 {name}Rows = {s.height // CELL};", ""]
    CELLS.write_text("\n".join(lines[:-1]) + "\n", encoding="utf-8")
    print("wrote", CELLS.relative_to(ROOT))


if __name__ == "__main__":
    main()
