#!/usr/bin/env python3
"""Cuts what comes before a hit in the impact recordings, so a round is heard as it lands:

    python3 tools/audio/trim_lead.py

The metal impacts struck 18 to 42 ms into their files, two of the water ones 10 to 15 ms, and one
landing's thud 71 ms (its other takes 14 to 27): the file now starts LEAD ms before the first
sample within 12 dB of the peak, with a 1 ms fade in. Run again, it changes nothing. Needs numpy.
"""
import wave
from pathlib import Path

import numpy as np

AUDIO = Path(__file__).resolve().parents[2] / "assets" / "audio"
# File, and how much of what comes before the hit is kept (ms).
SOUNDS = {**{f"weapons/impact_metal_{i}": 2.0 for i in range(1, 6)}, "weapons/impact_water_2": 2.0,
          "weapons/impact_water_3": 2.0, "world/land_1": 20.0}


def main():
    for name, lead in SOUNDS.items():
        path = AUDIO / f"{name}.wav"
        with wave.open(str(path)) as w:
            p, x = w.getparams(), np.frombuffer(w.readframes(w.getnframes()), "<i2").astype(float)
        assert p.nchannels == 1 and p.sampwidth == 2, name
        hit = int(np.argmax(np.abs(x) > np.abs(x).max() * 10 ** (-12 / 20)))
        cut = hit - int(lead / 1000 * p.framerate)
        if cut < p.framerate // 1000:
            print(f"{name}: the hit is at {hit / p.framerate * 1000:.0f} ms, left as it is")
            continue
        x = x[cut:]
        k = p.framerate // 1000
        x[:k] *= np.linspace(0.0, 1.0, k)
        with wave.open(str(path), "wb") as w:
            w.setparams(p)
            w.writeframes(x.round().astype("<i2").tobytes())
        print(f"{name}: {cut / p.framerate * 1000:.0f} ms cut")


if __name__ == "__main__":
    main()
