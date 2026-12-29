"""The weapons' pictures for the interface: each gun of Content/Data/Weapons.csv drawn from the side as a
clean white shape, from its own row (its class, its barrel by its reach, its magazine by its rounds, a
scope where it has one) and small choices fixed by its name (stock, sights, grip), so that no two are
the same. No real weapon is copied and none is named. Our own work; used by draw_ui.py.
"""

from __future__ import annotations

import csv
import math
import pathlib
import random

from ui_canvas import Canvas

W, H = 512, 128


def turned(pts, x, y, deg):
    c, s = math.cos(math.radians(deg)), math.sin(math.radians(deg))
    return [(x + (px - x) * c - (py - y) * s, y + (px - x) * s + (py - y) * c) for px, py in pts]


class Gun:
    """Draws muzzle to the right; `AXIS` is the bore's line."""

    AXIS = 48.0

    def __init__(self, row: dict):
        self.c = Canvas(W, H)
        self.row = row
        self.r = random.Random("wow-gun-" + row["Name"])
        self.kind = row["Category"]
        self.rounds = int(row["Magazine"])
        self.reach = float(row["MaxRange"])

    def one(self, *choices):
        return self.r.choice(choices)

    # ---- parts ----

    def grip(self, x, y, size=1.0, lean=16):
        pts = [(x, y - 4), (x + 25 * size, y - 4), (x + 22 * size, y + 10 * size), (x + 23 * size, y + 38 * size), (x + 4 * size, y + 40 * size), (x + 3 * size, y + 10 * size)]
        self.c.poly(turned(pts, x + 12, y, lean))

    def guard(self, x, y, w=28):
        self.c.line([(x, y), (x + 1, y + 13), (x + w - 5, y + 14), (x + w, y)], 3.2)
        self.c.line([(x + w * 0.42, y), (x + w * 0.5, y + 6), (x + w * 0.42, y + 10)], 3)

    def curved_mag(self, x, y, w, length, bend):
        """A box magazine bending forward by `bend` degrees over its length."""
        left, right = [], []
        n = 12
        for i in range(n + 1):
            t = i / n
            a = math.radians(bend * t)
            cx = x + (length * (1 - math.cos(a)) / math.radians(bend) if bend > 0.5 else 0)
            cy = y + (length * math.sin(a) / math.radians(bend) if bend > 0.5 else length * t)
            nx, ny = math.cos(a), -math.sin(a)
            left.append((cx - nx * w / 2, cy - ny * w / 2))
            right.append((cx + nx * w / 2, cy + ny * w / 2))
        self.c.poly(left + right[::-1])
        for i in (4, 7, 10):  # its ribs
            self.c.line([left[i], right[i]], 1.5, on=False, round_ends=False)

    def drum(self, x, y, r):
        self.c.disc(x, y, r).disc(x, y, r * 0.62, on=False).disc(x, y, r * 0.5)
        self.c.rect(x - 9, y - r - 8, 18, 14)

    def magazine(self, x, y, w=24):
        n = self.rounds
        if n >= 75:
            self.drum(x, y + 27, 24)
        elif n >= 40:
            self.curved_mag(x, y - 2, w, 58, self.one(18, 34))
        elif n >= 25:
            self.curved_mag(x, y - 2, w, self.one(42, 46), self.one(0.4, 14, 30))
        elif n >= 15:
            self.curved_mag(x, y - 2, w, 32, self.one(0.4, 10))
        else:
            self.c.rect(x - w / 2, y - 2, w, self.one(16, 20, 24), 2)

    def rail(self, x0, x1, y):
        self.c.rect(x0, y, x1 - x0, 6)
        x = x0 + 5
        while x < x1 - 4:
            self.c.rect(x, y - 0.5, 3.2, 3.4, on=False)
            x += 8.2

    def barrel(self, x0, x1, thick=6.0, y=None, muzzle=None):
        y = self.AXIS if y is None else y
        self.c.rect(x0, y - thick / 2, x1 - x0, thick)
        m = muzzle or self.one("brake", "cage", "plain", "can")
        if m == "brake":
            self.c.rect(x1 - 22, y - thick / 2 - 3, 24, thick + 6, 2)
            for i in range(3):
                self.c.rect(x1 - 18 + i * 6.5, y - thick / 2 - 3, 2.4, thick / 2 + 1, on=False)
        elif m == "cage":
            self.c.rect(x1 - 16, y - thick / 2 - 2.5, 18, thick + 5, 2.5)
            self.c.rect(x1 - 12, y - 1.2, 11, 2.4, on=False)
        elif m == "can":
            self.c.rect(x1 - 58, y - 8, 60, 16, 3)
            self.c.rect(x1 - 50, y - 8, 1.6, 16, on=False).rect(x1 - 10, y - 8, 1.6, 16, on=False)
        else:
            self.c.rect(x1 - 5, y - thick / 2 - 1.6, 7, thick + 3.2, 1)

    def iron(self, back, front, y):
        self.c.poly([(back, y), (back + 4, y - 12), (back + 10, y - 12), (back + 14, y)]).disc(back + 7, y - 8, 2, on=False)
        self.c.poly([(front, y), (front + 3, y - 13), (front + 7, y - 13), (front + 11, y)])

    def optic(self, x, y, kind):
        c = self.c
        if kind == "dot":
            c.rect(x + 3, y - 6, 26, 7).rect(x, y - 22, 32, 17, 6).rect(x + 5, y - 18, 22, 9, 3, on=False)
        elif kind == "holo":
            c.rect(x, y - 8, 40, 9, 1.5).poly([(x + 8, y - 6), (x + 12, y - 27), (x + 34, y - 27), (x + 36, y - 6)]).rect(x + 15, y - 23, 15, 12, 2, on=False)
        elif kind == "prism":
            c.rect(x + 8, y - 7, 32, 8).poly([(x, y - 22), (x + 14, y - 22), (x + 20, y - 26), (x + 42, y - 26), (x + 54, y - 20), (x + 54, y - 7), (x + 40, y - 6), (x, y - 9)])
            c.rect(x + 22, y - 30, 12, 6, 1.5)
        else:  # a long scope: `kind` its length
            n = kind
            c.rect(x + n * 0.28, y - 9, 9, 10).rect(x + n * 0.66, y - 9, 9, 10)
            c.rect(x + 14, y - 18, n - 30, 9)
            c.poly([(x, y - 22), (x + 22, y - 21), (x + 30, y - 18), (x + 30, y - 9), (x + 22, y - 6), (x, y - 5)])
            c.poly([(x + n - 40, y - 18), (x + n - 24, y - 24), (x + n, y - 25), (x + n, y - 2), (x + n - 24, y - 3), (x + n - 40, y - 9)])
            c.rect(x + n * 0.44, y - 27, 15, 11, 2).rect(x + n * 0.46, y - 9, 11, 5, 1.5)

    def stock(self, x, kind):
        """Its end at 14, joined to the body at `x`."""
        c, y = self.c, self.AXIS
        if kind == "tube":
            c.rect(60, y - 6, x - 60 + 4, 11, 2)
            c.poly([(16, y - 9), (74, y - 10), (82, y + 3), (62, y + 6), (40, y + 36), (17, y + 37)])
            c.poly([(28, y + 6), (52, y + 5), (36, y + 27), (28, y + 27)], on=False)
            c.rect(14, y - 9, 4, 46, 1.5)
        elif kind == "solid":
            c.poly([(x + 6, y - 9), (x + 6, y + 14), (x - 28, y + 14), (22, y + 40), (15, y + 38), (15, y - 4), (x - 40, y - 8)])
            c.line([(21, y - 2), (21, y + 38)], 2, on=False, round_ends=False)
        elif kind == "frame":
            c.line([(x + 2, y - 4), (20, y - 4), (17, y + 36), (28, y + 36), (x + 2, y + 10)], 7)
            c.rect(14, y - 8, 7, 48, 2)
        elif kind == "thumb":  # a rifleman's stock with a cheek piece and a thumb hole
            c.poly([(x + 6, y - 6), (x + 6, y + 18), (x - 10, y + 20), (x - 34, y + 22), (24, y + 42), (15, y + 40), (15, y - 2), (58, y - 6), (62, y - 13), (x - 34, y - 13), (x - 30, y - 6)])
            c.ellipse(x - 26, y + 9, 13, 6, 12, on=False)
        elif kind == "short":
            c.line([(x + 2, y + 2), (52, y + 2), (50, y + 30), (x - 20, y + 20)], 6)
            c.rect(46, y - 5, 7, 42, 2)

    def bipod(self, x, y):
        self.c.line([(x, y), (x - 16, y + 48)], 4).line([(x + 4, y), (x + 16, y + 48)], 4)
        self.c.line([(x - 21, y + 48), (x - 11, y + 48)], 4).line([(x + 11, y + 48), (x + 21, y + 48)], 4)

    # ---- whole guns ----

    def rifle(self, short=0.0):
        c, y = self.c, self.AXIS
        old = self.row["Model"] in ("AK47", "M14")
        self.stock(124, self.one("solid", "frame") if old else self.one("tube", "tube", "frame", "thumb"))
        body = 246 - short * 26
        end = 498 - short * 90 - self.r.randint(0, 26)
        hand = end - self.r.randint(74, 108) + short * 20
        top = y - 13
        if old:
            c.poly([(118, y - 8), (136, top), (body, top), (body + 6, y - 6), (body + 6, y + 14), (126, y + 14)])
            c.poly([(body, y - 4), (hand - 20, y - 4), (hand - 8, y + 2), (hand - 12, y + 13), (body, y + 15)])
            c.rect(body + 4, y - 12, hand - body + 6, 5, 2)
            c.rect(body + 14, y - 3.5, hand - body - 40, 2, on=False)
            self.barrel(hand - 12, end, 5.5)
            c.poly([(end - 34, y - 2), (end - 31, y - 18), (end - 26, y - 18), (end - 23, y - 2)])
            c.poly([(body - 8, top + 2), (body + 6, top - 7), (body + 14, top - 7), (body + 14, top + 2)])
        else:
            c.poly([(118, top + 4), (128, top), (body, top), (body, y + 10), (118, y + 10)])
            c.poly([(130, y + 8), (232 - short * 20, y + 8), (232 - short * 20, y + 24), (206 - short * 20, y + 26), (134, y + 18)])
            c.rect(150, y - 8, 34, 8, 1.5, on=False).rect(152, y - 6, 30, 5, 1)
            c.rect(body - 1, top + 2, hand - body, 24, 3)
            style = self.one("slots", "holes", "rail")
            x = body + 10
            while x < hand - 18:
                if style == "slots":
                    c.rect(x, y - 3, 11, 4, 2, on=False)
                elif style == "holes":
                    c.disc(x + 4, y - 1, 3, on=False)
                else:
                    c.rect(x, y + 11, 3.4, 3.6, on=False)
                x += {"slots": 17, "holes": 13, "rail": 8}[style]
            self.rail(128, hand - 4, top - 5)
            self.barrel(hand - 2, end, 6)
            if self.one(True, True, False):
                c.poly([(hand + 8, y - 2), (hand + 12, top - 4), (hand + 18, top - 4), (hand + 20, y - 2)])
        self.grip(142, y + 20, 0.98, 18)
        self.guard(170, y + 22, 26)
        self.magazine(214 - short * 18, y + 24, 25)
        if self.one(True, False) and not old:
            at = body + (hand - body) * self.one(0.5, 0.7)
            if self.one(True, False):
                c.poly([(at, y + 12), (at + 14, y + 12), (at + 12, y + 40), (at + 1, y + 41)])
            else:
                c.poly([(at - 8, y + 12), (at + 20, y + 12), (at + 6, y + 30), (at - 4, y + 28)])
        if self.row["bScope"] == "True":
            self.optic(142, top - 4, self.one(112, 126))
        else:
            sight = self.one("dot", "holo", "prism", "iron") if not old else self.one("iron", "dot", "iron")
            if sight == "iron":
                if not old:
                    self.iron(136, hand - 24, top - 4)
            else:
                self.optic(self.one(158, 170), top - (4 if not old else 0), sight)

    def smg(self):
        c, y = self.c, self.AXIS
        boxy = self.row["Model"] == "Mac10"
        end = 400 + self.r.randint(-16, 26)
        if boxy:
            self.stock(170, self.one("short", "frame"))
            c.rect(160, y - 16, 150, 34, 3).rect(196, y - 11, 40, 7, 1.5, on=False).rect(168, y + 6, 120, 2, on=False)
            self.grip(212, y + 20, 1.0, 6)
            c.rect(216, y + 46, 20, 24 + min(16, self.rounds * 0.4), 2)
            self.guard(240, y + 18, 30)
            self.barrel(308, end - 6, 9, muzzle=self.one("can", "plain", "brake"))
            self.rail(176, 300, y - 21)
            if self.one(True, False):
                self.optic(206, y - 20, "dot")
            else:
                self.iron(170, 292, y - 20)
        else:
            self.stock(158, self.one("frame", "tube", "short"))
            c.poly([(150, y - 10), (166, y - 14), (300, y - 14), (300, y + 10), (276, y + 20), (150, y + 18)])
            c.rect(206, y - 8, 36, 7, 1.5, on=False)
            c.poly([(298, y - 13), (end - 62, y - 13), (end - 58, y - 8), (end - 58, y + 9), (end - 70, y + 13), (298, y + 12)])
            for i in range(self.one(3, 4)):
                c.rect(312 + i * 13, y - 4, 6, 6, 3, on=False)
            self.barrel(end - 60, end, 7, muzzle=self.one("plain", "can", "cage"))
            self.grip(186, y + 18, 0.96, 14)
            self.guard(214, y + 19, 27)
            self.curved_mag(256, y + 16, 19, 36 + min(20, self.rounds * 0.5), self.one(0.4, 16, 26))
            self.rail(170, 296, y - 19)
            s = self.one("dot", "holo", "iron")
            if s == "iron":
                self.iron(168, end - 80, y - 17)
            else:
                self.optic(206, y - 18, s)

    def sniper(self):
        c, y = self.c, self.AXIS
        chassis = self.one(True, False)
        self.stock(136, "thumb" if not chassis else self.one("tube", "frame"))
        end = 502 - self.r.randint(0, 14)
        c.poly([(128, y - 10), (262, y - 10), (268, y - 5), (268, y + 14), (128, y + 16)])
        c.poly([(150, y + 12), (300, y + 12), (344 if chassis else 330, y + 4), (344 if chassis else 330, y - 3), (262, y - 3)])
        if chassis:
            for i in range(4):
                c.rect(276 + i * 15, y + 1, 8, 4, 2, on=False)
        self.barrel(262, end, self.one(7, 8.5), muzzle=self.one("brake", "brake", "can"))
        if self.one(True, False):
            for x in range(290, int(end) - 60, 9):
                c.rect(x, y - 1, 5, 1.6, on=False)
        self.grip(150, y + 18, 0.95, 26 if not chassis else 14)
        self.guard(180, y + 18, 26)
        c.rect(214, y + 14, 28, 12 + min(18, self.rounds * 1.6), 2)
        c.line([(196, y - 2), (188, y + 12)], 4).disc(187, y + 14, 5)  # the bolt
        self.rail(150, 258, y - 15)
        self.optic(138, y - 14, self.one(132, 146, 158))
        if self.one(True, True, False):
            self.bipod(self.one(318, 336), y + 6)

    def lmg(self):
        c, y = self.c, self.AXIS
        self.stock(130, self.one("solid", "frame", "tube"))
        end = 500 - self.r.randint(0, 16)
        c.poly([(122, y - 14), (268, y - 14), (276, y - 8), (276, y + 14), (240, y + 22), (122, y + 20)])
        c.poly([(150, y - 14), (158, y - 21), (252, y - 21), (260, y - 14)])
        c.rect(160, y - 6, 88, 2.4, on=False).rect(176, y + 4, 56, 2.4, on=False)
        c.rect(274, y - 9, 70, 21, 3)
        for i in range(5):
            c.disc(286 + i * 12, y + 1, 3.2, on=False)
        self.barrel(340, end, 8, muzzle=self.one("cage", "brake"))
        c.rect(300, y + 9, end - 380, 5, 2)
        c.poly([(end - 40, y - 3), (end - 37, y - 20), (end - 32, y - 20), (end - 29, y - 3)])
        self.grip(150, y + 20, 1.0, 14)
        self.guard(178, y + 21, 27)
        if self.rounds >= 90 or self.one(True, False):
            c.rect(208, y + 18, 58, 46, 5).rect(214, y + 26, 46, 2, on=False).line([(212, y + 58), (262, y + 58)], 2, on=False)
            c.line([(236, y + 8), (236, y + 20)], 18, round_ends=False)
        else:
            self.drum(236, y + 40, 25)
        self.bipod(self.one(382, 398), y + 9)
        c.line([(282, y - 12), (288, y - 28), (322, y - 28), (326, y - 10)], 5)  # the carrying handle
        if self.one(True, False):
            self.optic(176, y - 20, self.one("dot", "holo", "prism"))

    def shotgun(self):
        c, y = self.c, self.AXIS
        fed = self.rounds > 8
        end = 486 + self.r.randint(-22, 14)
        self.stock(150, self.one("solid", "solid", "thumb", "frame") if not fed else "tube")
        c.poly([(142, y - 10), (152, y - 14), (246, y - 14), (252, y - 8), (252, y + 12), (238, y + 18), (142, y + 16)])
        c.rect(196, y - 8, 38, 8, 2, on=False)
        self.barrel(248, end, 9, y=y - 7, muzzle="plain")
        c.rect(248, y + 1, end - 248 - self.one(12, 40, 60), 9, 3)
        c.rect(end - 74, y - 12, 7, 24, 2)
        px = self.one(296, 310)
        c.rect(px, y - 2, 84, 17, 6)
        for i in range(7):
            c.rect(px + 10 + i * 10, y + 1, 3, 11, 1.5, on=False)
        self.grip(166, y + 16, 0.95, 22)
        self.guard(194, y + 17, 28)
        if fed:
            self.curved_mag(234, y + 14, 27, 44, 6)
        c.disc(end - 6, y - 13, 2.6)
        if self.one(True, False):
            self.rail(152, 244, y - 19)
            if self.one(True, False):
                self.optic(178, y - 18, self.one("dot", "holo"))
        elif self.one(True, False):
            for i in range(5):
                c.rect(150 + i * 13, y + 5, 7, 9, 3, on=False)

    def pistol(self):
        # (Drawn larger than its place among the long guns: seen alone it fills the picture.)
        c = self.c
        long = self.row["Model"] == "Tec9"
        end = 372 + self.r.randint(-14, 22)
        top, low = 18, 50
        c.poly([(150, top + 3), (156, top), (end - 3, top), (end, top + 4), (end, low - 4), (end - 8, low), (150, low)])
        cut = self.one(5, 7)
        for i in range(cut):
            c.poly(turned([(162 + i * 6, top + 5), (164.6 + i * 6, top + 5), (164.6 + i * 6, low - 6), (162 + i * 6, low - 6)], 162 + i * 6, 34, 10), on=False)
        c.rect(236, top - 1, 42, 9, 1, on=False).rect(238, top + 1.5, 38, 6, 1)
        c.rect(156, top - 6, 12, 7, 1).rect(end - 18, top - 5, 7, 6, 1)
        c.poly([(158, low - 2), (end - 22, low - 2), (end - 24, low + 12), (262, low + 14), (232, low + 18), (166, low + 14), (150, low + 4)])
        if self.one(True, False):
            for i in range(4):
                c.rect(end - 74 + i * 11, low + 8, 5, 5, on=False)
        grip = [(154, low + 2), (222, low + 8), (212, low + 42), (206, low + 74), (140, low + 74), (146, low + 40), (150, low + 16)]
        c.poly(turned(grip, 180, low, 5))
        for i in range(4):
            c.line(turned([(160, low + 26 + i * 10), (196, low + 26 + i * 10)], 180, low, 5), 2.2, on=False)
        c.rect(132, low + 70, 74, 6, 2)
        c.line([(222, low + 10), (224, low + 34), (262, low + 34), (270, low + 12)], 5)
        c.line([(240, low + 10), (244, low + 20), (238, low + 28)], 4.4)
        if self.one(True, False):
            c.poly([(148, top + 6), (136, top - 2), (142, top - 6), (152, top + 2)])
        if long:
            c.rect(end - 4, 26, 60, 12, 2)
            for i in range(4):
                c.disc(end + 10 + i * 12, 32, 2.6, on=False)
            c.rect(252, low + 10, 26, 58, 2)
        elif self.one(True, False, False):
            c.rect(end - 4, 25, 74, 18, 3)
        elif self.one(True, False):
            c.rect(end - 74, low + 12, 44, 12, 2)

    def draw(self) -> Canvas:
        {"assault_rifle": self.rifle, "dmr": self.dmr, "smg": self.smg, "sniper": self.sniper, "lmg": self.lmg, "shotgun": self.shotgun,
         "pistol": self.pistol}[self.kind]()
        return self.c

    def dmr(self):
        self.rifle(short=-0.1)


def rows(table: pathlib.Path) -> list[dict]:
    with open(table, encoding="utf-8", newline="") as f:
        return list(csv.DictReader(f))


def draw_all(table: pathlib.Path, out: pathlib.Path) -> list[str]:
    names = []
    for row in rows(table):
        Gun(row).draw().save(out / f"gun_{row['Name']}.png")
        names.append(f"gun_{row['Name']}")
    return names
