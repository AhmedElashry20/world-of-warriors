"""Makes every picture the interface is built from, into unreal/Import/Ui (not in git), for
import_ui.py. Two sources, both the game's own: the owner's icons in assets/ui (trimmed and brought to
one size, so they sit alike in a row), and the shapes drawn here from numbers: the menu's icons, the
hours of the day, the modes, the mouse and gamepad, the Najdi and eight-pointed-star ornament, soft
shadows and shades, a silhouette of every weapon in the table (draw_guns.py), and the small map of each
place from its own data (data/maps/<city>.json: OpenStreetMap, ODbL, as the city itself).

    python3 unreal/Tools/draw_ui.py [icons|guns|maps|wide]     (all of them without a word; wide: only the maps of the districts of today)
"""

from __future__ import annotations

import json
import math
import pathlib
import shutil
import sys

sys.path.insert(0, str(pathlib.Path(__file__).resolve().parent))
import city_map  # noqa: E402
import draw_guns  # noqa: E402
from ui_canvas import Canvas, fit, read_png, write_alpha, write_png  # noqa: E402

ROOT = pathlib.Path(__file__).resolve().parents[2]
ART = ROOT / "assets" / "ui"
OUT = ROOT / "unreal" / "Import" / "Ui"
SIDE = 128

# The owner's icons the game shows (assets/ui/icons, white on nothing).
KEPT = """ammo_box backpack_l backpack_m backpack_s bandage btn_aim btn_boost btn_crouch btn_fire btn_fire_mode btn_fist btn_heal
btn_interact btn_inventory btn_jump btn_kneel btn_lean_left btn_lean_right btn_lie btn_look btn_map btn_melee btn_mic btn_prone
btn_settings btn_sprint btn_switch_weapon btn_throw btn_view first_aid flashbang grenade_frag grenade_smoke helmet_1 helmet_2
helmet_3 hud_ally hud_ammo hud_armor hud_enemy hud_footsteps hud_grenade hud_headshot hud_health hud_kill hud_objective hud_pickup
hud_ping hud_power hud_reload hud_revive hud_zone_warning knife map_plane parachute scope_4x streak_uav suppressor vest_1 vest_2 vest_3
wpn_assault_rifle wpn_lmg wpn_pistol wpn_shotgun wpn_smg wpn_sniper""".split()


def canvas(w=SIDE, h=SIDE) -> Canvas:
    return Canvas(w, h, unit=SIDE / 64)


def star8(c: Canvas, x, y, r, on=True):
    """The eight-pointed star: two squares, one turned."""
    for a in (0, 45):
        c.poly([(x + r * math.cos(math.radians(a + 45 + 90 * i)), y + r * math.sin(math.radians(a + 45 + 90 * i))) for i in range(4)], on)
    return c


def sun(c: Canvas, x, y, r, rays=8, a0=0.0, a1=360.0, reach=1.75, w=3.6):
    c.disc(x, y, r)
    n = rays if a1 - a0 >= 360 else rays - 1
    for i in range(rays):
        a = math.radians(a0 + (a1 - a0) * i / n)
        c.line([(x + r * 1.38 * math.cos(a), y + r * 1.38 * math.sin(a)), (x + r * reach * math.cos(a), y + r * reach * math.sin(a))], w)


def moon(c: Canvas, x, y, r):
    c.disc(x, y, r).disc(x + r * 0.46, y - r * 0.28, r * 0.86, on=False)


def cloud(c: Canvas, x, y, k=1.0):
    c.disc(x - 11 * k, y + 1 * k, 8 * k).disc(x, y - 5 * k, 11 * k).disc(x + 12 * k, y + 1 * k, 8 * k).rect(x - 12 * k, y, 25 * k, 9 * k, 4 * k)


def rain(c: Canvas, x, y, n=3, gap=9.0, w=3.2):
    for i in range(n):
        q = x + (i - (n - 1) / 2) * gap
        c.line([(q + 2, y), (q - 2, y + 9)], w)


