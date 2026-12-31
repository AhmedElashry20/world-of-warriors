"""Where the streets' things stand in a district: worked out from its map by rules, with a fixed seed, so it is the
same for everyone. What comes out (`Layout.out`): {shape: [(x, y, z, turn, (sx, sy, sz), paint)]}, the rules' metres,
with what the level's AWowStreetLife needs (bulbs, radios, fires, fountains, roads).

The order matters: rows of small shops and yard walls first, that close the streets' empty edges; then what is parked
and sold in the street, and against its walls; then the open lots; then what hangs on walls and over the lanes. The
clear middle of every street, the doors, the starts, the loot and all round a mosque or a church stay open."""

import json
import math
import os
import random

import city_map
from ground import HOUSE, LAWN, OPEN, QUIET, ROAD, TAKEN, WAY, Ground, turned
from sheets import STREETS

BUSY = HOUSE | WAY | TAKEN | OPEN
STOREY = 3.05           # uppers.py's
SHUT = ("shop_shut_0", "shop_shut_1", "shop_shut_2", "shop_half_0", "shop_half_1")

WHITE = (1.0, 1.0, 1.0)
CLOTHS = ((0.72, 0.2, 0.16), (0.2, 0.42, 0.32), (0.22, 0.36, 0.58), (0.82, 0.62, 0.28), (0.86, 0.82, 0.72), (0.55, 0.2, 0.3), (0.35, 0.5, 0.55), (0.9, 0.5, 0.22))
PLASTIC = ((0.92, 0.92, 0.9), (0.2, 0.4, 0.7), (0.72, 0.16, 0.14), (0.2, 0.5, 0.32), (0.92, 0.92, 0.9), (0.9, 0.7, 0.25))

