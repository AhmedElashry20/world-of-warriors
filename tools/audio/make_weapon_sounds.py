"""Synthesise the range weapon sounds (all our own work, no third-party audio).

    python3 tools/audio/make_weapon_sounds.py assets/audio/weapons

Needs numpy. Writes 48 kHz mono 16-bit WAV files. Layered like a recorded rifle shot: a sharp
transient, a filtered noise blast, a low pressure thump, the bolt's mechanical clatter, two early
reflections and an outdoor tail. Re-run after changing a recipe; the seeds keep output stable.
"""
import sys
import wave
from pathlib import Path

import numpy as np

SR = 48000


def env(t, attack, tau):
    a = np.clip(t / max(attack, 1e-6), 0.0, 1.0)
    return a * np.exp(-np.maximum(t - attack, 0.0) / tau)


def one_pole_lp(x, cutoff):
    a = np.exp(-2.0 * np.pi * cutoff / SR)
    y = np.empty_like(x)
    acc = 0.0
    for i, v in enumerate(x):
        acc = (1.0 - a) * v + a * acc
        y[i] = acc
    return y


def lp(x, cutoff, order=2):
    for _ in range(order):
        x = one_pole_lp(x, cutoff)
    return x


def hp(x, cutoff):
    return x - lp(x, cutoff, 1)


def bp(x, lo, hi):
    return lp(hp(x, lo), hi, 2)


def delay(x, seconds, gain):
    n = int(seconds * SR)
    y = np.zeros_like(x)
    y[n:] = x[: len(x) - n] * gain
    return y


def ring(t, start, freqs, tau, amp):
    out = np.zeros_like(t)
    tt = t - start
    m = tt >= 0
    for f in freqs:
        out[m] += np.sin(2 * np.pi * f * tt[m]) * np.exp(-tt[m] / tau)
    return out * amp / len(freqs)


def finish(x, drive=2.0, peak=0.89):
    x = np.tanh(x * drive) / np.tanh(drive)
    return x / (np.max(np.abs(x)) + 1e-9) * peak


def rifle_shot(seed):
    rng = np.random.default_rng(seed)
    dur = 1.5
    t = np.arange(int(dur * SR)) / SR
    noise = rng.standard_normal(len(t))
    k = 1.0 + rng.uniform(-0.05, 0.05)
    transient = hp(noise, 1500) * env(t, 0.0001, 0.0007) * 1.4
    blast = lp(noise, 4200 * k) * env(t, 0.0003, 0.012) * 1.1
    boom = bp(rng.standard_normal(len(t)), 250, 700) * env(t, 0.001, 0.035) * 1.6
    f = 45 + (140 * k - 45) * np.exp(-t / 0.03)
    thump = np.sin(2 * np.pi * np.cumsum(f) / SR) * env(t, 0.0008, 0.045) * 0.9
    mech = ring(t, 0.014, [1900 * k, 3100, 4700 * k], 0.007, 0.25) + ring(t, 0.046, [2300, 3900 * k], 0.006, 0.15)
    dry = transient + blast + boom + thump
    early = delay(lp(dry, 2500), 0.085 + rng.uniform(0, 0.02), 0.12) + delay(lp(dry, 1500), 0.16 + rng.uniform(0, 0.03), 0.07)
    tail = lp(rng.standard_normal(len(t)), 700) * env(t, 0.03, 0.4) * 0.18
    return finish(dry + mech + early + tail, drive=1.4)


def click(seed, freqs, tau, noise_amt=0.3, dur=0.12):
    rng = np.random.default_rng(seed)
    t = np.arange(int(dur * SR)) / SR
    x = ring(t, 0.0, freqs, tau, 1.0) + hp(rng.standard_normal(len(t)), 2000) * env(t, 0.0001, tau * 0.4) * noise_amt
    return finish(x, 1.5, 0.7)


def mag_out(seed):
    rng = np.random.default_rng(seed)
    t = np.arange(int(0.35 * SR)) / SR
    x = ring(t, 0.0, [2600, 4100], 0.006, 1.0)
    slide = bp(rng.standard_normal(len(t)), 800, 3000) * (env(t - 0.02, 0.02, 0.05) * (t > 0.02))
    x += slide * 0.5 + ring(t, 0.12, [900, 1500], 0.02, 0.4)
    return finish(x, 1.5, 0.6)


def mag_in(seed):
    rng = np.random.default_rng(seed)
    t = np.arange(int(0.3 * SR)) / SR
    slide = bp(rng.standard_normal(len(t)), 600, 2500) * env(t, 0.01, 0.03) * 0.5
    thunk = np.sin(2 * np.pi * 170 * t) * env(t - 0.06, 0.001, 0.04) * (t > 0.06)
    latch = ring(t, 0.065, [2900, 4400, 6100], 0.008, 1.0)
    return finish(slide + thunk * 1.2 + latch, 1.6, 0.7)


def bolt(seed):
    rng = np.random.default_rng(seed)
    t = np.arange(int(0.4 * SR)) / SR
    back = ring(t, 0.0, [1700, 2600, 3800], 0.01, 1.0) + bp(rng.standard_normal(len(t)), 900, 4000) * env(t, 0.005, 0.04) * 0.4
    fwd = ring(t, 0.16, [1500, 2400, 3500, 5200], 0.012, 1.3) + np.sin(2 * np.pi * 140 * t) * env(t - 0.16, 0.001, 0.03) * (t > 0.16)
    return finish(back + fwd, 1.8, 0.75)


