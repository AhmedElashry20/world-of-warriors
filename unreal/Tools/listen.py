"""Measures and pictures what Tools/listen.sh wrote to Saved/Listen: what a player would have heard.

    python3 Tools/listen.py                      the numbers of all of them
    python3 Tools/listen.py Cairo --pictures DIR   those beginning so, and sheets of their pictures

- each stop: its loudness (LUFS), its loudest 0.4 s, its peak (dB), a standing offset, the balance of its two
  sides, and what share of its loudness lies under 200 Hz and over 2 kHz;
- "shots": how long each shot rings on (seconds until 30 and 45 dB under its loudest), and the fight's peak: nothing may
  reach full scale;
- "hush": the loudness second by second.
Needs numpy; pictures need matplotlib."""

import argparse
import glob
import os
import sys
import wave

import numpy as np

HERE = os.path.dirname(os.path.abspath(__file__))
sys.path.insert(0, os.path.join(HERE, "sound"))
from dsp import k_weight, loudest, lufs  # noqa: E402
from measure import sheet, spectrum  # noqa: E402

SHOTS = [("own", 1.5), ("40 m", 4.5), ("sniper 150 m", 7.5), ("60 m, by the ear", 10.5), ("own, a can", 12.0), ("grenade 30 m", 14.5)]


def read(path):
    with wave.open(path, "rb") as w:
        x = np.frombuffer(w.readframes(w.getnframes()), dtype="<i2").astype(np.float64) / 32768.0
        return x.reshape(-1, w.getnchannels()).T, w.getframerate()


def seconds(m, sr, step=1.0):
    y = k_weight(m, sr)
    n = int(sr * step)
    y = y[:len(y) // n * n].reshape(-1, n)
    return -0.691 + 10 * np.log10((y ** 2).mean(axis=1) * 2 + 1e-12)


def shares(m, sr):
    s = spectrum(k_weight(m, sr), sr, 4096) ** 2
    f = np.arange(s.shape[0]) * sr / 4096
    p = s.sum(axis=1)
    return p[f < 200].sum() / p.sum(), p[f > 2000].sum() / p.sum()


def rings(m, sr, at, until):
    """The loudest moment after `at`, and the seconds until it has fallen 30 and 45 dB (levels over 25 ms)."""
    a, b = int(at * sr), int(min(until * sr, len(m)))
    n = int(sr * 0.025)
    e = m[a:b]
    e = 10 * np.log10((e[:len(e) // n * n].reshape(-1, n) ** 2).mean(axis=1) + 1e-12)
    k = int(e.argmax())
    out = [e[k]]
    for down in (30, 45):
        over = np.nonzero(e[k:] > e[k] - down)[0]
        out.append((over[-1] + 1) * 0.025)
    return out


def main():
    p = argparse.ArgumentParser()
    p.add_argument("start", nargs="*", default=[""])
    p.add_argument("--pictures")
    a = p.parse_args()
    folder = os.path.join(HERE, "..", "Saved", "Listen")
    paths = sorted(f for s in a.start for f in glob.glob(os.path.join(folder, s + "*.wav")))
    drawn = {}
    faults = 0
    for path in paths:
        name = os.path.splitext(os.path.basename(path))[0]
        x, sr = read(path)
        m = x.mean(axis=0)
        peak = 20 * np.log10(np.abs(x).max() + 1e-9)
        offset = np.abs(x.mean(axis=1)).max()
        low, high = shares(m, sr)
        side = 10 * np.log10((x[0] ** 2).mean() + 1e-12) - 10 * np.log10((x[1] ** 2).mean() + 1e-12) if len(x) > 1 else 0.0
        wrong = [w for w, bad in (("full scale", peak > -0.2), ("offset", offset > 0.003), ("silent", peak < -70)) if bad]
        faults += len(wrong)
        print("%-26s %5.1f s  %6.1f LUFS  loudest %6.1f  peak %6.1f  offset %.4f  left-right %+5.1f  under 200 Hz %3.0f %%  over 2 kHz %3.0f %%%s" % (
            name, len(m) / sr, lufs(x, sr), loudest(m, sr), peak, offset, side, low * 100, high * 100, "  <- " + ", ".join(wrong) if wrong else ""))
        if "_shots_" in name:
            for i, (what, at) in enumerate(SHOTS):
                until = SHOTS[i + 1][1] if i + 1 < len(SHOTS) else 1e9
                at0, until0 = at - 1.05, until - 1.05
                top, thirty, more = rings(m, sr, at0, until0)
                print("      %-18s %6.1f dB, 30 dB down after %.2f s, 45 after %.2f s" % (what, top, thirty, more))
        if name.endswith("_hush"):
            print("      second by second: " + " ".join("%.0f" % v for v in seconds(m, sr)))
        drawn.setdefault(name.split("_")[0], []).append((name, m, sr))
    print("%d recordings, %d faults" % (len(paths), faults))
    if a.pictures:
        for city, each in drawn.items():
            sheet(os.path.join(a.pictures, "listen_%s.png" % city), each, across=3)
    return 1 if faults else 0


if __name__ == "__main__":
    sys.exit(main())
