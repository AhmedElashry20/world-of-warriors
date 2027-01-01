"""A car burning: the low flutter of large flames, air drawn in under them, and what bursts and spits in them."""

import numpy as np

from book import loop
from dsp import SR, add, band, click, drift, low, secs, struck


@loop(2, 13, sr=32000, db=-20.0)
def car_fire(r, n, take):
    """Large flames flap some times a second, never evenly; over that the crackle of what burns, in bursts, and now and then a loud pop."""
    flap = 0.55 + 0.45 * drift(n, 7.5, r)
    gust = 0.62 + 0.38 * drift(n, 0.9, r)
    deep = low(r.standard_normal(n), 150, 2, True) * flap * gust
    body = band(r.standard_normal(n), 150, 900, 1, True) * (0.45 + 0.55 * drift(n, 11.0, r)) * gust
    air = band(r.standard_normal(n), 900, 6500, 1, True) * (0.55 + 0.45 * drift(n, 2.3, r)) * gust
    x = deep / deep.std() + 0.50 * body / body.std() + 0.16 * air / air.std()
    spits = np.zeros(n)
    t = 0.0
    while t < n / SR:
        # (A knot or a seam lets go: a handful close together, the first the hardest.)
        for k in range(int(r.integers(1, 9))):
            hard = r.random() ** 2.6 * 0.85 ** k
            at = secs(t + r.exponential(0.045) * k) % n
            add(spits, at, click(r, r.uniform(0.0004, 0.0022), r.uniform(900, 2600), r.uniform(5200, 12000)), 2.4 * hard, True)
        t += r.exponential(0.16)
    pops = np.zeros(n)
    t = r.uniform(0.2, 1.5)
    while t < n / SR:
        k = r.uniform(0.4, 1.0)
        at = secs(t) % n
        add(pops, at, click(r, 0.006, 180, 1400), 2.6 * k, True)
        add(pops, at, click(r, 0.0012, 1500, 9000), 2.2 * k, True)
        if r.random() < 0.45:      # (thin steel bends as it heats)
            f0 = r.uniform(420, 1300)
            add(pops, (at + secs(0.05)) % n, struck([(f0, 0.10, 1.0), (f0 * 2.31, 0.06, 0.6), (f0 * 3.87, 0.035, 0.4)], secs(0.3), 0.0006, r), 0.35 * k, True)
        t += r.uniform(0.9, 3.2)
    return x * 0.5 + spits * 1.5 + pops
