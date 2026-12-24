#!/usr/bin/env python3
"""Measures how loud every one-shot sound is heard and writes the trims that level them:

    python3 tools/audio/level_sounds.py            (writes data/audio/trims.json, prints the table)
    python3 tools/audio/level_sounds.py --check    (prints only)

Loudness here is the loudest 100 ms of the file after the K weighting of ITU-R BS.1770 (the ear's:
the low end counts less, the top a little more), in dB. Two rules, nothing else is touched:

- Banks (a sound with several takes, played at random: steps, landings, impacts, cases): every
  take is brought to its bank's median, so one step in four does not jump out.
- Gunshots: each family to its place in SHOTS (a sniper over a rifle over a pistol). The files are
  all cut to the same peak, which left the rifle 3 dB under the lighter AK-pattern's recording.

A trim is at most MAX_DB either way. The files themselves are not changed. Needs numpy and ffmpeg.
"""
import json
import re
import subprocess
import sys
from pathlib import Path

import numpy as np

ROOT = Path(__file__).resolve().parents[2]
AUDIO = ROOT / "assets" / "audio"
OUT = ROOT / "data" / "audio" / "trims.json"
SR = 48000
MAX_DB = 6.0
# Each family's place over or under the rifle's (dB): close takes, and far and suppressed ones alike.
SHOTS = {"rifle": 0.0, "ak": 0.5, "battle": 1.5, "dmr": 1.5, "lmg": 1.0, "sniper": 3.0, "shotgun": 2.0,
         "smg": -2.0, "mp": -2.0, "pistol": -2.5, "pistol45": -1.5, "revolver": 0.0}


def read(path):
    raw = subprocess.run(["ffmpeg", "-nostdin", "-loglevel", "error", "-i", str(path), "-ac", "1", "-ar", str(SR),
                          "-f", "f32le", "-"], capture_output=True, check=True).stdout
    return np.frombuffer(raw, "<f4").astype(float)


def k_weight(x):
    n = len(x) + SR // 5
    f = np.fft.rfftfreq(n, 1.0 / SR)
    z = np.exp(2j * np.pi * f / SR)
    # BS.1770-4's two stages at 48 kHz: the head's high shelf, then the high-pass.
    shelf = (1.53512485958697 - 2.69169618940638 / z + 1.19839281085285 / z ** 2) / (1 - 1.69065929318241 / z + 0.73248077421585 / z ** 2)
    high = (1 - 2 / z + 1 / z ** 2) / (1 - 1.99004745483398 / z + 0.99007225036621 / z ** 2)
    return np.fft.irfft(np.fft.rfft(x, n) * shelf * high, n)


def loudness(path):
    y = np.concatenate([[0.0], np.cumsum(k_weight(read(path)) ** 2)])
    w = SR // 10
    return 10.0 * np.log10(max((y[w:] - y[:-w]).max() / w, 1e-9))


def main():
    loud = {}
    for path in sorted([*AUDIO.glob("weapons/*.wav"), *AUDIO.glob("world/*.wav"), *AUDIO.glob("footsteps/*.ogg")]):
        loud[path.stem] = loudness(path)
    trims = {}
    for take in ("close", "far", "sup"):
        # (The families' median, less where they belong, is where the rifle goes.)
        base = float(np.median([loud[f"{k}_{take}"] - at for k, at in SHOTS.items()]))
        for k, at in SHOTS.items():
            trims[f"{k}_{take}"] = base + at - loud[f"{k}_{take}"]
    banks = {}
    for name in loud:
        m = re.fullmatch(r"(.+)_\d+", name)
        if m:
            banks.setdefault(m[1], []).append(name)
    for names in banks.values():
        mid = float(np.median([loud[n] for n in names]))
        for n in names:
            trims[n] = mid - loud[n]
    trims = {n: round(float(np.clip(d, -MAX_DB, MAX_DB)), 1) for n, d in sorted(trims.items())}
    trims = {n: d for n, d in trims.items() if abs(d) >= 0.3}
    for name, db in loud.items():
        print(f"{name:26s} {db:6.1f} dB  trim {trims.get(name, 0.0):+5.1f}")
    for bank, names in banks.items():
        print(f"bank {bank:20s} median {np.median([loud[n] for n in names]):6.1f} dB  spread {max(loud[n] for n in names) - min(loud[n] for n in names):4.1f}")
    if "--check" not in sys.argv:
        OUT.write_text(json.dumps({"_note": "Written by tools/audio/level_sounds.py: dB added to a sound to level it (AudioMix.trim).", "trims": trims}, indent="\t") + "\n", encoding="utf-8")


if __name__ == "__main__":
    main()
