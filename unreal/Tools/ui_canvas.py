"""A small picture-maker for the interface's icons (standard library only): filled shapes on a fine grid,
averaged down to a smooth white picture whose alpha is the shape; and PNG read and written. Used by
draw_ui.py. Our own work: nothing is read but what the caller names.
"""

from __future__ import annotations

import math
import pathlib
import struct
import zlib

FINE = 4  # grid lines to a pixel, each way


class Canvas:
    """Shapes in units of the picture's own pixels (or of `unit` of them), y down."""

    def __init__(self, w: int, h: int, unit: float = 1.0, fine: int = FINE):
        self.w, self.h, self.unit, self.fine = w, h, unit, fine
        self.gw, self.gh = w * fine, h * fine
        self.rows = [bytearray(self.gw) for _ in range(self.gh)]

    # ---- shapes ----

    def poly(self, pts, on=True, holes=()):
        """A polygon (even-odd with its holes); on=False cuts it out of what is there."""
        k = self.unit * self.fine
        rings = [[(x * k, y * k) for x, y in ring] for ring in (pts, *holes)]
        ys = [y for ring in rings for _, y in ring]
        fill = b"\x01" if on else b"\x00"
        for gy in range(max(0, int(min(ys))), min(self.gh, int(max(ys)) + 1)):
            y = gy + 0.5
            xs = []
            for ring in rings:
                x0, y0 = ring[-1]
                for x1, y1 in ring:
                    if (y0 <= y) != (y1 <= y):
                        xs.append(x0 + (y - y0) * (x1 - x0) / (y1 - y0))
                    x0, y0 = x1, y1
            xs.sort()
            row = self.rows[gy]
            for a, b in zip(xs[::2], xs[1::2]):
                i, j = max(0, int(a + 0.5)), min(self.gw, int(b + 0.5))
                if j > i:
                    row[i:j] = fill * (j - i)
        return self

    def rect(self, x, y, w, h, r=0.0, on=True):
        if r <= 0:
            return self.poly([(x, y), (x + w, y), (x + w, y + h), (x, y + h)], on)
        r = min(r, w / 2, h / 2)
        pts = []
        for cx, cy, a in ((x + w - r, y + r, -90), (x + w - r, y + h - r, 0), (x + r, y + h - r, 90), (x + r, y + r, 180)):
            pts += [(cx + r * math.cos(math.radians(a + d)), cy + r * math.sin(math.radians(a + d))) for d in range(0, 91, 10)]
        return self.poly(pts, on)

    def disc(self, x, y, r, on=True, inner=0.0):
        ring = lambda q: [(x + q * math.cos(math.tau * i / 72), y + q * math.sin(math.tau * i / 72)) for i in range(72)]
        return self.poly(ring(r), on, holes=(ring(inner),) if inner > 0 else ())

    def ellipse(self, x, y, rx, ry, turn=0.0, on=True):
        c, s = math.cos(math.radians(turn)), math.sin(math.radians(turn))
        pts = []
        for i in range(72):
            a, b = rx * math.cos(math.tau * i / 72), ry * math.sin(math.tau * i / 72)
            pts.append((x + a * c - b * s, y + a * s + b * c))
        return self.poly(pts, on)

    def line(self, pts, width, on=True, close=False, round_ends=True):
        """A stroke through the points, its corners round."""
        path = list(pts) + ([pts[0]] if close else [])
        for (x0, y0), (x1, y1) in zip(path, path[1:]):
            d = math.hypot(x1 - x0, y1 - y0)
            if d < 1e-9:
                continue
            nx, ny = (y1 - y0) / d * width / 2, -(x1 - x0) / d * width / 2
            self.poly([(x0 + nx, y0 + ny), (x1 + nx, y1 + ny), (x1 - nx, y1 - ny), (x0 - nx, y0 - ny)], on)
        inner = path if (round_ends or close) else path[1:-1]
        for x, y in inner:
            self.disc(x, y, width / 2, on)
        return self

    def arc(self, x, y, r, a0, a1, width, on=True, round_ends=True):
        """Degrees, clockwise from the right."""
        n = max(4, int(abs(a1 - a0) / 5))
        pts = [(x + r * math.cos(math.radians(a0 + (a1 - a0) * i / n)), y + r * math.sin(math.radians(a0 + (a1 - a0) * i / n))) for i in range(n + 1)]
        out = [(x + (r + width / 2) * math.cos(math.radians(a0 + (a1 - a0) * i / n)), y + (r + width / 2) * math.sin(math.radians(a0 + (a1 - a0) * i / n))) for i in range(n + 1)]
        inn = [(x + (r - width / 2) * math.cos(math.radians(a0 + (a1 - a0) * i / n)), y + (r - width / 2) * math.sin(math.radians(a0 + (a1 - a0) * i / n))) for i in range(n + 1)]
        self.poly(out + inn[::-1], on)
        if round_ends:
            self.disc(*pts[0], width / 2, on)
            self.disc(*pts[-1], width / 2, on)
        return self

    # ---- the picture ----

    def alpha(self) -> list[bytes]:
        """A row of alphas per picture row."""
        out = []
        fine = self.fine
        full = fine * fine
        level = bytes(min(255, round(i * 255 / full)) for i in range(full + 1)) + bytes(255 - full)
        for y in range(self.h):
            rows = self.rows[y * fine:(y + 1) * fine]
            sums = bytes(map(sum, zip(*(r[dx::fine] for r in rows for dx in range(fine)))))
            out.append(sums.translate(level))
        return out

    def save(self, path: pathlib.Path):
        write_alpha(path, self.alpha())


