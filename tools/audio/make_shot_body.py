#!/usr/bin/env python3
"""The weight under the player's own shots (our own work, no samples):

    python3 tools/audio/make_shot_body.py

shot_body_light, shot_body, shot_body_heavy: what the shooter feels more than hears, played with
every one of his own shots on top of the recording (RangeFx.gunshot, own): a low thump falling in
pitch (the blast in the chest), a short band of mid noise (the punch a phone's small speaker can
give: it plays little under 300 Hz), the action's metal clack a few hundredths of a second on,
all a little saturated. Light for a pistol or a submachine gun, the middle one for rifles,
heavy for a shotgun or a sniper rifle.

The owner (Dec 13, his phone): the fire button felt weak. The recordings alone are thin there: of
their first 0.2 s, under 7% of the energy is below 150 Hz (the sniper's 64%), and their loudness
over the first 0.15 s is about -21 dB against a peak of -1 dB.

44.1 kHz mono 16-bit WAV into assets/audio/weapons/. Needs numpy. Seeded: the same files every run.
"""
import wave
from pathlib import Path

import numpy as np

SR = 44100
ROOT = Path(__file__).resolve().parents[2]
WEAPONS = ROOT / "assets" / "audio" / "weapons"


def write(path, y, db=-1.0):
    y = y * (10 ** (db / 20) / max(np.abs(y).max(), 1e-9))
    pcm = (np.clip(y, -1.0, 1.0) * 32767).astype(np.int16)
    with wave.open(str(path), "wb") as w:
        w.setnchannels(1)
        w.setsampwidth(2)
        w.setframerate(SR)
        w.writeframes(pcm.tobytes())
    print(f"{path.relative_to(ROOT)}: {len(y) / SR:.2f} s")


def band(x, lo, hi):
    f = np.fft.rfftfreq(len(x), 1.0 / SR)
    g = 1.0 / (1.0 + (lo / np.maximum(f, 1.0)) ** 4) / (1.0 + (f / hi) ** 4)
    return np.fft.irfft(np.fft.rfft(x) * g, len(x))


def body(rng, top, bottom, fall, tau, punch, mid, click_at, click, mid_gain=1.2):
    n = int(SR * 0.3)
    t = np.arange(n) / SR
    # The thump: a tone falling from `top` to `bottom` Hz, `fall` s to settle, dying over `tau` s.
    freq = bottom + (top - bottom) * np.exp(-t / fall)
    phase = 2 * np.pi * np.cumsum(freq) / SR
    attack = 1.0 - np.exp(-t / 0.0008)
    thump = np.sin(phase) * np.exp(-t / tau) * attack
    # Its second harmonic, which a phone's speaker plays where it cannot the fundamental.
    thump += 0.6 * np.sin(2 * phase + 0.3) * np.exp(-t / (tau * 0.6)) * attack
    thump += 0.3 * np.sin(3 * phase + 0.7) * np.exp(-t / (tau * 0.4)) * attack
    # The punch: mid noise, very short.
    noise = band(rng.standard_normal(n), mid[0], mid[1])
    noise /= max(np.abs(noise).max(), 1e-9)
    hit = noise * np.exp(-t / punch) * attack
    # The action's clack: a bright tick a few hundredths on, and its small ring.
    tick = band(rng.standard_normal(n), 1800, 5200)
    tick /= max(np.abs(tick).max(), 1e-9)
    after = np.clip(t - click_at, 0.0, None)
    clack = tick * np.where(t >= click_at, np.exp(-after / 0.006), 0.0)
    clack += 0.5 * np.sin(2 * np.pi * 2900 * after) * np.where(t >= click_at, np.exp(-after / 0.02), 0.0)
    y = thump + mid_gain * hit + click * clack
    y = np.tanh(1.8 * y) / np.tanh(1.8)
    # (No click at the end.)
    y *= np.clip((t[-1] - t) / 0.03, 0.0, 1.0)
    return y


def main():
    rng = np.random.default_rng(1213)
    write(WEAPONS / "shot_body_light.wav", body(rng, 320, 115, 0.012, 0.04, 0.016, (300, 1600), 0.028, 0.22))
    write(WEAPONS / "shot_body.wav", body(rng, 240, 78, 0.016, 0.065, 0.024, (260, 1600), 0.034, 0.18, 1.5))
    write(WEAPONS / "shot_body_heavy.wav", body(rng, 190, 55, 0.022, 0.10, 0.032, (240, 1500), 0.045, 0.14, 1.8))


if __name__ == "__main__":
    main()