def hit_marker(head):
    t = np.arange(int((0.16 if head else 0.06) * SR)) / SR
    if head:
        x = ring(t, 0.0, [3200, 4810, 6400], 0.05, 1.0) + ring(t, 0.0, [1600], 0.02, 0.4)
    else:
        x = ring(t, 0.0, [1250, 2500], 0.012, 1.0) + np.sign(np.sin(2 * np.pi * 900 * t)) * env(t, 0.0002, 0.006) * 0.3
    return finish(x, 1.3, 0.6)


def kill_confirm():
    t = np.arange(int(0.3 * SR)) / SR
    x = ring(t, 0.0, [1400, 2800], 0.03, 1.0) + ring(t, 0.07, [2100, 4200], 0.05, 1.0)
    return finish(x, 1.2, 0.6)


def impact(seed, hard):
    rng = np.random.default_rng(seed)
    t = np.arange(int(0.25 * SR)) / SR
    n = rng.standard_normal(len(t))
    if hard:
        x = hp(n, 1800) * env(t, 0.0001, 0.006) + ring(t, 0.0, [3700, 5300], 0.02, 0.25) + lp(n, 900) * env(t, 0.001, 0.03) * 0.6
    else:
        x = lp(n, 1400) * env(t, 0.0005, 0.025) * 1.2 + lp(n, 300) * env(t, 0.002, 0.05) * 0.8
    return finish(x, 1.6, 0.7)


def flesh(seed):
    rng = np.random.default_rng(seed)
    t = np.arange(int(0.2 * SR)) / SR
    x = lp(rng.standard_normal(len(t)), 900) * env(t, 0.0005, 0.02) + np.sin(2 * np.pi * 110 * t) * env(t, 0.001, 0.03) * 0.7
    return finish(x, 1.8, 0.7)


def crack(seed):
    """A bullet passing close: the sonic snap (a very short N-wave) and a short falling whiz."""
    rng = np.random.default_rng(seed)
    t = np.arange(int(0.22 * SR)) / SR
    n_len = int(0.0005 * SR)
    snap = np.zeros(len(t))
    snap[:n_len] = np.linspace(1.0, -1.0, n_len)
    snap = hp(snap, 900) * 1.6
    whiz = bp(rng.standard_normal(len(t)), 1800, 6500) * env(t, 0.004, 0.05)
    # The whiz drops in pitch as the bullet goes away.
    whiz *= 0.6 + 0.4 * np.sin(2 * np.pi * (900 - 2500 * t) * t)
    return finish(snap + whiz * 0.5, 1.4, 0.8)


def footstep(seed, hard):
    """One step: soft crunch on sand, a sharper scuff and thud on stone."""
    rng = np.random.default_rng(seed)
    t = np.arange(int(0.16 * SR)) / SR
    n = rng.standard_normal(len(t))
    if hard:
        x = bp(n, 1200, 4500) * env(t, 0.001, 0.012) + np.sin(2 * np.pi * 85 * t) * env(t, 0.002, 0.025) * 0.6
    else:
        grains = lp(n, 2200) * (rng.random(len(t)) < 0.35)
        x = lp(n, 700) * env(t, 0.004, 0.035) + grains * env(t, 0.01, 0.05) * 0.5
    return finish(x, 1.5, 0.6)


def write(path, x):
    data = (np.clip(x, -1, 1) * 32767).astype("<i2")
    with wave.open(str(path), "wb") as w:
        w.setnchannels(1)
        w.setsampwidth(2)
        w.setframerate(SR)
        w.writeframes(data.tobytes())


def main():
    out = Path(sys.argv[1] if len(sys.argv) > 1 else "assets/audio/weapons")
    out.mkdir(parents=True, exist_ok=True)
    for i in range(4):
        write(out / f"rifle_shot_{i + 1}.wav", rifle_shot(100 + i))
    write(out / "dry_fire.wav", click(7, [2500, 5100], 0.004, 0.4, 0.08))
    write(out / "mag_out.wav", mag_out(11))
    write(out / "mag_in.wav", mag_in(12))
    write(out / "bolt.wav", bolt(13))
    write(out / "hit_body.wav", hit_marker(False))
    write(out / "hit_head.wav", hit_marker(True))
    write(out / "kill.wav", kill_confirm())
    for i in range(2):
        write(out / f"impact_sand_{i + 1}.wav", impact(30 + i, False))
        write(out / f"impact_concrete_{i + 1}.wav", impact(40 + i, True))
        write(out / f"impact_flesh_{i + 1}.wav", flesh(50 + i))
    for i in range(3):
        write(out / f"crack_{i + 1}.wav", crack(60 + i))
        write(out / f"step_sand_{i + 1}.wav", footstep(70 + i, False))
        write(out / f"step_stone_{i + 1}.wav", footstep(80 + i, True))
    print("wrote", len(list(out.glob("*.wav"))), "files to", out)


if __name__ == "__main__":
    main()