def person(c: Canvas, x, foot, k=1.0):
    """A soldier standing with his rifle across him, from the front quarter."""
    p = lambda pts: [(x + a * k, foot + b * k) for a, b in pts]
    c.disc(x, foot - 50 * k, 5.6 * k)                                      # the head and the helmet's rim
    c.poly(p([(-7, -51), (-6, -57), (0, -60), (6, -57), (7.4, -51), (4, -52), (-4, -52)]))
    c.poly(p([(-9, -43), (-5, -45), (5, -45), (9, -43), (11, -28), (8, -24), (-8, -24), (-11, -28)]))
    c.poly(p([(-8, -25), (8, -25), (9, 0), (3, 0), (0.6, -16), (-1.6, -16), (-4, 0), (-10, 0)]))
    c.line(p([(-9, -40), (-12, -31), (-4, -29)]), 4.4 * k)
    c.line(p([(9, -40), (13, -33), (7, -34)]), 4.4 * k)
    c.line(p([(-14, -25), (17, -41)]), 7.4 * k, on=False)
    c.line(p([(-14, -25), (17, -41)]), 3.4 * k)
    c.line(p([(1, -32), (3, -26)]), 3.4 * k)


def drawn() -> dict[str, Canvas]:
    out = {}

    def new(name, w=SIDE, h=SIDE):
        out[name] = canvas(w, h)
        return out[name]

    # ---- the menu ----
    c = new("ui_play")
    star8(c, 32, 32, 30)
    c.poly([(25, 20), (45, 32), (25, 44)], on=False)
    new("ui_soldier").disc(32, 60, 0.1)
    person(out["ui_soldier"], 32, 62, 1.0)
    c = new("ui_credits")
    c.rect(13, 7, 38, 50, 5).rect(18, 12, 28, 40, 2, on=False)
    star8(c, 32, 22, 6.4)
    for y in (33, 39, 45):
        c.rect(22, y, 20, 3, 1.5)
    c = new("ui_quit")
    c.arc(32, 34, 21, -58, 238, 6.4).line([(32, 8), (32, 32)], 6.4)
    c = new("ui_leave")                                                    # a door and the way out of it
    c.rect(8, 6, 32, 52, 4).rect(14, 12, 20, 40, 1.5, on=False).rect(28, 24, 12, 16, on=False)
    c.line([(28, 32), (54, 32)], 6).line([(45, 21), (56, 32), (45, 43)], 6)
    c = new("ui_globe")
    c.disc(32, 32, 25, inner=20.6).ellipse(32, 32, 11.6, 23).ellipse(32, 32, 7.4, 21, on=False).rect(29.9, 9, 4.2, 46)
    c.rect(9, 29.9, 46, 4.2).arc(32, 2, 26, 38, 142, 4, round_ends=False).arc(32, 62, 26, 218, 322, 4, round_ends=False)
    c = new("ui_screen")
    c.rect(6, 11, 52, 34, 4).rect(11, 16, 42, 24, 1.5, on=False).rect(27, 45, 10, 6).rect(19, 50, 26, 5, 2.5)
    c.poly([(14, 38), (25, 25), (32, 32), (38, 27), (50, 38)])
    c = new("ui_sound")
    c.poly([(7, 24), (18, 24), (32, 11), (32, 53), (18, 40), (7, 40)])
    c.arc(33, 32, 10, -48, 48, 4.6).arc(33, 32, 19, -48, 48, 4.6)
    c = new("ui_keyboard")
    c.rect(4, 15, 56, 34, 5).rect(8.6, 19.6, 46.8, 24.8, 2, on=False)
    for y, n in ((23, 7), (30, 7)):
        for i in range(n):
            c.rect(12 + i * 5.9, y, 4, 4.4, 1)
    c.rect(18, 37, 28, 4.4, 1.6).rect(12, 37, 4, 4.4, 1).rect(48, 37, 4, 4.4, 1)
    c = new("ui_gamepad")
    c.poly([(16, 18), (48, 18), (54, 22), (61, 45), (58, 51), (51, 51), (42, 41), (22, 41), (13, 51), (6, 51), (3, 45), (10, 22)])
    c.disc(16, 24, 7).disc(48, 24, 7).disc(9, 45, 6).disc(55, 45, 6)
    c.rect(15, 28.4, 13, 4, 1, on=False).rect(19.5, 23.9, 4, 13, 1, on=False)
    for x, y in ((45, 25), (45, 35), (40, 30), (50, 30)):
        c.disc(x, y, 2.5, on=False)
    c = new("ui_mouse")
    c.rect(17, 6, 30, 52, 15).rect(20.6, 9.6, 22.8, 44.8, 11.4, on=False).rect(30.2, 6, 3.6, 20).rect(18, 24, 28, 3.6).rect(28.6, 12, 6.8, 11, 3.4)
    for name, side in (("mouse_left", -1), ("mouse_right", 1), ("mouse_middle", 0)):
        c = new(name)
        c.rect(15, 5, 34, 54, 17).rect(18.4, 8.4, 27.2, 47.2, 13.6, on=False)
        if side:
            half = canvas()
            half.rect(18.4, 8.4, 27.2, 47.2, 13.6)
            half.rect(0, 28, 64, 36, on=False).rect(32 if side < 0 else 0, 0, 32, 64, on=False)
            for y, row in enumerate(half.rows):
                n = int.from_bytes(row, "big") | int.from_bytes(c.rows[y], "big")
                c.rows[y] = bytearray(n.to_bytes(len(row), "big"))
        else:
            c.rect(27.6, 12, 8.8, 17, 4.4)
        c.rect(30.7, 6, 2.6, 6 if side == 0 else 23).rect(18, 27, 28, 2.8)
    c = new("mouse_wheel")
    c.rect(15, 5, 34, 54, 17).rect(18.4, 8.4, 27.2, 47.2, 13.6, on=False).rect(28.6, 21, 6.8, 16, 3.4)
    c.poly([(32, 11), (37, 18), (27, 18)]).poly([(32, 47), (37, 40), (27, 40)])
    c = new("pad_view")
    c.rect(14, 16, 24, 20, 3).rect(18, 20, 16, 12, 1, on=False).rect(25, 25, 27, 23, 4, on=False).rect(27, 27, 24, 20, 3).rect(31, 31, 16, 12, 1, on=False)
    c = new("pad_menu")
    for y in (17, 29.5, 42):
        c.rect(14, y, 36, 5.4, 2.7)
    for i, name in enumerate(("up", "right", "down", "left")):
        c = new("pad_" + name)
        c.rect(23, 7, 18, 50, 3).rect(7, 23, 50, 18, 3).rect(26, 10, 12, 44, 1, on=False).rect(10, 26, 44, 12, 1, on=False)
        a = math.radians(-90 + 90 * i)
        mx, my = 32 + 15.4 * math.cos(a), 32 + 15.4 * math.sin(a)
        c.rect(mx - 6.6, my - 6.6, 13.2, 13.2, 1.5)
    c = new("pad_stick")
    c.disc(32, 32, 27, inner=23).disc(32, 32, 14)
    c = new("pad_press")
    c.disc(32, 32, 27, inner=23).disc(32, 32, 9).poly([(32, 14), (37, 6), (27, 6)], on=True)

    # ---- signs ----
    new("ui_check").line([(13, 34), (26, 47), (51, 18)], 8)
    new("ui_next").line([(24, 14), (42, 32), (24, 50)], 7)
    new("ui_prev").line([(40, 14), (22, 32), (40, 50)], 7)
    new("ui_down").line([(14, 24), (32, 42), (50, 24)], 7)
    new("ui_close").line([(16, 16), (48, 48)], 7).line([(48, 16), (16, 48)], 7)
    c = new("ui_warning")
    c.poly([(32, 7), (59, 55), (5, 55)]).poly([(32, 17), (51, 50.6), (13, 50.6)], on=False).rect(29.4, 26, 5.2, 13, 2.6).disc(32, 44.6, 3)
    c = new("ui_lock")
    c.rect(14, 28, 36, 28, 5).arc(32, 28, 11, 180, 360, 6, round_ends=False).disc(32, 40, 4, on=False).rect(30.2, 41, 3.6, 8, on=False)
    c = new("ui_reset")
    c.arc(32, 33, 19, -40, 250, 5.6).poly([(52, 8), (52, 27), (34, 21)])
    star8(new("star8"), 32, 32, 30)
    c = new("star8_line")
    star8(c, 32, 32, 30)
    star8(c, 32, 32, 25, on=False)
    c = new("dot")
    c.disc(32, 32, 30)
    c = new("ring")
    c.disc(32, 32, 30, inner=25)
    c = new("arrow_up")            # the player on the small map
    c.poly([(32, 6), (53, 56), (32, 45), (11, 56)])
    c = new("chevron_up")          # a mate off the map's edge
    c.poly([(32, 14), (54, 44), (46, 50), (32, 32), (18, 50), (10, 44)])
    c = new("diamond")
    c.poly([(32, 4), (60, 32), (32, 60), (4, 32)])
    c = new("skull")
    c.ellipse(32, 26, 22, 21).rect(20, 38, 24, 17, 4).disc(23.4, 28, 6, on=False).disc(40.6, 28, 6, on=False).poly([(32, 34), (36, 41), (28, 41)], on=False)
    for x in (27, 37):
        c.rect(x - 1.2, 47, 2.4, 9, on=False)

    # ---- how the weapon fires ----
    def round_(c, x, y, k=1.0):
        c.poly([(x - 5 * k, y + 14 * k), (x - 5 * k, y - 4 * k), (x - 3.6 * k, y - 11 * k), (x, y - 17 * k), (x + 3.6 * k, y - 11 * k), (x + 5 * k, y - 4 * k), (x + 5 * k, y + 14 * k)])
        c.rect(x - 5.6 * k, y + 16 * k, 11.2 * k, 3.4 * k, 1)
    round_(new("fire_single"), 32, 31, 1.45)
    c = new("fire_auto")
    for i in range(3):
        round_(c, 13 + i * 19, 31, 1.45)

    # ---- the hours and the weather ----
    c = new("time_morning")
    sun(c, 32, 43, 12, rays=5, a0=180, a1=360, reach=1.95)
    c.rect(0, 45, 64, 19, on=False).rect(7, 46.5, 50, 4, 2).rect(16, 54, 32, 4, 2)
    sun(new("time_noon"), 32, 32, 13)
    c = new("time_sunset")
    c.disc(32, 41, 15).rect(0, 43, 64, 21, on=False).rect(5, 44.5, 54, 4, 2).rect(14, 52, 36, 4, 2).rect(23, 59.4, 18, 3.4, 1.7)
    c.poly([(32, 21), (39, 11), (25, 11)]).rect(29.8, 3, 4.4, 10)
    c = new("time_night")
    moon(c, 29, 34, 22)
    star8(c, 48, 18, 5.4)
    star8(c, 55, 34, 3.4)
    c = new("time_rain")
    cloud(c, 32, 26, 1.35)
    rain(c, 32, 45)
    c = new("time_night_rain")
    moon(c, 41, 17, 13)
    c.disc(18, 32, 10, on=False).disc(31, 24, 14, on=False).disc(44, 32, 10, on=False).rect(14, 30, 34, 13, 5, on=False)
    cloud(c, 30, 32, 1.12)
    rain(c, 30, 47)

    # ---- the modes ----
    c = new("mode_tdm")
    for s in (-1, 1):
        x = lambda v, s=s: 32 + s * v
        c.poly([(x(22), 8), (x(26), 8), (x(26), 13), (x(-8), 47), (x(-12.4), 42.6)])
        c.line([(x(-16), 37), (x(-4), 49)], 5)
        c.line([(x(-11), 44), (x(-19), 52)], 5.4)
        c.disc(x(-21), 54, 4.4)
    c = new("mode_dom")
    c.rect(14, 6, 5, 52, 2.5)
    c.poly([(21, 9), (33, 12), (44, 9), (55, 11), (55, 36), (44, 34), (33, 37), (21, 34)])
    star8(c, 38, 23, 8, on=False)
    c.rect(8, 55, 17, 4, 2)
    c = new("mode_hp")
    c.disc(32, 32, 27, inner=23).disc(32, 32, 17, inner=13.4)
    star8(c, 32, 32, 8)
    for a in range(0, 360, 90):
        q = math.radians(a)
        c.line([(32 + 21 * math.cos(q), 32 + 21 * math.sin(q)), (32 + 30 * math.cos(q), 32 + 30 * math.sin(q))], 4, round_ends=False)
    c = new("mode_op")
    c.poly([(5, 29), (8, 18), (17, 9), (32, 5), (47, 9), (56, 18), (59, 29), (50, 25.6), (41, 29), (32, 25.6), (23, 29), (14, 25.6)])
    for x in (6.4, 23, 41, 57.6):
        c.line([(x, 28), (32, 47)], 1.8)
    c.rect(25, 45, 14, 14, 2.5).rect(31.2, 45, 1.6, 14, on=False)
    c = new("mode_story")
    c.poly([(32, 14), (25, 9), (6, 9), (6, 50), (25, 50), (32, 55), (39, 50), (58, 50), (58, 9), (39, 9)])
    c.rect(30.6, 14, 2.8, 40, on=False)
    for y in (18, 25, 32, 39):
        c.rect(11, y, 15, 3, 1.5, on=False).rect(38, y, 15, 3, 1.5, on=False)

    c = new("mode_war")                                                    # a tank, its gun up
    c.rect(9, 33, 44, 12, 4).poly([(17, 33), (21, 22), (41, 22), (45, 33)]).line([(39, 26), (60, 19)], 5)
    c.rect(5, 43, 54, 14, 7)
    for x in (13, 23, 32, 41, 51):
        c.disc(x, 50, 3.6, on=False)
    c = new("mode_ffa")                                                    # one man, and something coming from every side
    person(c, 32, 53, 0.72)
    for a in (45, 135, 225, 315):
        t = math.radians(a)
        x, y, ox, oy = math.cos(t), math.sin(t), -math.sin(t), math.cos(t)
        c.poly([(32 + 24 * x, 32 + 24 * y), (32 + 38 * x + 7 * ox, 32 + 38 * y + 7 * oy), (32 + 38 * x - 7 * ox, 32 + 38 * y - 7 * oy)])
    c = new("mode_life")                                                   # a mud house and its door, the sun behind
    sun(c, 51, 16, 6.4, rays=8, w=2.8)
    c.rect(4, 19, 42, 40, on=False).poly([(8, 58), (11, 28), (41, 28), (44, 58)])
    for x in (10, 18, 26, 34):
        c.poly([(x, 29), (x + 4, 21), (x + 8, 29)])
    c.rect(20, 41, 12, 17, 5, on=False).rect(14.5, 34, 4, 5, on=False).rect(33.5, 34, 4, 5, on=False)

    # ---- stances ----
    person(new("stand"), 31, 62, 1.0)

    # ---- the body's needs, and the air ----
    c = new("need_food")                                                   # a leg of meat, its bone
    c.ellipse(25, 24, 20, 14.6, -42).line([(33, 33), (49, 50)], 7).disc(53, 49, 5.6).disc(48, 54, 5.6)
    c.arc(25, 24, 8.6, 172, 262, 3.2, on=False)
    c = new("need_water")                                                  # a drop with its light
    c.disc(32, 40, 18).poly([(32, 5), (47.6, 31), (16.4, 31)]).arc(32, 40, 11, 98, 168, 4, on=False)
    c = new("need_rest")                                                   # a bed
    c.rect(5, 14, 6, 40, 3).rect(53, 32, 6, 22, 3).rect(8, 38, 48, 8, 2).disc(20, 29, 6.4)
    c.poly([(29, 35), (29, 25), (48, 25), (54, 30), (54, 35)])
    c = new("need_flask")
    c.rect(26, 5, 12, 8, 2).rect(28, 11, 8, 6).rect(15, 16, 34, 43, 11).rect(20, 33, 24, 4, 2, on=False)
    c.arc(49, 28, 9, -80, 80, 3.4)
    c = new("wind")
    for y, x0, x1, r in ((21, 10, 35, 7), (34, 4, 50, 7.4), (45, 14, 31, 7)):
        c.line([(x0, y), (x1, y)], 4.6)
        if y == 45:
            c.arc(x1, y + r, r, -90, 110, 4.6)
        else:
            c.arc(x1, y - r, r, -110, 90, 4.6)
    c = new("storm")                                                       # a dust devil
    for i, (w, x) in enumerate(((50, 32), (40, 34), (30, 31), (20, 34), (11, 32))):
        c.rect(x - w / 2, 8 + i * 10.4, w, 6, 3)
    return out


