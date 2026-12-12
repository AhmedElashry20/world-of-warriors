"""Prepare recorded gunshots from The Free Firearm Sound Library (CC0) for the game.

    python3 tools/audio/import_firearm_sounds.py "<path>/Prepared SFX Library" [name ...]

(With names, only those clips are written; the suppressed takes "<kind>_sup" are made from the
close takes.)

Each source file (96 kHz, 24-bit stereo) holds one shot with seconds of silence and echo around
it. For every entry in CLIPS this finds the shot's onset, keeps a short lead-in and the tail
(longer for the far take, which carries the echo), fades out, mixes to mono, resamples to 48 kHz
with a windowed-sinc low-pass, normalises to -1 dBFS and writes 16-bit WAV into
assets/audio/weapons/. It also checks that the kept part holds exactly one shot. In-game names
are our own; the real firearm names stay in the credits only (no brand names in the game).
Needs numpy.
"""
import sys
import wave
from pathlib import Path

import numpy as np

ROOT = Path(__file__).resolve().parents[2]
OUT = ROOT / "assets" / "audio" / "weapons"
SR = 48000
# our name: (library folder, file, seconds kept after the onset)
CLIPS = {
    "rifle_close": ("AR-15", "D_32P.wav", 1.6),
    "rifle_far": ("AR-15", "D_24P.wav", 2.5),
    "pistol_close": ("Walther PPQ", "X_39P.wav", 1.4),
    "pistol_far": ("Walther PPQ", "X_31P.wav", 2.3),
    # 2026-10-29: a sound of its own for each kind of weapon (pump shotgun, 9 mm sub-machine gun,
    # .30-06 bolt-action rifle, 7.62x39 semi-automatic carbine for the marksman rifle).
    "shotgun_close": ("Nova", "O_21P.wav", 1.8),
    "shotgun_far": ("Nova", "O_17P.wav", 2.6),
    "smg_close": ("Carl Gustav M45", "G_31P.wav", 1.2),
    "smg_far": ("Carl Gustav M45", "G_20P.wav", 2.2),
    "sniper_close": ("Tikka", "W_29P.wav", 2.2),
    "sniper_far": ("Tikka", "W_24P.wav", 3.0),
    "dmr_close": ("SKS", "U_14P.wav", 1.7),
    "dmr_far": ("SKS", "U_19P.wav", 2.6),
    # 2026-12-12: a recording per family of model, so the guns in the hands no longer share one
    # voice per category: the AK-pattern rifles their own 7.62x39 rifle, the machine pistols a
    # 7.62x25 sub-machine gun (faster, drier), the big-bore pistol a .45, the light machine gun the
    # 7.62x39 rifle played lower and heavier (LOW below), the marksman rifles with the long-action
    # model a full-power 7.62x54 bolt rifle.
    "ak_close": ("AK-47", "C_28P.wav", 1.6),
    "ak_far": ("AK-47", "C_31P.wav", 2.5),
    "mp_close": ("PPSh", "P_30P.wav", 1.2),
    "mp_far": ("PPSh", "P_16P.wav", 2.2),
    "pistol45_close": ("1911", "A_42P.wav", 1.4),
    "pistol45_far": ("1911", "A_34P.wav", 2.3),
    "lmg_close": ("AK-47", "C_28P.wav", 1.8),
    "lmg_far": ("AK-47", "C_31P.wav", 2.7),
    "battle_close": ("Mosin Nagant", "M_21P.wav", 1.9),
    "battle_far": ("Mosin Nagant", "M_26P.wav", 2.8),
    "revolver_close": ("Smith & Wesson 642", "V_27P.wav", 1.5),
    "revolver_far": ("Smith & Wesson 642", "V_22P.wav", 2.4),
}
# Clips played lower (a heavier gun on the same cartridge family): our name -> speed (< 1 lower).
LOW = {"lmg_close": 0.9, "lmg_far": 0.9}
# Suppressed takes (Attachments.SUPPRESSOR), made from each kind's close take: what is left of a
# shot through a can is the low thump of the gas and the action's clack, about 20 dB under the
# open shot, with a short tail (the supersonic crack of the bullet is a separate sound, "crack_*",
# heard by whoever it passes). our name -> the close take it is made from.
SUPPRESSED = {k + "_sup": k + "_close" for k in
              ["rifle", "pistol", "shotgun", "smg", "sniper", "dmr", "ak", "mp", "pistol45", "revolver", "lmg", "battle"]}
SUP_KEEP = 0.7
LEAD = 0.004


