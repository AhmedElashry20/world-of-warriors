"""What a shop's goods sound like when they are knocked down or shot: a brass pot rolling on stone, a plastic basin on its
rim, a crate of thin boards, a carton, a full sack, a roll of cloth. One blow each and what follows from it."""

import numpy as np

from book import once
from dsp import SR, add, among, band, curve, low, secs, struck
from street import sheet


def knocks(r, hard, first, fall):
    """When it comes down and how it comes to rest: (second, strength), each hop shorter and weaker."""
    out, t, gap, k = [], 0.012, first, 1.0
    for _ in range(hard):
        out.append((t, k))
        t += gap * r.uniform(0.85, 1.15)
        gap *= fall
        k *= r.uniform(0.45, 0.72)
    return out


@once(6, sr=32000, db=-14.0, folder="World")
def goods_brass(r, take):
    """A pot: its body rings long, its lid rattles after it, the last knocks run together as it rocks."""
    n = secs(r.uniform(0.9, 1.5))
    out = np.zeros(n)
    f0 = r.uniform(520, 980)
    body = [(f0, 0.75, 1.0), (f0 * 1.006, 0.8, 0.6)] + sheet(r, f0 * 1.62, 16, 0.6, 6.0)
    lid = sheet(r, r.uniform(1300, 2100), 12, 0.22, 5.0)
    for t, k in knocks(r, int(r.integers(4, 9)), r.uniform(0.16, 0.26), 0.72):
        add(out, secs(t), struck([(hz * r.uniform(0.995, 1.005), q, a * r.uniform(0.4, 1.0)) for hz, q, a in body], secs(0.8), 0.00022, r), k)
        add(out, secs(t + r.uniform(0.006, 0.03)), struck(lid, secs(0.25), 0.00015, r), k * 0.35)
        add(out, secs(t), low(r.standard_normal(secs(0.03)), 900) * np.exp(-np.linspace(0, 6, secs(0.03))), k * 0.5)
    return among(out, 0.12, 0.45, r)


@once(5, sr=32000, db=-17.0, folder="World")
def goods_plastic(r, take):
    """A basin or a bucket: hollow, dead after a tenth of a second, wobbling round on its rim."""
    n = secs(r.uniform(0.5, 0.9))
    out = np.zeros(n)
    f0 = r.uniform(210, 340)
    body = [(f0, 0.1, 1.0), (f0 * 1.9, 0.075, 0.8), (f0 * 2.9, 0.05, 0.6), (f0 * 4.6, 0.035, 0.45), (f0 * 7.3, 0.02, 0.3), (f0 * 11.0, 0.012, 0.2)]
    for t, k in knocks(r, int(r.integers(4, 8)), r.uniform(0.11, 0.18), 0.78):
        add(out, secs(t), struck([(hz * r.uniform(0.97, 1.03), q, a * r.uniform(0.5, 1.0)) for hz, q, a in body], secs(0.14), 0.0005, r), k)
        add(out, secs(t), band(r.standard_normal(secs(0.012)), 1500, 6000) * np.exp(-np.linspace(0, 7, secs(0.012))), k * 0.25)
    return among(out, 0.14, 0.4, r)


@once(5, sr=32000, db=-15.0, folder="World")
def goods_crate(r, take):
    """A crate of thin boards landing on a corner: a clatter of slats, not one note."""
    n = secs(r.uniform(0.45, 0.8))
    out = np.zeros(n)
    slats = [(r.uniform(260, 1500), r.uniform(0.03, 0.08), r.uniform(0.3, 1.0)) for _ in range(9)]
    for t, k in knocks(r, int(r.integers(3, 6)), r.uniform(0.10, 0.17), 0.7):
        for m in slats:
            add(out, secs(t + r.exponential(0.006)), struck([m, (m[0] * 2.7, m[1] * 0.5, m[2] * 0.5)], secs(0.1), 0.0004, r), k * r.uniform(0.3, 1.0))
        add(out, secs(t), struck([(r.uniform(85, 130), 0.09, 1.0)], secs(0.12), 0.002, r), k * 1.2)
    return among(out, 0.16, 0.4, r)


@once(4, sr=32000, db=-17.0, folder="World")
def goods_carton(r, take):
    """A full carton: a low thump and the scrape of its paper."""
    n = secs(0.5)
    out = np.zeros(n)
    for t, k in knocks(r, 2, r.uniform(0.13, 0.2), 0.6):
        add(out, secs(t), struck([(r.uniform(70, 105), 0.12, 1.0), (r.uniform(150, 210), 0.07, 0.6), (r.uniform(320, 460), 0.04, 0.35)], secs(0.16), 0.003, r), k)
        m = secs(0.12)
        add(out, secs(t), band(r.standard_normal(m), 500, 3800) * curve(m, [(0, 0.3), (0.08, 1), (0.4, 0.35), (1, 0)]) ** 1.5, k * 0.16)
    return among(out, 0.12, 0.35, r)


@once(4, sr=32000, db=-19.0, folder="World")
def goods_cloth(r, take):
    """A sack or a roll of cloth: only a soft weight, and what is in it settling."""
    n = secs(0.55)
    out = np.zeros(n)
    add(out, secs(0.012), struck([(r.uniform(55, 85), 0.1, 1.0), (r.uniform(120, 170), 0.05, 0.4)], secs(0.15), 0.006, r), 1.0)
    m = secs(0.42)
    add(out, secs(0.02), band(r.standard_normal(m), 900, 5200) * curve(m, [(0, 0.2), (0.06, 1), (0.25, 0.4), (1, 0)]) ** 2, 0.14)
    return among(out, 0.08, 0.3, r)


assert SR == 32000