def ornaments(out: pathlib.Path):
    """The pattern behind the panels, the Najdi parapet's band, the soft shapes."""
    # The eight-pointed star and cross, a tile that joins itself on every side.
    n = 256
    c = Canvas(n, n)
    r, w = 74.0, 2.4
    for x, y in ((0, 0), (n, 0), (0, n), (n, n), (n / 2, n / 2)):
        q = r if (x, y) != (n / 2, n / 2) else r
        ring = []
        for i in range(16):
            a = math.radians(22.5 * i)
            k = q if i % 2 == 0 else q * 0.7654
            ring.append((x + k * math.cos(a), y + k * math.sin(a)))
        c.line(ring, w, close=True)
        c.line([(x + q * 0.52 * math.cos(math.radians(45 * i + 22.5)), y + q * 0.52 * math.sin(math.radians(45 * i + 22.5))) for i in range(8)], w * 0.7, close=True)
    for x, y in ((n / 2, 0), (n / 2, n), (0, n / 2), (n, n / 2)):
        # the links between the stars
        for a in (0, 90, 180, 270):
            t = math.radians(a)
            c.line([(x + 54 * math.cos(t), y + 54 * math.sin(t)), (x + 20 * math.cos(t), y + 20 * math.sin(t))], w * 0.7)
        c.poly([(x + 20, y), (x, y + 20), (x - 20, y), (x, y - 20)]).poly([(x + 16.6, y), (x, y + 16.6), (x - 16.6, y), (x, y - 16.6)], on=False)
    c.save(out / "pattern_star.png")
    # The parapet of the mud houses: stepped teeth over a row of small triangles. Joins left and right.
    c = Canvas(96, 32)
    c.poly([(24, 0), (48, 20), (0, 20)]).poly([(72, 0), (96, 20), (48, 20)]).rect(0, 19, 96, 3)
    for i in range(6):
        x = 8 + i * 16
        c.poly([(x, 24.5), (x + 5.4, 31.4), (x - 5.4, 31.4)])
    c.save(out / "band_najdi.png")
    # A soft shade from nothing to whole, across (smooth at both ends), and the corners' darkness.
    smooth = lambda t: t * t * (3 - 2 * t)
    row = bytes(round(255 * smooth(x / 255)) for x in range(256))
    write_alpha(out / "shade_side.png", [row] * 4)
    write_alpha(out / "shade_up.png", [bytes([round(255 * smooth(y / 255))]) * 4 for y in range(256)])
    size = 256
    vig = []
    for y in range(size):
        line = bytearray(size)
        for x in range(size):
            d = math.hypot((x + 0.5) / size * 2 - 1, (y + 0.5) / size * 2 - 1) / math.sqrt(2)
            line[x] = round(255 * smooth(min(1.0, max(0.0, (d - 0.42) / 0.58))))
        vig.append(bytes(line))
    write_alpha(out / "vignette.png", vig)
    # A panel's shadow, stretched as nine parts (margins half of it), and a glow.
    size = 64
    soft, glow = [], []
    for y in range(size):
        a, b = bytearray(size), bytearray(size)
        for x in range(size):
            dx, dy = max(0.0, abs(x + 0.5 - size / 2) - 2) / (size / 2 - 2), max(0.0, abs(y + 0.5 - size / 2) - 2) / (size / 2 - 2)
            q = max(0.0, 1 - math.hypot(dx, dy))
            a[x] = round(255 * smooth(q))
            b[x] = round(255 * q * q)
        soft.append(bytes(a))
        glow.append(bytes(b))
    write_alpha(out / "shadow.png", soft)
    write_alpha(out / "glow.png", glow)
    # The arc on the side a hit came from: thick in the middle, thin at its ends, soft within.
    w, h = 512, 128
    arc = []
    for y in range(h):
        line = bytearray(w)
        for x in range(w):
            px, py = (x + 0.5 - w / 2) / (w / 2), (y + 0.5) / h
            ang = math.degrees(math.atan2(px, 1.9 - 0.9 * py))
            rad = math.hypot(px, 1.9 - 0.9 * py)
            across = max(0.0, 1 - abs(ang) / 27.0)
            thick = 0.30 * across ** 0.6
            t = (1.86 - rad) / max(1e-3, thick)
            if 0 <= t <= 1 and across > 0:
                line[x] = round(255 * min(1.0, across * 2.2) * (1 - t) ** 1.5 * min(1.0, t * 22))
        arc.append(bytes(line))
    write_alpha(out / "hurt_arc.png", arc)
    # A hit's screen edge: like the corners' dark, but only near the frame, uneven like a stain.
    size = 256
    edge = []
    for y in range(size):
        line = bytearray(size)
        for x in range(size):
            u, v = abs((x + 0.5) / size * 2 - 1), abs((y + 0.5) / size * 2 - 1)
            near = max(u ** 5, v ** 5) * 0.75 + (u * v) ** 1.5 * 0.75
            wave = 0.5 + 0.5 * math.sin(x * 0.11 + 2.2 * math.sin(y * 0.047)) * math.cos(y * 0.09 + 1.7 * math.sin(x * 0.053))
            line[x] = round(255 * min(1.0, near * (0.72 + 0.4 * wave)))
        edge.append(bytes(line))
    write_alpha(out / "hurt_edge.png", edge)