def read_wav(path):
    with wave.open(str(path), "rb") as w:
        ch, width, rate, n = w.getnchannels(), w.getsampwidth(), w.getframerate(), w.getnframes()
        raw = w.readframes(n)
    if width == 3:
        b = np.frombuffer(raw, dtype=np.uint8).reshape(-1, 3)
        x = (b[:, 0].astype(np.int32) | (b[:, 1].astype(np.int32) << 8) | (b[:, 2].astype(np.int32) << 16))
        x = np.where(x >= 1 << 23, x - (1 << 24), x).astype(np.float64) / float(1 << 23)
    elif width == 2:
        x = np.frombuffer(raw, dtype="<i2").astype(np.float64) / 32768.0
    else:
        raise SystemExit(f"{path}: {width * 8}-bit not handled")
    return x.reshape(-1, ch).mean(axis=1), rate


def lowpass(x, rate, cutoff, taps=127):
    n = np.arange(taps) - (taps - 1) / 2
    h = np.sinc(2 * cutoff / rate * n) * np.hamming(taps)
    return np.convolve(x, h / h.sum(), mode="same")


def resample(x, rate):
    if rate == SR:
        return x
    if rate % SR:
        raise SystemExit(f"{rate} Hz is not a multiple of {SR}")
    return lowpass(x, rate, SR * 0.45)[:: rate // SR]


def shots_in(x):
    """Separate loud transients at least 80 ms apart (a single shot gives 1)."""
    env = np.abs(x)
    gap = int(0.08 * SR)
    hits = np.flatnonzero(env > 0.5 * env.max())
    count, last = 0, -gap
    for i in hits:
        if i - last >= gap:
            count += 1
        last = i
    return count


def slower(x, speed):
    """`x` played at `speed` (< 1: lower and longer), by linear interpolation (the clip is already
    band-limited under 0.45 of the rate, so slowing it adds no alias)."""
    n = int(len(x) / speed)
    return np.interp(np.arange(n) * speed, np.arange(len(x)), x)


def highpass(x, rate, cutoff):
    return x - lowpass(x, rate, cutoff, taps=255)


def suppressed(y):
    """A suppressed shot from an open close take `y` (48 kHz mono, onset at LEAD)."""
    body = lowpass(lowpass(y, SR, 900.0, taps=511), SR, 1400.0, taps=255)
    tick = highpass(y, SR, 2500.0)
    n = len(body)
    t = np.arange(n) / SR
    # The thump decays fast (the can soaks up the tail); the action's tick only for its first
    # few milliseconds.
    env = np.exp(-np.maximum(t - 0.01, 0.0) / 0.09)
    tick_env = np.clip(1.0 - (t - 0.004) / 0.012, 0.0, 1.0)
    out = body * env + 0.18 * tick * tick_env
    out = out[: int(SUP_KEEP * SR)]
    fade = int(len(out) * 0.4)
    out[-fade:] *= np.linspace(1.0, 0.0, fade) ** 2
    # About 20 dB under an open shot's peak once played (normalised lower here; the game plays it
    # at its own level too).
    return out * (10 ** (-8 / 20) / np.abs(out).max())


def write(name, y):
    with wave.open(str(OUT / f"{name}.wav"), "wb") as w:
        w.setnchannels(1)
        w.setsampwidth(2)
        w.setframerate(SR)
        w.writeframes((np.clip(y, -1.0, 1.0) * 32767).astype("<i2").tobytes())


def main():
    lib = Path(sys.argv[1])
    only = set(sys.argv[2:])
    OUT.mkdir(parents=True, exist_ok=True)
    closes = {}
    for name, (folder, file, keep) in CLIPS.items():
        if only and name not in only and name not in SUPPRESSED.values():
            continue
        x, rate = read_wav(lib / folder / file)
        x = resample(x, rate)
        if name in LOW:
            x = slower(x, LOW[name])
        onset = int(np.flatnonzero(np.abs(x) > 0.05 * np.abs(x).max())[0])
        start = max(onset - int(LEAD * SR), 0)
        y = x[start:start + int(keep * SR)].copy()
        fade = int(len(y) * 0.35)
        y[-fade:] *= np.linspace(1.0, 0.0, fade) ** 2
        y *= 10 ** (-1 / 20) / np.abs(y).max()
        closes[name] = y
        if only and name not in only:
            continue
        write(name, y)
        print(f"{name}: {len(y) / SR:.2f} s from {folder}/{file}, shots in clip: {shots_in(y)}")
    for name, src in SUPPRESSED.items():
        if only and name not in only:
            continue
        y = suppressed(closes[src])
        write(name, y)
        print(f"{name}: {len(y) / SR:.2f} s, suppressed from {src}, shots in clip: {shots_in(y)}")


if __name__ == "__main__":
    main()