# What a city's streets are like. walls: the plaster of its small buildings. shops: which are open there, by weight.
# stalls, carts, wall (against a wall), lot (on open ground): shapes by weight. cars: (shape, weight, paints).
# park: how much of a road's kerb has cars; row: how much of an open edge is shops, not yard walls; over: what hangs
# across the lanes; loose: how full it is altogether.
WHITES = ((0.88, 0.88, 0.86), (0.93, 0.92, 0.9), (0.55, 0.57, 0.58), (0.16, 0.17, 0.19), (0.62, 0.6, 0.55))
OLD_PAINTS = ((0.78, 0.76, 0.7), (0.5, 0.16, 0.13), (0.2, 0.33, 0.45), (0.33, 0.42, 0.34), (0.62, 0.55, 0.4), (0.15, 0.16, 0.18), (0.72, 0.72, 0.72))
CITY = {
    "cairene": dict(
        walls=((0.72, 0.6, 0.45), (0.66, 0.55, 0.42), (0.76, 0.66, 0.52), (0.6, 0.48, 0.37), (0.68, 0.52, 0.38), (0.55, 0.52, 0.47), (0.44, 0.55, 0.5)),
        shops=dict(shop_grocer=3, shop_cloth=3, shop_spice=2, shop_copper=2, shop_cafe=3, shop_workshop=2, shop_baker=2),
        stalls=dict(stall_fruit_0=3, stall_fruit_1=3, stall_fruit_2=2, stall_clothes_0=3, stall_clothes_1=3, stall_spice_0=2, stall_spice_1=1, stall_lanterns_0=2, stall_books_0=1, stall_bread_0=2, stall_pottery_0=1, umbrella=3),
        carts=dict(cart_1=3, cart_3=2, cart_4=2, foul_cart=3, corn_cart=2, pear_cart=2, cart_0=1, cart_2=1, tuktuk_0=4, tuktuk_1=2),
        wall=dict(cafe_0=2, cafe_1=2, cafe_2=1, chairs_1=2, chairs_2=1, dikka_0=2, crates_0=3, crates_1=2, crates_2=2, crates_3=2, sacks_0=2, sacks_1=1, gas_1=2, gas_2=2, zeer_0=2, cartons_0=3, cartons_1=1, pots_0=2, pots_1=2, pots_2=1, scooter_0=3, scooter_1=2, bicycle_0=2, bicycle_1=2, dumpster_0=1, barrels_0=1, bricks_1=1, litter_0=3, litter_1=3, litter_2=3),
        lot=dict(heap_0=3, heap_1=2, heap_2=2, heap_3=2, bricks_0=3, bricks_1=2, crates_0=2, crates_1=2, cartons_0=2, barrels_1=2, dumpster_0=2, shelter=3, cars=7, sacks_1=1, cart_0=2, pots_2=2, kiosk=2, tuktuk_0=2, yard=4),
        cars=(("taxi_cairo", 4, WHITES[:2]), ("microbus", 3, ((0.92, 0.92, 0.9), (0.85, 0.84, 0.8), (0.25, 0.4, 0.6))), ("classic", 4, OLD_PAINTS), ("sedan", 4, WHITES + OLD_PAINTS), ("pickup_load_0", 1, OLD_PAINTS), ("pickup_load_2", 1, OLD_PAINTS)),
        park=0.5, row=0.68, over=dict(wires=6, washing=4, flags=2, lanterns=1, bulbs=1, strip=2), loose=1.0, mess=1.0, green=0.35),
    "damascene": dict(
        walls=((0.78, 0.72, 0.62), (0.7, 0.66, 0.58), (0.74, 0.62, 0.48), (0.62, 0.58, 0.52), (0.82, 0.77, 0.68)),
        shops=dict(shop_cloth=3, shop_spice=3, shop_copper=3, shop_cafe=2, shop_grocer=2, shop_baker=2, shop_workshop=1),
        stalls=dict(stall_spice_0=3, stall_spice_1=3, stall_clothes_0=2, stall_clothes_1=2, stall_fruit_0=2, stall_fruit_1=2, stall_carpets_0=2, stall_books_1=1, stall_lanterns_0=2, umbrella=2),
        carts=dict(cart_1=2, cart_4=3, corn_cart=2, pear_cart=2, cart_2=1, scooter_1=2, bicycle_0=2),
        wall=dict(cafe_0=2, cafe_3=2, chairs_0=1, chairs_1=1, crates_0=2, crates_2=2, crates_3=2, sacks_0=2, gas_1=1, gas_2=1, cartons_0=2, pots_0=4, pots_1=4, pots_2=3, planter_0=1, scooter_0=2, bicycle_0=2, bicycle_1=1, dumpster_0=1, dikka_1=1, litter_0=2, litter_2=2),
        lot=dict(heap_0=2, heap_2=2, bricks_0=2, crates_0=2, dumpster_0=2, shelter=2, cars=10, pots_2=3, planter_0=3, planter_1=2, kiosk=2, yard=4),
        cars=(("taxi_yellow", 3, ((0.93, 0.72, 0.08),)), ("sedan", 6, WHITES + OLD_PAINTS), ("classic", 2, OLD_PAINTS), ("pickup_load_0", 1, WHITES), ("minibus", 1, ((0.92, 0.92, 0.9),))),
        park=0.55, row=0.6, over=dict(wires=5, washing=2, flags=2, strip=3, bulbs=2, vine=1), loose=0.9, mess=0.6, green=0.9),
    "gulf": dict(
        walls=((0.8, 0.7, 0.55), (0.86, 0.79, 0.68), (0.74, 0.63, 0.48), (0.88, 0.85, 0.78)),
        shops=dict(shop_cloth=3, shop_spice=3, shop_copper=1, shop_grocer=3, shop_cafe=3),
        stalls=dict(stall_spice_0=2, stall_spice_1=2, stall_dates_0=3, stall_clothes_1=2, stall_carpets_0=2, stall_carpets_1=1, stall_lanterns_0=1, stall_fruit_1=1, umbrella=2),
        carts=dict(cart_0=1, cart_2=2, bicycle_0=2, bicycle_1=2, scooter_0=1),
        wall=dict(dikka_0=3, dikka_1=2, chairs_1=2, crates_2=2, crates_3=1, sacks_0=3, sacks_2=2, cartons_0=2, pots_0=2, pots_1=2, planter_0=3, bicycle_0=2, zeer_1=1, cafe_1=1, cafe_2=1, barrels_0=1),
        lot=dict(cars=12, planter_0=4, planter_1=4, pots_2=2, kiosk=2, sacks_2=1, crates_0=1, shelter=2, yard=2, dumpster_0=1, heap_1=2),
        cars=(("pickup", 4, WHITES), ("sedan", 6, WHITES), ("taxi_gulf", 3, ((0.86, 0.8, 0.68),)), ("pickup_load_1", 1, WHITES), ("minibus", 1, ((0.93, 0.92, 0.9),))),
        park=0.6, row=0.5, over=dict(mats=4, strip=4, bulbs=3, flags=1, lanterns=1), loose=0.8, mess=0.2, green=0.8),
    "gulf_modern": dict(
        walls=((0.86, 0.82, 0.74), (0.8, 0.77, 0.72), (0.9, 0.88, 0.84), (0.7, 0.66, 0.6)),
        shops=dict(shop_grocer=3, shop_cafe=4, shop_cloth=2),
        stalls=dict(umbrella=3, stall_dates_0=1),
        carts=dict(bicycle_0=2, scooter_1=2),
        wall=dict(planter_0=6, planter_1=6, cafe_2=2, cafe_3=2, bicycle_1=1, chairs_1=1, pots_1=2, dumpster_0=1),
        lot=dict(cars=18, planter_0=6, planter_1=6, kiosk=2, shelter=1, dumpster_0=1, heap_0=1, bricks_0=1, barrels_1=1),
        cars=(("sedan", 7, WHITES), ("pickup", 4, WHITES), ("taxi_gulf", 2, ((0.93, 0.93, 0.92), (0.86, 0.8, 0.68))), ("minibus", 1, ((0.93, 0.92, 0.9),))),
        park=0.7, row=0.3, over=dict(flags=1, bulbs=1), loose=0.75, mess=0.1, green=1.0),
    "najdi": dict(
        walls=((0.66, 0.49, 0.33), (0.7, 0.53, 0.37), (0.6, 0.44, 0.3), (0.74, 0.58, 0.42)),
        shops=dict(shop_spice=3, shop_copper=3, shop_cloth=3, shop_cafe=2, shop_grocer=1),
        stalls=dict(stall_dates_0=5, stall_carpets_0=3, stall_carpets_1=3, stall_spice_0=2, stall_clothes_0=2, stall_pottery_0=2, stall_bread_0=1),
        carts=dict(cart_0=2, cart_2=2, cart_4=1),
        wall=dict(dikka_0=4, dikka_1=4, sacks_0=3, sacks_1=2, sacks_2=2, zeer_0=3, zeer_1=2, crates_2=2, crates_3=1, pots_0=1, pots_1=2, cartons_0=1, barrels_0=1, gas_1=1),
        lot=dict(cars=8, shelter=4, yard=5, heap_1=3, heap_2=2, planter_1=2, sacks_1=2, cart_0=2, pots_2=2, crates_1=2, zeer_1=1),
        cars=(("pickup", 6, WHITES + ((0.7, 0.6, 0.42),)), ("pickup_load_1", 2, WHITES), ("sedan", 4, WHITES), ("pickup_load_0", 1, WHITES)),
        park=0.4, row=0.55, over=dict(mats=6, strip=3, bulbs=2, lanterns=1), loose=0.8, mess=0.2, green=0.5),
    "hijazi": dict(
        walls=((0.82, 0.76, 0.66), (0.76, 0.7, 0.6), (0.88, 0.84, 0.77), (0.72, 0.6, 0.47)),
        shops=dict(shop_cloth=4, shop_spice=3, shop_grocer=2, shop_cafe=2, shop_copper=2, shop_baker=2),
        stalls=dict(stall_clothes_0=3, stall_clothes_1=3, stall_spice_0=2, stall_dates_0=3, stall_fruit_0=2, stall_fruit_2=2, stall_carpets_0=2, umbrella=2),
        carts=dict(cart_1=2, cart_2=2, cart_4=2, corn_cart=1, bicycle_1=2, scooter_0=1),
        wall=dict(dikka_0=3, dikka_1=3, chairs_1=2, crates_0=2, crates_2=2, sacks_0=2, zeer_0=2, cartons_0=3, pots_0=2, pots_1=2, bicycle_0=2, gas_1=1, dumpster_0=1, barrels_0=1, litter_1=2),
        lot=dict(cars=10, shelter=3, yard=4, heap_0=2, heap_1=2, bricks_0=2, kiosk=2, planter_1=2, crates_0=2, sacks_1=2, dumpster_0=1),
        cars=(("sedan", 6, WHITES), ("pickup", 4, WHITES), ("classic", 1, OLD_PAINTS), ("taxi_gulf", 2, ((0.93, 0.93, 0.92),)), ("pickup_load_2", 1, WHITES)),
        park=0.5, row=0.6, over=dict(strip=5, bulbs=3, wires=3, flags=1, washing=1, lanterns=1), loose=0.9, mess=0.4, green=0.4),
    "maghrebi": dict(
        walls=((0.88, 0.87, 0.83), (0.92, 0.91, 0.88), (0.82, 0.8, 0.74), (0.6, 0.72, 0.78), (0.84, 0.76, 0.62)),
        shops=dict(shop_grocer=2, shop_cafe=4, shop_copper=3, shop_cloth=2, shop_spice=2, shop_baker=2, shop_workshop=1),
        stalls=dict(stall_pottery_0=3, stall_carpets_0=3, stall_carpets_1=2, stall_clothes_0=2, stall_fruit_1=2, stall_fruit_2=2, stall_spice_1=2, stall_bread_0=1, umbrella=3),
        carts=dict(cart_1=2, cart_4=2, bicycle_0=2, scooter_0=3, scooter_1=2),
        wall=dict(cafe_0=2, cafe_1=2, cafe_2=2, cafe_3=2, pots_0=4, pots_1=4, pots_2=3, scooter_0=2, crates_0=2, crates_3=2, cartons_0=1, chairs_1=1, gas_1=1, planter_0=1, dumpster_0=1, zeer_1=1, litter_2=1),
        lot=dict(cars=12, planter_0=3, planter_1=3, pots_2=2, heap_0=2, bricks_0=2, shelter=2, kiosk=2, yard=3, dumpster_0=2, crates_0=2),
        cars=(("sedan", 7, WHITES + OLD_PAINTS), ("classic", 3, OLD_PAINTS), ("taxi_yellow", 2, ((0.93, 0.78, 0.2), (0.93, 0.93, 0.92))), ("pickup", 1, WHITES), ("minibus", 2, ((0.92, 0.92, 0.9),))),
        park=0.6, row=0.55, over=dict(washing=6, wires=4, flags=2, strip=1, bulbs=1), loose=0.9, mess=0.5, green=0.9),
    "baghdadi": dict(
        walls=((0.72, 0.58, 0.4), (0.66, 0.52, 0.36), (0.76, 0.65, 0.48), (0.58, 0.46, 0.34), (0.7, 0.64, 0.54)),
        shops=dict(shop_copper=3, shop_cafe=4, shop_cloth=2, shop_spice=2, shop_grocer=2, shop_workshop=2, shop_baker=2),
        stalls=dict(stall_books_0=5, stall_books_1=5, stall_fruit_0=2, stall_fruit_1=1, stall_dates_0=2, stall_clothes_0=2, stall_clothes_1=2, umbrella=3, stall_carpets_1=1),
        carts=dict(cart_1=2, cart_3=3, cart_2=2, corn_cart=2, tuktuk_0=3, tuktuk_1=2, foul_cart=1),
        wall=dict(cafe_0=2, cafe_1=2, dikka_0=4, dikka_1=3, chairs_1=2, crates_0=2, crates_1=2, sacks_0=2, gas_1=2, gas_2=2, zeer_0=3, cartons_0=3, bicycle_0=2, scooter_1=2, pots_0=1, dumpster_0=1, barrels_0=2, litter_0=3, litter_1=3),
        lot=dict(cars=9, heap_0=3, heap_2=3, heap_3=2, bricks_0=3, shelter=3, crates_0=2, barrels_1=2, dumpster_0=2, kiosk=2, cart_0=2, yard=4, planter_1=1),
        cars=(("taxi_yellow", 4, ((0.95, 0.72, 0.1),)), ("sedan", 5, WHITES + OLD_PAINTS), ("classic", 3, OLD_PAINTS), ("pickup_load_0", 1, OLD_PAINTS), ("microbus", 2, ((0.92, 0.92, 0.9),))),
        park=0.55, row=0.65, over=dict(wires=9, washing=2, flags=1, strip=2, bulbs=1), loose=1.0, mess=0.9, green=0.4),
}
# What is built over the small shops (uppers.py): how many are of nought, one, two and three floors, what the floors
# and the roofs are like.
UPPER = {
    "cairene": dict(floors=(1, 2, 4, 3), kinds=dict(up_win_0=2, up_win_1=2, up_win_2=2, up_balcony_0=2, up_balcony_1=2, up_brick_0=2, up_brick_1=2, up_bay_0=2), roofs=dict(up_roof_0=2, up_roof_1=2, up_roof_2=4, up_roof_4=3)),
    "damascene": dict(floors=(2, 4, 3, 0), kinds=dict(up_arch_0=3, up_arch_1=2, up_win_0=2, up_win_2=1, up_balcony_0=1, up_bay_2=2), roofs=dict(up_roof_0=2, up_roof_1=2, up_roof_4=5)),
    "gulf": dict(floors=(3, 5, 1, 0), kinds=dict(up_plain_1=5, up_win_1=2, up_bay_1=1), roofs=dict(up_roof_3=4, up_roof_4=3, up_roof_1=2)),
    "gulf_modern": dict(floors=(5, 3, 2, 0), kinds=dict(up_win_1=2, up_balcony_1=3), roofs=dict(up_roof_4=4, up_roof_1=2)),
    "najdi": dict(floors=(3, 6, 1, 0), kinds=dict(up_plain_0=6, up_plain_1=1), roofs=dict(up_roof_3=1)),
    "hijazi": dict(floors=(1, 3, 4, 2), kinds=dict(up_bay_1=4, up_bay_2=4, up_win_0=1, up_win_2=1), roofs=dict(up_roof_4=4, up_roof_0=1, up_roof_1=2, up_roof_3=1)),
    "maghrebi": dict(floors=(2, 4, 3, 0), kinds=dict(up_arch_0=3, up_arch_1=3, up_win_0=1, up_balcony_1=1), roofs=dict(up_roof_4=5, up_roof_1=2, up_roof_0=1)),
    "baghdadi": dict(floors=(2, 4, 3, 0), kinds=dict(up_bay_2=5, up_brick_0=2, up_brick_1=2, up_balcony_0=1), roofs=dict(up_roof_4=4, up_roof_1=2, up_roof_0=2, up_roof_2=1)),
}
# What sets a district apart from others of its style.
OWN = {
    "khartoum": dict(walls=((0.72, 0.56, 0.4), (0.78, 0.65, 0.48), (0.66, 0.5, 0.36), (0.5, 0.62, 0.66), (0.62, 0.66, 0.5)),
                     carts=dict(tuktuk_0=6, tuktuk_1=6, cart_0=1, cart_2=2, cart_3=1, cart_4=2),
                     add=dict(zeer_0=6, zeer_1=6, stall_pottery_0=3), cars=(("minibus", 5, ((0.92, 0.92, 0.9), (0.85, 0.84, 0.8))), ("pickup", 3, WHITES), ("sedan", 3, WHITES + OLD_PAINTS), ("taxi_yellow", 3, ((0.93, 0.75, 0.15),)), ("pickup_load_2", 2, OLD_PAINTS)),
                     over=dict(wires=5, strip=3, bulbs=1), row=0.55,
                     upper=dict(floors=(5, 4, 1, 0), kinds=dict(up_brick_0=1, up_brick_1=2, up_balcony_1=2, up_win_1=2), roofs=dict(up_roof_4=4, up_roof_2=2, up_roof_1=1))),
    "cairo_downtown": dict(row=0.55, park=0.75, green=0.6, mess=0.7, upper=dict(floors=(1, 2, 3, 4), kinds=dict(up_balcony_0=3, up_balcony_1=3, up_win_0=2, up_win_1=2, up_arch_1=1), roofs=dict(up_roof_4=4, up_roof_1=2, up_roof_0=2))),
    "beirut": dict(row=0.4, park=0.75, mess=0.25, green=1.0, over=dict(wires=3, flags=2, bulbs=3, strip=1),
                   upper=dict(floors=(1, 3, 3, 2), kinds=dict(up_arch_1=5, up_arch_0=2, up_balcony_0=2, up_balcony_1=2), roofs=dict(up_roof_4=5, up_roof_1=1, up_roof_0=1)),
                   wall=dict(planter_0=4, planter_1=4, cafe_2=3, cafe_3=3, pots_1=3, pots_2=2, scooter_0=3, scooter_1=3, bicycle_1=1, dumpster_0=1, chairs_1=1)),
    "amman": dict(add=dict(shop_baker=2), row=0.55, mess=0.5),
    # The walled town of old: no motor cars, and all of it a market round the square.
    "town": dict(lot=dict(shelter=3, stall_dates_0=3, stall_carpets_0=2, stall_spice_0=2, dikka_0=3, dikka_1=2, sacks_0=3, sacks_1=2, sacks_2=2, zeer_0=3, zeer_1=2, cart_0=3, cart_2=2, crates_1=2, pots_1=1, stall_pottery_0=2, yard=1, heap_1=1)),
    "deira": dict(add=dict(cart_2=4, sacks_2=4, cartons_0=4), row=0.6),
}