def icons():
    out = OUT / "Icons"
    out.mkdir(parents=True, exist_ok=True)
    for name in KEPT:
        w, h, rows = read_png(ART / "icons" / f"{name}.png")
        write_png(out / f"{name}.png", SIDE, SIDE, fit(rows, w, h, SIDE, SIDE))
    made = drawn()
    for name, c in made.items():
        c.save(out / f"{name}.png")
    ornaments(OUT / "Shapes")
    print(f"icons: {len(KEPT)} of the owner's, {len(made)} drawn")


def guns():
    names = draw_guns.draw_all(ROOT / "unreal" / "Content" / "Data" / "Weapons.csv", OUT / "Guns")
    print(f"weapons: {len(names)}")


# The levels with a place's data behind them: the level's name in small letters, and the file.
PLACES = {k.replace("_", ""): k for k in """riyadh riyadh_olaya jeddah jeddah_hamra cairo cairo_downtown damascus dubai dubai_downtown dubai_marina doha_westbay riyadh_kafd capital_cbd deira abudhabi amman
baghdad beirut tripoli algiers khartoum""".split()}


def small_map(city: str, half: float, side: int = 2048):
    """The place from above, north up: `half` metres from the middle to each edge (the rules' x east, z south)."""
    d = json.loads(pathlib.Path(city_map.path_of(str(ROOT), city)).read_text(encoding="utf-8"))
    k = side / (2 * half)
    at = lambda p: ((p[0] + half) * k, (p[1] + half) * k)
    near = lambda pts, m=0.0: any(abs(x) < half + m and abs(z) < half + m for x, z in pts)
    street, houses, inside, holy, sea = (Canvas(side, side, fine=2) for _ in range(5))
    for w in d.get("water", []):
        sea.poly([at(p) for p in w["poly"]])
    for s in d["streets"]:
        if near(s["pts"], 120):
            street.line([at(p) for p in s["pts"]], max(2.0, s["width"] * k), round_ends=True)
    for b in d["buildings"]:
        if not near(b["poly"]):
            continue
        ring = [at(p) for p in b["poly"]]
        houses.poly(ring)
        inside.poly(ring)
        inside.line(ring, 2.2 * k / 2.56 * 1.4, on=False, close=True)
        if b["kind"] == "mosque":
            holy.poly(ring)
    for w in d.get("walls", []):
        if near(w["pts"]):
            houses.line([at(p) for p in w["pts"]], 1.6 * k)
    ground, road, edge, roof, mosque, water = (30, 38, 34), (74, 78, 70), (205, 186, 148), (118, 104, 80), (92, 122, 96), (40, 74, 92)
    rows = []
    for a, b, c, e, f in zip(street.alpha(), houses.alpha(), inside.alpha(), holy.alpha(), sea.alpha()):
        line = bytearray(side * 3)
        for ch in range(3):
            # Laid one over another: the ground or the water, the streets, the houses' edge, their roofs, the mosques'.
            line[ch::3] = bytes([(((((((ground[ch] * (255 - w) + water[ch] * w) // 255) * (255 - s) + road[ch] * s) // 255) * (255 - h) + edge[ch] * h) // 255) * (255 - i)
                                  + (mosque[ch] if m else roof[ch]) * i) // 255 for s, h, i, m, w in zip(a, b, c, e, f)])
        rows.append(bytes(line))
    (OUT / "Maps").mkdir(parents=True, exist_ok=True)
    write_png(OUT / "Maps" / f"map_{city.replace('_', '')}.png", side, side, rows, channels=3)
    print(f"map of {city}: {side} px for {2 * half:.0f} m")


# (The districts of today are fought over from edge to edge of a square kilometre.)
WIDE = ("dubai_downtown", "dubai_marina", "doha_westbay", "riyadh_kafd", "capital_cbd")


def maps():
    for city in PLACES.values():
        small_map(city, 700.0 if city in WIDE else 400.0)


def wide():
    for city in WIDE:
        small_map(city, 700.0)


if __name__ == "__main__":
    asked = sys.argv[1:] or ["icons", "guns", "maps"]
    if not sys.argv[1:] and OUT.exists():
        shutil.rmtree(OUT)
    for what in asked:
        {"icons": icons, "guns": guns, "maps": maps, "wide": wide}[what]()
