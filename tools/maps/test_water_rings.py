"""Tests of the water rings in import_city.py:  python3 -m pytest tools/maps/test_water_rings.py -q
(or python3 tools/maps/test_water_rings.py)"""

from __future__ import annotations

import pathlib
import sys

sys.path.insert(0, str(pathlib.Path(__file__).resolve().parent))

import import_city as ic  # noqa: E402

HALF = [100.0, 100.0]


def test_split_outer_ring_joins_in_order():
    # One closed outline cut into three ways, two of them stored backwards, in no order.
    a = [[0, 0], [10, 0], [10, 10]]
    b = [[10, 10], [0, 10]]
    c = [[0, 0], [0, 10]]            # runs from the start of a to the end of b
    rings = ic.join_rings([b[::-1], c, a])
    assert len(rings) == 1
    r = rings[0]
    assert r[0] == r[-1] and len(r) == 5
    assert ic.area(ic.open_ring(r)) == 100.0
    # And no two consecutive points further apart than one side (nothing joined across the gap).
    assert max(ic.math.dist(p, q) for p, q in zip(r, r[1:])) <= 10.0


def test_a_sound_closing_is_kept():
    ring = [[-50, -50], [50, -50], [50, 50], [-50, 50]]
    assert ic.bad_closing(ring, HALF) == ""
    assert ic.finish_water(ring, HALF, [], []) is ring


def test_a_river_cut_at_the_margin_is_kept():
    # Two banks 60 m apart, running out of the box at both ends; the closing line is the cut, outside it.
    ring = [[-90, 130], [-90, -130], [-120, -130], [-120, 130]]
    assert ic.bad_closing(ring, HALF) == ""


def test_coastline_closed_along_the_edge_not_across_the_land():
    # A bank that runs in from the west edge, along z = 0 and out of the north-east: water on the north.
    chain = [[-300, 0], [-60, 0], [60, 20], [300, 400]]
    assert ic.bad_closing(chain, HALF) != ""          # the straight closing line cuts the land
    houses = [{"poly": [[x, 60], [x + 8, 60], [x + 8, 68], [x, 68]]} for x in range(-80, 80, 20)]  # all south
    ring, why = ic.repair_bank(chain, HALF, houses, [])
    assert why == "" and ring
    # Every point is inside the box, the ends are on its edge, and the closing line runs along the edge.
    assert all(abs(q[0]) <= 100.001 and abs(q[1]) <= 100.001 for q in ring)
    on_edge = lambda q: abs(abs(q[0]) - 100) < 0.01 or abs(abs(q[1]) - 100) < 0.01
    assert on_edge(ring[0]) and on_edge(ring[-1])
    assert all(on_edge(q) for q in ring[len(ring) - 3:])   # the corners walked round
    # The water is the north (small z), the houses' side is dry.
    assert ic.point_in([0, -50], ring) and not ic.point_in([0, 64], ring)
    # And the same bank with the town on the other side gives the other side.
    houses_n = [{"poly": [[x, -60], [x + 8, -60], [x + 8, -52], [x, -52]]} for x in range(-80, 80, 20)]
    ring2, why2 = ic.repair_bank(chain, HALF, houses_n, [])
    assert ic.point_in([0, 64], ring2) and not ic.point_in([0, -50], ring2)


def test_a_repaired_ring_passes_the_games_check():
    chain = [[-300, 0], [-60, 0], [60, 20], [300, 400]]
    ring, _ = ic.repair_bank(chain, HALF, [], [])
    assert ic.bad_closing(ring, HALF) == ""


def test_a_bank_that_never_enters_the_box_is_dropped_with_a_reason(capsys=None):
    chain = [[500, 500], [900, 500], [1000, 900]]
    assert ic.finish_water(chain, HALF, [], [], "far creek") is None
    ring, why = ic.repair_bank(chain, HALF, [], [])
    assert ring is None and "does not enter" in why


def test_an_unclear_side_is_dropped():
    chain = [[-300, 0], [300, 0]]
    town = [{"poly": [[x, y], [x + 4, y], [x + 4, y + 4], [x, y + 4]]} for x in range(-80, 80, 20) for y in (-60, 60)]
    ring, why = ic.repair_bank(chain, HALF, town, [])
    assert ring is None and "unclear" in why


def test_a_ring_with_a_closing_line_through_the_box_is_bad():
    # Short enough relative to its extent, but the chord crosses the box.
    ring = [[-500, -500], [500, -500], [500, -480], [-500, 500]]
    assert "through the box" in ic.bad_closing(ring, HALF) or "closing line" in ic.bad_closing(ring, HALF)


if __name__ == "__main__":
    for name, fn in list(globals().items()):
        if name.startswith("test_"):
            fn()
            print("ok", name)