def write_alpha(path: pathlib.Path, rows: list[bytes]):
    """White with this alpha."""
    out = []
    for r in rows:
        line = bytearray(b"\xff" * (len(r) * 4))
        line[3::4] = r
        out.append(bytes(line))
    write_png(path, len(rows[0]), len(rows), out)


def write_png(path: pathlib.Path, w: int, h: int, rows: list[bytes], channels: int = 4):
    """8-bit RGBA (or RGB: channels=3) rows."""
    path.parent.mkdir(parents=True, exist_ok=True)
    chunk = lambda t, d: struct.pack(">I", len(d)) + t + d + struct.pack(">I", zlib.crc32(t + d))
    kind = {4: 6, 3: 2}[channels]
    data = zlib.compress(b"".join(b"\x00" + r for r in rows), 9)
    path.write_bytes(b"\x89PNG\r\n\x1a\n" + chunk(b"IHDR", struct.pack(">IIBBBBB", w, h, 8, kind, 0, 0, 0)) + chunk(b"IDAT", data) + chunk(b"IEND", b""))


def read_png(path: pathlib.Path) -> tuple[int, int, list[bytearray]]:
    """An 8-bit PNG as RGBA rows (grey, grey and alpha, RGB, palette and RGBA; not interlaced)."""
    raw = path.read_bytes()
    at, idat, palette, clear = 8, b"", b"", b""
    w = h = kind = 0
    while at < len(raw):
        n, t = struct.unpack(">I4s", raw[at:at + 8])
        d = raw[at + 8:at + 8 + n]
        if t == b"IHDR":
            w, h, depth, kind, _, _, lace = struct.unpack(">IIBBBBB", d)
            if depth != 8 or lace:
                raise ValueError(f"{path}: only 8-bit, not interlaced")
        elif t == b"PLTE":
            palette = d
        elif t == b"tRNS":
            clear = d
        elif t == b"IDAT":
            idat += d
        at += 12 + n
    n = {0: 1, 2: 3, 3: 1, 4: 2, 6: 4}[kind]
    data, stride, prev, rows = zlib.decompress(idat), w * n, bytearray(w * n), []
    for y in range(h):
        f, line = data[y * (stride + 1)], bytearray(data[y * (stride + 1) + 1:(y + 1) * (stride + 1)])
        for i in range(stride):
            a = line[i - n] if i >= n else 0
            b = prev[i]
            c = prev[i - n] if i >= n else 0
            if f == 1:
                line[i] = (line[i] + a) & 255
            elif f == 2:
                line[i] = (line[i] + b) & 255
            elif f == 3:
                line[i] = (line[i] + (a + b) // 2) & 255
            elif f == 4:
                p = a + b - c
                pa, pb, pc = abs(p - a), abs(p - b), abs(p - c)
                line[i] = (line[i] + (a if pa <= pb and pa <= pc else b if pb <= pc else c)) & 255
        prev = line
        out = bytearray(b"\xff" * (w * 4))
        if kind == 6:
            out[:] = line
        elif kind == 2:
            for ch in range(3):
                out[ch::4] = line[ch::3]
        elif kind in (0, 4):
            for ch in range(3):
                out[ch::4] = line[::n]
            if kind == 4:
                out[3::4] = line[1::2]
        else:
            for x, i in enumerate(line):
                out[x * 4:x * 4 + 3] = palette[i * 3:i * 3 + 3]
                out[x * 4 + 3] = clear[i] if i < len(clear) else 255
        rows.append(out)
    return w, h, rows


def fit(rows: list[bytearray], w: int, h: int, side_w: int, side_h: int, air: float = 0.06, floor: int = 12) -> list[bytes]:
    """The drawn part of a picture (alpha over `floor`), centred and scaled to side_w x side_h with `air`
    round it (a share of the side), averaged by area: icons drawn small and large in their squares come
    out the same size."""
    x0, y0, x1, y1 = w, h, 0, 0
    for y, r in enumerate(rows):
        a = r[3::4]
        first = next((x for x, v in enumerate(a) if v > floor), None)
        if first is None:
            continue
        last = w - 1 - next(x for x, v in enumerate(reversed(a)) if v > floor)
        x0, x1, y0, y1 = min(x0, first), max(x1, last + 1), min(y0, y), max(y1, y + 1)
    if x1 <= x0:
        return [bytes(side_w * 4)] * side_h
    room_w, room_h = side_w * (1 - 2 * air), side_h * (1 - 2 * air)
    k = max((x1 - x0) / room_w, (y1 - y0) / room_h)  # source pixels to one of ours
    ox, oy = (x0 + x1) / 2 - side_w * k / 2, (y0 + y1) / 2 - side_h * k / 2
    out = []
    n = max(1, math.ceil(k))
    for y in range(side_h):
        line = bytearray(side_w * 4)
        for x in range(side_w):
            r = g = b = a = 0.0
            for j in range(n):
                sy = oy + (y + (j + 0.5) / n) * k - 0.5
                iy = math.floor(sy)
                fy = sy - iy
                for i in range(n):
                    sx = ox + (x + (i + 0.5) / n) * k - 0.5
                    ix = math.floor(sx)
                    fx = sx - ix
                    for yy, wy in ((iy, 1 - fy), (iy + 1, fy)):
                        if not 0 <= yy < h or wy <= 0:
                            continue
                        row = rows[yy]
                        for xx, wx in ((ix, 1 - fx), (ix + 1, fx)):
                            if 0 <= xx < w and wx > 0:
                                p = xx * 4
                                q = row[p + 3] * wx * wy
                                a += q
                                r += row[p] * q
                                g += row[p + 1] * q
                                b += row[p + 2] * q
            if a > 0:
                line[x * 4:x * 4 + 4] = bytes((min(255, round(r / a)), min(255, round(g / a)), min(255, round(b / a)), min(255, round(a / n / n))))
            else:
                line[x * 4:x * 4 + 3] = b"\xff\xff\xff"
        out.append(bytes(line))
    return out