def smooth(a, b, x):
    t = max(0.0, min(1.0, (x - a) / (b - a)))
    return t * t * (3 - 2 * t)


class Layout:
    def __init__(self, name, cities, maps, shapes):
        self.g = Ground(name, cities, maps)
        self.name = name
        self.kit = shapes
        style = self.g.city.get("style", "cairene")
        self.p = dict(CITY.get(style, CITY["cairene"]))
        own = OWN.get(name, {})
        self.p.update({k: v for k, v in own.items() if k != "add"})
        for thing, n in own.get("add", {}).items():
            for group in ("stalls", "wall", "shops", "carts"):
                if thing in self.p[group] or (thing.startswith("stall") and group == "stalls") or (thing.startswith("shop") and group == "shops") or (group == "wall" and not thing.startswith(("stall", "shop", "cart"))) or (group == "carts" and thing.startswith("cart_")):
                    self.p[group] = dict(self.p[group], **{thing: n})
                    break
        self.r = random.Random("streets " + name)
        self.out = {}
        self.fronts = []        # the shops' and yards' fronts, as walls things can stand and hang on
        self.radios, self.count = [], {}
        self.old = style not in ("gulf_modern",)
        self.p.setdefault("upper", UPPER.get(style, UPPER["cairene"]))
        with open(os.path.join(os.path.dirname(os.path.abspath(__file__)), "landmarks.json"), encoding="utf-8") as f:
            known = json.load(f)["districts"].get(name, {})
        self.marks = [tuple(m["at"]) for m in known.get("landmarks", [])] or [self.g.mark]
        self.monuments(known.get("monuments", []))
        self.fountains()
        self.rows()
        self.corners()
        self.kerbs()
        self.stands()
        self.against()
        self.lots()
        self.above()
        self.hang()

    # ---- Small things

    def pick(self, table):
        """One of {name: weight}."""
        at = self.r.random() * sum(table.values())
        for k, w in table.items():
            at -= w
            if at <= 0:
                return k
        return next(iter(table))

    def heart(self, x, z):
        """1 in the middle of things (by the landmark), 0 at the ground's edge."""
        return 1.0 - smooth(90.0, 330.0, min(math.hypot(x - m[0], z - m[1]) for m in self.marks))

    def size(self, name):
        k = self.kit[name]
        return k["low"], k["high"]

    def put(self, name, x, z, yaw, y=0.0, scale=(1.0, 1.0, 1.0), paint=WHITE, take=True, bits=BUSY, room=0.1):
        """Sets a thing down if there is room for it; its footprint is taken then."""
        lo, hi = self.size(name)
        w, d = (hi[0] - lo[0]) * scale[0], (hi[2] - lo[2]) * scale[2]
        s, c = math.sin(math.radians(yaw)), math.cos(math.radians(yaw))
        mx, mz = (hi[0] + lo[0]) / 2 * scale[0], (hi[2] + lo[2]) / 2 * scale[2]
        cx, cz = x + mx * c + mz * s, z - mx * s + mz * c
        if not self.g.within(cx, cz, 6) or (bits and not self.g.free(cx, cz, yaw, w - 2 * room, d - 2 * room, bits)):
            return False
        if take:
            self.g.box(cx, cz, yaw, w, d, TAKEN)
        self.out.setdefault(name, []).append((x, y, z, yaw, scale, paint))
        return True

    def paint(self, name):
        r = self.r
        if name.startswith(("stall", "umbrella", "foul", "strip", "tuktuk", "corn")):
            c = r.choice(CLOTHS)
        elif name.startswith(("chairs", "cafe")):
            c = r.choice(PLASTIC)
        elif name.startswith(("scooter", "bicycle", "dumpster", "pots", "gas")):
            c = r.choice(CLOTHS if not name.startswith("dumpster") else ((0.2, 0.4, 0.28), (0.25, 0.35, 0.5), (0.5, 0.5, 0.48)))
        elif name.startswith(("shop", "yard", "kiosk")):
            c = r.choice(self.p["walls"])
        else:
            return WHITE
        k = r.uniform(0.86, 1.08)
        return tuple(min(1.0, v * k) for v in c)

    def monuments(self, all_):
        """What this kit builds of the city's own landmarks, where the map says each stands (landmarks.json)."""
        self.cleared = []
        for name, x, z, yaw in all_:
            s, c = math.sin(math.radians(yaw)), math.cos(math.radians(yaw))
            self.out.setdefault(name, []).append((x, 0.0, z, yaw, (1.0, 1.0, 1.0), WHITE))
            reach = 0.0
            for bx, by, bz, w, h, d, turn in self.kit[name]["solid"]:
                if by - h / 2 < 2.0:
                    # (Two metres round it stay free, to go round and to be seen.)
                    self.g.box(x + bx * c + bz * s, z - bx * s + bz * c, yaw + turn, w + 4, d + 4, OPEN)
                    self.g.box(x + bx * c + bz * s, z - bx * s + bz * c, yaw + turn, w, d, TAKEN)
                    reach = max(reach, math.hypot(bx, bz) + max(w, d) / 2)
            self.cleared.append((x, z, reach))

    # ---- The streets' edges

    def along(self, s, side, off, step):
        """Points beside a street, `off` from its middle: (x, z, the way in to the street, the way along it)."""
        for a, b in zip(s["pts"], s["pts"][1:]):
            run = math.hypot(b[0] - a[0], b[1] - a[1])
            if run < 0.5:
                continue
            u = ((b[0] - a[0]) / run, (b[1] - a[1]) / run)
            n = (-u[1] * side, u[0] * side)        # out of the street
            t = step / 2
            while t <= run:
                yield a[0] + u[0] * t + n[0] * off, a[1] + u[1] * t + n[1] * off, (-n[0], -n[1]), u, t, run
                t += step

    def rows(self):
        """Small shops, yards and gates along the streets' empty edges."""
        r, g = self.r, self.g
        deep = 2.8
        for s in sorted(self.g.streets, key=lambda s: -s["w"]):
            if s["kind"].split("_")[0] in ("motorway", "trunk", "steps", "path", "track", "cycleway"):
                continue
            back = 2.2 if s["w"] >= 10 else 0.75 if s["w"] >= 5 else 0.55
            for side in (-1, 1):
                left, kind, wall = 0, "shop", r.choice(self.p["walls"])
                house = [0, 0, None, None, None]        # what is over the shops: how many more it is over, floors, two kinds, its roof
                for a, b in zip(s["pts"], s["pts"][1:]):
                    run = math.hypot(b[0] - a[0], b[1] - a[1])
                    if run < 3.7:
                        continue
                    u = ((b[0] - a[0]) / run, (b[1] - a[1]) / run)
                    n = (-u[1] * side, u[0] * side)
                    yaw = turned(-n[0], -n[1])
                    t = 0.0
                    while t < run - 3.0:
                        if left <= 0:
                            # Another owner: his trade, his plaster, and now and then a passage to what lies behind.
                            heart = self.heart(a[0] + u[0] * t, a[1] + u[1] * t)
                            kind = "shop" if r.random() < self.p["row"] * (0.45 + 0.7 * heart) else "yard"
                            left = r.randint(3, 7) if kind == "shop" else r.randint(2, 5)
                            wall = r.choice(self.p["walls"])
                            house[0] = 0
                            t += r.uniform(1.8, 2.6)
                            continue
                        wide = 3.62 if kind == "shop" else 4.02
                        m = t + wide / 2
                        off = s["w"] / 2 + back
                        if kind == "shop":
                            # (Its back is at the shape's middle line: it stands `deep` behind its front.)
                            x, z = a[0] + u[0] * m + n[0] * (off + deep), a[1] + u[1] * m + n[1] * (off + deep)
                            mx, mz = x - n[0] * deep / 2, z - n[1] * deep / 2
                            if g.within(x, z, -2) and g.free(mx, mz, yaw, wide - 0.8, deep, HOUSE | ROAD | TAKEN | OPEN):
                                heart = self.heart(x, z)
                                name = self.pick(self.p["shops"]) if r.random() < 0.35 + 0.45 * heart else r.choice(SHUT)
                                lo, hi = self.size(name)
                                goods = hi[2] - deep
                                front = (x - n[0] * (deep + goods / 2 + 0.1), z - n[1] * (deep + goods / 2 + 0.1))
                                if goods > 0.5 and not g.free(*front, yaw, 3.0, goods - 0.2, HOUSE | WAY | TAKEN | OPEN):
                                    name = r.choice(SHUT)
                                    goods = self.size(name)[1][2] - deep
                                k = r.uniform(0.94, 1.05)
                                self.out.setdefault(name, []).append((x, 0.0, z, yaw, (1.0, 1.0, 1.0), tuple(min(1.0, c * k) for c in wall)))
                                if house[0] <= 0:
                                    up = self.p["upper"]
                                    house = [r.randint(2, 3), self.pick(dict(enumerate(up["floors"]))), self.pick(up["kinds"]), self.pick(up["kinds"]), self.pick(up["roofs"])]
                                    wall = wall if r.random() < 0.4 else r.choice(self.p["walls"])
                                house[0] -= 1
                                self.over_shop(x, z, yaw, n, house, wall)
                                g.box(mx, mz, yaw, wide, deep, TAKEN)
                                if goods > 0.5:
                                    g.box(*front, yaw, 3.3, goods, TAKEN)
                                self.fronts.append(dict(at=(x, z), n=(-n[0], -n[1]), w=wide, name=name, shop=True))
                                left -= 1
                                t += wide
                                continue
                        else:
                            x, z = a[0] + u[0] * m + n[0] * (off + 0.3), a[1] + u[1] * m + n[1] * (off + 0.3)
                            if g.within(x, z, -2) and g.free(x, z, yaw, wide - 0.4, 0.5, HOUSE | ROAD | TAKEN | OPEN) and not g.at(x + n[0] * 1.6, z + n[1] * 1.6) & HOUSE:
                                name = self.pick(dict(yard_0=6, yard_2=2, yard_1=1.3 * self.p["mess"], yard_3=0.8 * self.p["mess"] + 0.1))
                                self.out.setdefault(name, []).append((x, 0.0, z, yaw, (1.0, 1.0, 1.0), wall))
                                g.box(x, z, yaw, wide, 0.7, TAKEN)
                                self.fronts.append(dict(at=(x, z), n=(-n[0], -n[1]), w=wide, name=name, shop=False))
                                left -= 1
                                t += wide
                                continue
                        t += 0.9
        # (Only now are the new houses walls to the map: cables and washing hang between them too.)
        for h, u in self.units:
            g.houses.append(u)
            g.fill(u["poly"], HOUSE, len(g.houses) - 1)
            for (ax, az), (bx, bz) in zip(u["poly"], u["poly"][1:] + u["poly"][:1]):
                run = math.hypot(bx - ax, bz - az)
                ux, uz = (bx - ax) / run, (bz - az) / run
                g.edges.append(dict(a=(ax, az), u=(ux, uz), n=(uz, -ux), run=run, height=h, kind="unit", house=len(g.houses) - 1, holes=[]))
        self.count["shops"] = sum(f["shop"] for f in self.fronts)
        self.count["with floors over them"] = len(self.units)
        self.count["yards"] = len(self.fronts) - self.count["shops"]

    def over_shop(self, x, z, yaw, n, house, wall):
        """The floors over one shop's width, and their roof."""
        _, floors, one, two, top = house
        if floors <= 0:
            return
        y = 3.3
        for i in range(floors):
            name = one if (house[0] + i) % 2 else two
            self.out.setdefault(name, []).append((x, y, z, yaw, (1.0, 1.0, 1.0), wall))
            y += STOREY
        # (A tank or a dish on one of them, not on each.)
        self.out.setdefault("up_roof_4" if top in ("up_roof_0", "up_roof_1") and house[0] % 2 else top, []).append((x, y, z, yaw, (1.0, 1.0, 1.0), wall))
        u = (n[1], -n[0])
        k, d = 1.81, 2.8
        poly = [(x - u[0] * k, z - u[1] * k), (x + u[0] * k, z + u[1] * k), (x + u[0] * k - n[0] * d, z + u[1] * k - n[1] * d), (x - u[0] * k - n[0] * d, z - u[1] * k - n[1] * d)]
        if sum(a[0] * c[1] - c[0] * a[1] for a, c in zip(poly, poly[1:] + poly[:1])) < 0:
            poly.reverse()
        self.units.append((y, dict(poly=poly, height=y, kind="unit", name="", ar="", bay=two.startswith("up_bay") or one.startswith("up_bay"))))

    def fountains(self):
        """Running water in the squares: by each landmark that has room for it, and in the widest places."""
        g, r = self.g, self.r
        self.units = []
        best = []
        for m in self.marks:
            for q in range(260):
                d, a = 3.0 * math.sqrt(q), q * 2.39996
                x, z = m[0] + d * math.cos(a), m[1] + d * math.sin(a)
                if g.within(x, z, -12) and g.free(x, z, 0, 9.0, 9.0, HOUSE | WAY | TAKEN | OPEN) and all(math.hypot(x - b[0], z - b[1]) > 40 for b in best):
                    best.append((x, z))
                    break
        for x, z in best:
            _, e, _ = g._find(x, z, 12.0)
            yaw = turned(*e["n"]) if e else 0.0
            self.put("fountain", x, z, yaw)
            # Green and seats round it: cover from every side, with ways in between.
            for i in range(8):
                a = math.radians(yaw + i * 45 + 22.5)
                px, pz = x + math.sin(a) * 4.0, z + math.cos(a) * 4.0
                what = ("planter_0", "dikka_0")[i % 2] if self.p["green"] > 0.3 else ("dikka_1", "pots_2")[i % 2]
                if i % 4 != 3:
                    self.put(what, px, pz, math.degrees(a), paint=self.paint(what))
        self.count["fountains"] = len(self.out.get("fountain", []))

    def corners(self):
        """A kiosk, a lamp or a planter where two streets meet."""
        g, r = self.g, self.r
        met = {}
        for s in g.streets:
            for p in (s["pts"][0], s["pts"][-1]):
                met.setdefault((round(p[0]), round(p[1])), []).append(s)
        for (x, z), all_ in sorted(met.items()):
            if len(all_) < 2 or not g.within(x, z, -5):
                continue
            w = max(s["w"] for s in all_)
            turns = [r.uniform(0, 360) + q * 90 for q in range(4)]
            for q, yaw in enumerate(turns):
                d = w / 2 + r.uniform(1.4, 2.6)
                px, pz = x + math.sin(math.radians(yaw)) * d, z + math.cos(math.radians(yaw)) * d
                if q == 0 and r.random() < 0.35:
                    n = r.choice(("kiosk_0", "kiosk_1"))
                    if self.put(n, px + math.sin(math.radians(yaw)) * 1.2, pz + math.cos(math.radians(yaw)) * 1.2, yaw + 180, paint=self.paint("kiosk"), bits=BUSY | ROAD):
                        continue
                if q == 1 and r.random() < 0.3 + 0.5 * self.p["green"]:
                    self.put(r.choice(("planter_0", "planter_1")), px, pz, yaw + 180, paint=self.paint("pots"))

    # ---- In the street

    def car(self):
        k = self.pick({i: c[1] for i, c in enumerate(self.p["cars"])})
        name, _, paints = self.p["cars"][k]
        return name, self.r.choice(paints)

    def kerbs(self):
        """Parked cars in runs along the roads, on one side of a narrow one."""
        r, g = self.r, self.g
        n = 0
        for s in g.streets:
            if s["w"] < 5 or s["kind"].split("_")[0] in ("motorway", "trunk", "pedestrian", "living", "footway", "steps", "track", "path", "cycleway"):
                continue
            sides = (-1, 1) if s["w"] >= 10 else (r.choice((-1, 1)),)
            off = s["w"] / 2 - 1.05 if s["w"] >= 6 else s["w"] / 2 + 0.2
            for side in sides:
                run_left, gap = 0, 0.0
                for x, z, inn, u, t, run in self.along(s, side, off, 1.0):
                    if gap > 0:
                        gap -= 1.0
                        continue
                    if run_left <= 0:
                        run_left = r.randint(2, 6)
                        if r.random() > self.p["park"]:
                            gap = r.uniform(8, 22)
                            run_left = 0
                            continue
                    name, paint = self.car()
                    lo, hi = self.size(name)
                    ways = turned(*u) + (180 if side > 0 else 0) + r.uniform(-3, 3)
                    if self.put(name, x + r.uniform(-0.12, 0.12), z + r.uniform(-0.12, 0.12), ways, paint=paint, room=0.05):
                        n += 1
                        run_left -= 1
                        gap = hi[2] - lo[2] + r.uniform(0.2, 0.9)
        self.count["cars at the kerb"] = n

    def stands(self):
        """Stalls in rows, and carts, facing the street's middle: thick by the landmark, thin at the edge."""
        r, g = self.r, self.g
        n = 0
        for s in g.streets:
            kind = s["kind"].split("_")[0]
            if kind in ("motorway", "trunk", "primary", "secondary", "steps", "track", "cycleway"):
                continue
            foot = kind in ("pedestrian", "living", "footway") or (self.old and s["w"] <= 7)
            for side in (-1, 1):
                gap = r.uniform(0, 5)
                line = None
                for x, z, inn, u, t, run in self.along(s, side, max(s["clear"] + 0.95, s["w"] / 2 - 0.75), 0.8):
                    if gap > 0:
                        gap -= 0.8
                        continue
                    heart = self.heart(x, z)
                    if not foot or r.random() > (0.3 + 0.65 * heart) * self.p["loose"]:
                        gap = r.uniform(3, 9)
                        continue
                    # (Neighbours sell alike, as in any souq.)
                    if line is None or r.random() < 0.3:
                        line = self.pick(self.p["stalls"]) if r.random() < 0.35 + 0.4 * heart else self.pick(self.p["carts"])
                    name = line
                    yaw = turned(*inn) + r.uniform(-4, 4)
                    if name.startswith(("cart", "tuktuk", "scooter", "bicycle", "pear", "corn")):
                        yaw = turned(*u) + r.choice((0, 180)) + r.uniform(-12, 12) if not name.startswith(("pear", "corn")) else yaw
                    if name == "umbrella":
                        name = r.choice(("umbrella_0", "umbrella_1"))
                        under = r.choice([k for k in self.p["wall"] if k.startswith(("cafe", "crates", "sacks_0", "pots_1"))] or ["cafe_0"])
                        if self.put(name, x, z, yaw, paint=self.paint(name), take=False):
                            self.put(under, x + inn[0] * 0.2, z + inn[1] * 0.2, yaw, paint=self.paint(under))
                            n += 1
                            gap = 3.2
                        continue
                    if self.put(name, x, z, yaw, paint=self.paint(name)):
                        n += 1
                        lo, hi = self.size(name)
                        gap = max(hi[0] - lo[0], 1.5) + (r.uniform(0.15, 0.7) if r.random() < 0.6 + 0.3 * heart else r.uniform(2.5, 7))
        self.count["stalls and carts"] = n

    # ---- Against the walls

    def faces(self):
        """Every wall that looks on a street: (start, along, out, run, height, holes, its house)."""
        g = self.g
        for e in g.edges:
            if e["kind"] in QUIET or e["kind"] == "unit" or e["run"] < 1.2:
                continue
            mx, mz = e["a"][0] + e["u"][0] * e["run"] / 2, e["a"][1] + e["u"][1] * e["run"] / 2
            if not g.within(mx, mz):
                continue
            yield e

    def looks_on_street(self, x, z, n, reach=5.0):
        t = 0.6
        while t < reach:
            c = self.g.at(x + n[0] * t, z + n[1] * t)
            if c & HOUSE:
                return False
            if c & ROAD:
                return True
            t += 0.6
        return False

    def against(self):
        """What people leave, sit on and sell against the walls of a street."""
        r, g = self.r, self.g
        n = 0
        walls = [(e["a"], e["u"], e["n"], e["run"], e) for e in self.faces()]
        for f in self.fronts:
            if not f["shop"]:
                u = (f["n"][1], -f["n"][0])
                u = (-f["n"][1], f["n"][0])
                a = (f["at"][0] - u[0] * f["w"] / 2 + f["n"][0] * 0.3, f["at"][1] - u[1] * f["w"] / 2 + f["n"][1] * 0.3)
                walls.append((a, u, f["n"], f["w"], None))
        for a, u, out, run, e in walls:
            t = r.uniform(0.6, 2.4)
            while t < run - 0.5:
                x, z = a[0] + u[0] * t, a[1] + u[1] * t
                if not self.looks_on_street(x + out[0] * 0.2, z + out[1] * 0.2, out):
                    t += 1.6
                    continue
                heart = self.heart(x, z)
                if r.random() > (0.42 + 0.5 * heart) * self.p["loose"]:
                    t += r.uniform(1.5, 5.0)
                    continue
                name = self.pick(self.p["wall"])
                lo, hi = self.size(name)
                yaw = turned(*out)
                deep, wide = -lo[2], hi[0] - lo[0]
                if name.startswith(("scooter", "bicycle")):
                    # (Leant along the wall, not nose to it.)
                    yaw += r.choice((90, -90))
                    deep, wide = max(-lo[0], hi[0]), hi[2] - lo[2]
                    yaw += r.uniform(-9, 9)
                elif not name.startswith("litter"):
                    yaw += r.uniform(-5, 5)
                x, z = x + out[0] * (deep + 0.07), z + out[1] * (deep + 0.07)
                if self.put(name, x, z, yaw, paint=self.paint(name), take=not name.startswith("litter"), bits=BUSY, room=0.2):
                    n += 1
                    t += wide + r.uniform(0.2, 2.6 - 1.4 * heart)
                else:
                    t += 0.8
        self.count["against walls"] = n

    # ---- The open lots

    def lots(self):
        """Cover on the ground between the streets: what fills a real city's empty lots."""
        r, g = self.r, self.g
        n = 0
        step = 7.5
        z = g.play[2] + 3
        while z < g.play[3] - 3:
            x = g.play[0] + 3
            while x < g.play[1] - 3:
                px, pz = x + r.uniform(-2.6, 2.6), z + r.uniform(-2.6, 2.6)
                x += step
                if g.at(px, pz) & (HOUSE | ROAD | OPEN | TAKEN) or r.random() > 0.55 + 0.4 * self.p["loose"]:
                    continue
                name = self.pick(self.p["lot"])
                if g.at(px, pz) & LAWN:
                    # (In a park: benches and beds of plants, by a path or under the palms; no cars, no rubble.)
                    if r.random() < 0.45:
                        name = r.choice(("planter_0", "planter_1", "dikka_0", "dikka_1", "pots_2"))
                        n += self.put(name, px, pz, r.choice((0, 90, 180, 270)) + r.uniform(-6, 6), paint=self.paint(name), bits=BUSY | ROAD)
                    continue
                # Turned as the nearest wall or street is.
                _, e, _ = g._find(px, pz, 14.0)
                yaw = (turned(*e["n"]) if e else r.uniform(0, 360)) + r.choice((0, 90, 180, 270)) * (e is None or r.random() < 0.4)
                u = (math.cos(math.radians(yaw)), -math.sin(math.radians(yaw)))
                if name == "cars":
                    # A few side by side, as they stand on any open ground.
                    k = r.randint(1, 5)
                    for i in range(k):
                        car, paint = self.car()
                        n += self.put(car, px + u[0] * (i - k / 2) * 2.75, pz + u[1] * (i - k / 2) * 2.75, yaw + r.choice((0, 0, 0, 180)) + r.uniform(-4, 4), paint=paint, bits=BUSY | ROAD | LAWN)
                elif name == "yard":
                    wall = r.choice(self.p["walls"])
                    k = r.randint(2, 5)
                    for i in range(k):
                        piece = r.choice(("yard_0", "yard_0", "yard_1", "yard_0", "yard_2"))
                        if self.put(piece, px + u[0] * (i - k / 2) * 4.02, pz + u[1] * (i - k / 2) * 4.02, yaw, paint=wall, bits=BUSY | ROAD, room=0.3):
                            n += 1
                            self.fronts.append(dict(at=(px + u[0] * (i - k / 2) * 4.02, pz + u[1] * (i - k / 2) * 4.02), n=(math.sin(math.radians(yaw)), math.cos(math.radians(yaw))), w=4.0, name=piece, shop=False))
                elif name == "shelter":
                    if self.put(name, px, pz, yaw, bits=BUSY | ROAD):
                        n += 1
                        fore = (math.sin(math.radians(yaw)), math.cos(math.radians(yaw)))
                        for dx in (-1.0, 0.9):
                            what = r.choice(("crates_0", "sacks_1", "barrels_0", "cartons_0", "bricks_0", "chairs_2", "crates_1"))
                            self.out.setdefault(what, []).append((px + u[0] * dx + fore[0] * 1.1, 0.0, pz + u[1] * dx + fore[1] * 1.1, yaw + r.uniform(-8, 8), (1.0, 1.0, 1.0), self.paint(what)))
                elif name == "kiosk":
                    n += self.put(r.choice(("kiosk_0", "kiosk_1")), px, pz, yaw, paint=self.paint("kiosk"), bits=BUSY | ROAD)
                else:
                    big = r.uniform(0.9, 1.25) if name.startswith("heap") else 1.0
                    n += self.put(name, px, pz, yaw + r.uniform(-20, 20), paint=self.paint(name), scale=(big, big, big), bits=BUSY | ROAD)
            z += step
        self.count["on open ground"] = n

    # ---- On the walls

    def blank(self, e, t, w, y0, y1):
        """No window or door behind a stretch of a wall."""
        if t - w / 2 < 0.15 or t + w / 2 > e["run"] - 0.15 or y1 > e["height"] - 0.3:
            return False
        for a, b, y, top, _ in e["holes"]:
            if a < t + w / 2 + 0.08 and b > t - w / 2 - 0.08 and y < y1 + 0.05 and top > y0 - 0.05:
                return False
        return True

    def on(self, name, e, t, y, out=0.012, scale=(1.0, 1.0, 1.0), paint=WHITE):
        self.out.setdefault(name, []).append((e["a"][0] + e["u"][0] * t + e["n"][0] * out, y, e["a"][1] + e["u"][1] * t + e["n"][1] * out, turned(*e["n"]), scale, paint))
        # (Something hangs there now.)
        lo, hi = self.size(name)
        w = (hi[0] - lo[0]) * scale[0]
        e["holes"].append((t - w / 2, t + w / 2, y + lo[1], y + hi[1], False))

    def hang(self):
        """Bills, painted walls, meters, dripping pipes, dishes, vines, goods hung out, lamps, numbers, street names."""
        r, g = self.r, self.g
        mess, green = self.p["mess"], self.p["green"]
        plates = self.plates()
        n = 0
        for e in self.faces():
            fort = e["kind"] in ("fort", "public")
            t = r.uniform(0.5, 1.5)
            lamp = r.uniform(3, 12)
            while t < e["run"] - 0.4:
                x, z = e["a"][0] + e["u"][0] * t, e["a"][1] + e["u"][1] * t
                if not self.looks_on_street(x, z, e["n"], 7.0):
                    t += 2.0
                    continue
                heart = self.heart(x, z)
                lamp -= 1.0
                roll = r.random()
                if lamp <= 0 and self.blank(e, t, 0.3, 2.9, 3.7):
                    self.on("wall_lamp", e, t, 3.35)
                    lamp = r.uniform(9, 16)
                elif fort:
                    pass
                elif roll < 0.13 * (0.4 + mess) and self.blank(e, t, 2.0, 1.0, 2.1):
                    k = r.randint(0, 2)
                    if self.blank(e, t, (2.2, 3.1, 1.6)[k], 1.0, 2.4):
                        self.on("posters_%d" % k, e, t, 1.6)
                        t += 1.5
                elif roll < 0.2 * (0.5 + 0.5 * mess) and e["height"] > 6 and self.blank(e, t, 3.4, 3.6, 5.4):
                    self.on("advert_%d" % r.randint(0, 3), e, t, r.uniform(4.5, 4.9) if e["height"] > 8 else 4.5)
                    t += 2.0
                elif roll < 0.3 and heart > 0.2 and self.blank(e, t, 2.4, 0.7, 2.7) and self.old:
                    kind = r.choice((0, 1, 2, 3, 4, 5))
                    self.on("wall_goods_%d" % kind, e, t, 0.0, 0.03)
                    t += 1.6
                elif roll < 0.38 and self.blank(e, t, 0.4, 0.2, 2.9) and mess > 0.15:
                    self.on("drip", e, t, r.uniform(2.6, 3.0) - 2.7 + 0.0)
                elif roll < 0.44 and mess > 0.15 and self.blank(e, t, 1.5, 1.0, 4.1):
                    self.on("meters", e, t, 1.7)
                elif roll < 0.44 + 0.09 * green and self.blank(e, t, 3.0, 0.0, 2.2) and g.at(x + e["n"][0] * 0.6, z + e["n"][1] * 0.6) & TAKEN == 0:
                    self.on("vine_%d" % r.randint(0, 1), e, t, 0.0)
                    t += 2.2
                elif roll < 0.66 and roll > 0.62 and heart > 0.45 and self.blank(e, t, 4.8, 2.9, 3.9):
                    self.on("banner_%d" % r.randint(0, 3), e, t, 3.8, 0.04)
                    t += 2.6
                elif roll > 0.97 and self.blank(e, t, 1.0, 3.4, 4.7):
                    self.on("dish_0", e, t, 3.9)
                n += 1
                t += r.uniform(0.8, 1.6)
        # A name on every shop's band that has none (the old maps left them plain).
        shops = [f["at"] for f in self.fronts]
        for x, y, z, w in g.bands():
            d, e, t = g._find(x, z, 0.6)
            if e is None or any(abs(p[0] - x) < 2.6 and abs(p[1] - z) < 2.6 for p in shops):
                continue
            span = min(1.0, (w - 0.3) / 2.56)
            self.on("name_board", e, t, y, max(d, 0.012) + 0.012, (span, 1.0, 1.0))
        # (A cloth banner tied across a shop's own board would hide the name and hang through the board.)
        for k in range(4):
            name = "banner_%d" % k
            if name in self.out:
                self.out[name] = [p for p in self.out[name] if not any(abs(p[1] - 0.4 - b[1]) < 0.4 + b[4] / 2 and math.hypot(p[0] - b[0], p[2] - b[2]) < 2.2 + b[3] / 2 for b in g.boards)]
        # Yard walls carry bills and vines too.
        for f in self.fronts:
            if f["name"] != "yard_0":
                continue
            x, z = f["at"][0] + f["n"][0] * 0.24, f["at"][1] + f["n"][1] * 0.24
            yaw = turned(*f["n"])
            roll = r.random()
            if roll < 0.28 * (0.3 + mess):
                self.out.setdefault("posters_%d" % r.randint(0, 2), []).append((x, 1.35, z, yaw, (1.0, 1.0, 1.0), WHITE))
            elif roll < 0.42 * (0.3 + mess):
                self.out.setdefault("advert_%d" % r.randint(0, 3), []).append((x, 1.25, z, yaw, (1.0, 1.0, 1.0), WHITE))
            elif roll > 1.0 - 0.3 * green:
                self.out.setdefault("vine_%d" % r.randint(0, 1), []).append((x - f["n"][0] * 0.02, 0.0, z - f["n"][1] * 0.02, yaw, (0.95, 0.66, 1.0), WHITE))
        # A number by every door.
        for k, (x, z, nx, nz) in enumerate(g.doors):
            d, e, t = g._find(x, z, 0.5)
            if e is not None and e["kind"] not in QUIET:
                for side in (0.95, -0.95):
                    if self.blank(e, t + side, 0.2, 1.7, 2.0):
                        self.on("number_%d" % ((k * 7) % 12), e, t + side, 1.86)
                        break
        # The street's name, again and again along it.
        done = 0
        for s, k in plates:
            since = 99.0
            for x, z, inn, u, _, _ in self.along(s, 1, 0.0, 2.0):
                since += 2.0
                if since < 38.0 or not g.within(x, z, -3):
                    continue
                for side in (-1, 1):
                    hit = g.wall(x, z, -u[1] * side, u[0] * side, s["w"] / 2 + 9.0)
                    if not hit or hit[1]["kind"] in QUIET:
                        continue
                    new = hit[1]["kind"] == "unit"
                    # (Over the small shops it hangs above their boards.)
                    y = 3.62 if new else 2.75
                    if new and g.houses[hit[1]["house"]]["bay"] or not self.blank(hit[1], hit[2], 1.0, y - 0.2, y + 0.2):
                        continue
                    self.on("plate_%d" % k, hit[1], hit[2], y)
                    done, since = done + 1, 0.0
                    break
        self.count["street plates"] = done

    def plates(self):
        """The streets whose names are on the printed sheet."""
        out = []
        for s in self.g.streets:
            for k, (city, name) in enumerate(STREETS):
                if city == self.name and s["name"].startswith(tuple(name.split("|"))):
                    out.append((s, k))
        return out

    # ---- Over the lanes

    def above(self):
        """Cables, washing, canvas, matting, flags and lamps from wall to wall; poles where there is no wall."""
        r, g = self.r, self.g
        n = 0
        lengths = dict(wires=(6, 10, 15, 22), washing=(5, 8), flags=(8, 13), bulbs=(8, 13), lanterns=(6, 9), strip=(4, 6, 8), mats=(4, 6))
        shade = {}
        for s in g.streets:
            if s["kind"].split("_")[0] in ("motorway", "trunk"):
                continue
            for a, b in zip(s["pts"], s["pts"][1:]):
                run = math.hypot(b[0] - a[0], b[1] - a[1])
                if run < 1.5:
                    continue
                u = ((b[0] - a[0]) / run, (b[1] - a[1]) / run)
                t = r.uniform(0.5, 4.0)
                while t < run:
                    x, z = a[0] + u[0] * t, a[1] + u[1] * t
                    heart = self.heart(x, z)
                    t += r.uniform(3.0, 7.5) * (1.35 - 0.6 * heart)
                    if not g.within(x, z):
                        continue
                    skew = r.uniform(-0.28, 0.28)
                    dx, dz = -u[1] + u[0] * skew, u[0] + u[1] * skew
                    k = math.hypot(dx, dz)
                    dx, dz = dx / k, dz / k
                    one, two = g.wall(x, z, dx, dz, 14.0), g.wall(x, z, -dx, -dz, 14.0)
                    if not one or not two or one[1]["kind"] in QUIET or two[1]["kind"] in QUIET:
                        continue
                    wide = one[0] + two[0]
                    kinds = {q: w for q, w in self.p["over"].items() if q in lengths and lengths[q][0] * 0.72 <= wide <= lengths[q][-1] * 1.15}
                    if not kinds:
                        continue
                    what = self.pick(kinds)
                    low = min(one[1]["height"], two[1]["height"])
                    y = dict(wires=r.uniform(4.6, 7.0), washing=r.uniform(5.6, 9.0), flags=r.uniform(4.6, 5.6), bulbs=r.uniform(4.0, 4.6), lanterns=r.uniform(4.3, 5.0), strip=r.uniform(4.2, 5.4), mats=r.uniform(3.9, 4.6))[what]
                    y = min(y, low - 0.5)
                    if y < 3.7:
                        continue
                    L = min(lengths[what], key=lambda q: abs(q - wide))
                    mid = (one[0] - two[0]) / 2
                    cx, cz = x + dx * mid, z + dz * mid
                    yaw = math.degrees(math.atan2(-dz, dx))
                    if what in ("strip", "mats"):
                        # Shade in stretches: three to seven one after another.
                        for q in range(r.randint(3, 7)):
                            ox, oz = x + u[0] * q * 2.15, z + u[1] * q * 2.15
                            i, j = g.wall(ox, oz, dx, dz, 12.0), g.wall(ox, oz, -dx, -dz, 12.0)
                            if not i or not j or i[1]["kind"] in QUIET or j[1]["kind"] in QUIET or not lengths[what][0] * 0.7 <= i[0] + j[0] <= lengths[what][-1] * 1.2:
                                break
                            wq = i[0] + j[0]
                            Lq = min(lengths[what], key=lambda v: abs(v - wq))
                            key = (int(ox // 2), int(oz // 2))
                            if key in shade:
                                break
                            shade[key] = 1
                            m = (i[0] - j[0]) / 2
                            self.out.setdefault("%s_%d" % (what, Lq), []).append((ox + dx * m, y + r.uniform(-0.12, 0.12), oz + dz * m, yaw, (wq / Lq, 1.0, 1.0), self.paint("strip")))
                            n += 1
                        t += 6
                        continue
                    self.out.setdefault("%s_%d" % (what, L), []).append((cx, y, cz, yaw + (180 if r.random() < 0.5 else 0), (wide / L, 1.0, 1.0), WHITE))
                    n += 1
                    if what == "wires" and r.random() < 0.6:
                        # (Cables come in company.)
                        self.out["%s_%d" % (what, L)].append((cx + u[0] * 0.5, y + r.uniform(-0.5, 0.5), cz + u[1] * 0.5, yaw + r.uniform(-7, 7), (wide / L * 0.985, 1.2, 1.0), WHITE))
        self.count["over the lanes"] = n
        self.poles()

    def poles(self):
        """Timber poles with their wires beside the roads that have no walls to tie to; lamps in the old lanes."""
        r, g = self.r, self.g
        n = 0
        if self.p["over"].get("wires", 0) < 3:
            return
        for s in g.streets:
            if s["w"] < 5 or s["kind"].split("_")[0] in ("motorway", "trunk", "pedestrian", "footway", "steps"):
                continue
            side = r.choice((-1, 1))
            last = None
            for x, z, inn, u, t, run in self.along(s, side, s["w"] / 2 + 0.35, 4.0):
                if last and math.hypot(x - last[0], z - last[1]) < 18:
                    continue
                if not g.within(x, z, 2) or not g.free(x, z, 0, 0.4, 0.4, HOUSE | OPEN | WAY | TAKEN):
                    continue
                self.put("pole_wires", x, z, turned(*u), bits=HOUSE | OPEN | WAY, take=False)
                g.disc(x, z, 0.3, TAKEN)
                n += 1
                if last and math.hypot(x - last[0], z - last[1]) < 34:
                    d = math.hypot(x - last[0], z - last[1])
                    ux, uz = (x - last[0]) / d, (z - last[1]) / d
                    # (Not through a house's corner.)
                    if all(not g.at(last[0] + ux * q, last[1] + uz * q) & HOUSE for q in range(1, int(d))):
                        for y, off in ((7.3, 0.0), (6.72, 0.0)):
                            self.out.setdefault("wires_22", []).append(((x + last[0]) / 2, y, (z + last[1]) / 2, math.degrees(math.atan2(-uz, ux)), (d / 22, 0.8, 6.0), WHITE))
                last = (x, z)
        self.count["poles"] = n

    # ---- What the level's AWowStreetLife is told

    def life(self):
        """Bulbs, fires, fountains and radios from what was placed; the roads round the ground cars pass on."""
        bulbs, vapour, fountains, radios = [], [], [], []
        for name, all_ in sorted(self.out.items()):
            k = self.kit[name]
            for x, y, z, yaw, scale, _ in all_:
                s, c = math.sin(math.radians(yaw)), math.cos(math.radians(yaw))
                turn = lambda p: (x + p[0] * scale[0] * c + p[2] * scale[2] * s, y + p[1] * scale[1], z - p[0] * scale[0] * s + p[2] * scale[2] * c)  # noqa: E731,B023
                for b in k["bulbs"]:
                    # (One in nine is badly wired.)
                    bulbs.append((*turn(b), *b[3:6], 0.85 if len(bulbs) % 9 == 4 else 0.0))
                for v in k["vapour"]:
                    vapour.append((*turn(v), v[3]))
                if name == "fountain":
                    fountains.append((x, y + 0.8, z))
                elif name in ("shop_cafe", "kiosk_0"):
                    radios.append(turn((0.6, 1.1, 2.2)))
        far = []
        for r in radios:
            if all(math.dist(r, q) > 26 for q in far):
                far.append(r)
        (x0, x1, z0, z1) = self.g.play
        roads = []
        for s in self.g.map["streets"]:
            kind = s["kind"].split("_")[0]
            if s["width"] < 7 or kind not in ("motorway", "trunk", "primary", "secondary", "tertiary"):
                continue
            line = [(p[0], p[1]) for p in s["pts"]]
            run = sum(math.dist(a, b) for a, b in zip(line, line[1:]))
            # Only roads outside the ground: nobody can stand in one and be driven through.
            out = [p for p in line if p[0] < x0 - 4 or p[0] > x1 + 4 or p[1] < z0 - 4 or p[1] > z1 + 4]
            near = min(max(x0 - p[0], p[0] - x1, z0 - p[1], p[1] - z1) for p in line)
            if len(out) == len(line) and run > 60 and near < 180:
                roads.append((run, line))
        roads.sort(key=lambda r: -r[0])
        return dict(bulbs=bulbs, vapour=vapour, fountains=fountains, radios=far, roads=[line for _, line in roads[:12]])


def kit_of(folder):
    with open(os.path.join(folder, "streets.json"), encoding="utf-8") as f:
        return {m["name"]: m for m in json.load(f)["meshes"]}


def make(name, repo):
    """The layout of a district, and what of the level's old props it takes the place of."""
    unreal_ = os.path.join(repo, "unreal")
    return Layout(name, os.path.join(unreal_, "Import", "Cities"), city_map.path_of(repo, name), kit_of(os.path.join(unreal_, "Import", "Streets")))
