"""Prepare CC0 foley from OpenGameArt (and a few sounds made here) for the game's sky, jumps and
footsteps. Presentation only.

    python3 tools/audio/import_cc0_foley.py <downloads> [steps|jumps|sky|impacts|wood ...]

<downloads> holds the packs as fetched from opengameart.org, each in its own folder (credits in
CREDITS.md, "Engine, fonts and sounds"):
  fantozzi/   "Fantozzi's Footsteps (Grass/Sand & Stone)", Fantozzi, CC0 (Fantozzi-footsteps.7z, unpacked)
  metalsteps/ "Metal footsteps on concrete", CC0 (metal_steps_48k24b.7z, unpacked)
  water/      "40 CC0 water / splash / slime SFX", rubberduck, CC0 (water-splash-slime-sfx.zip, unpacked)
  jumpland/   "Jump Landing Sound", qubodup, CC0 (jumpland.wav)
  jump3/      "Jump Landing", CC0 (Jump 1..3.wav)
  windloop/   "wind whoosh loop", SketchMan3, CC0 (wind woosh loop.ogg)
  whoosh/     "Air whoosh", pyranostudios, CC0 (whoosh2_0.wav)
  rustle/     "Fabric Rustling", Iochi Glaucus, CC0 (rustling.ogg)
  woodmetal/  "100 CC0 metal and wood SFX", rubberduck, CC0 (100-CC0-wood-metal-SFX.zip, unpacked)

Each clip is mixed to mono, its silence trimmed, faded, normalised and written as 16-bit 44.1 kHz:
footsteps as Ogg Vorbis into assets/audio/footsteps/ (the game decodes short Oggs once), one-shots
and loops as WAV into assets/audio/world/. Made here from noise (no recording): the canopy's flutter
and the transport plane's drone; and the ricochets' whine (into assets/audio/weapons/, with the
rounds into water). Needs numpy and soundfile.
"""
import sys
from pathlib import Path

import numpy as np
import soundfile as sf

ROOT = Path(__file__).resolve().parents[2]
STEPS = ROOT / "assets" / "audio" / "footsteps"
WORLD = ROOT / "assets" / "audio" / "world"
WEAPONS = ROOT / "assets" / "audio" / "weapons"
SR = 44100
RNG = np.random.default_rng(20261212)


def load(path):
    x, rate = sf.read(str(path), always_2d=True)
    x = x.mean(axis=1)
    if rate != SR:
        n = int(len(x) * SR / rate)
        x = np.interp(np.arange(n) * rate / SR, np.arange(len(x)), x)
    return x


def lowpass(x, cutoff, taps=255):
    n = np.arange(taps) - (taps - 1) / 2
    h = np.sinc(2 * cutoff / SR * n) * np.hamming(taps)
    return np.convolve(x, h / h.sum(), mode="same")


def highpass(x, cutoff):
    return x - lowpass(x, cutoff, 511)


def trim(x, floor=0.02, lead=0.003, tail_fade=0.3, most=None):
    env = np.abs(x)
    on = np.flatnonzero(env > floor * env.max())
    a = max(int(on[0]) - int(lead * SR), 0)
    b = int(on[-1]) + int(0.03 * SR)
    y = x[a:b].copy()
    if most:
        y = y[: int(most * SR)]
    f = max(int(len(y) * tail_fade), 1)
    y[-f:] *= np.linspace(1.0, 0.0, f) ** 2
    return y


def norm(y, db=-1.0):
    return y * (10 ** (db / 20) / max(np.abs(y).max(), 1e-9))


def loop_seam(y, cross=0.25):
    """A loop whose end runs into its start: the last `cross` seconds cross-faded onto the first."""
    c = int(cross * SR)
    head, body, tail = y[:c], y[c:-c], y[-c:]
    w = np.linspace(0.0, 1.0, c)
    return np.concatenate([body, tail * (1 - w) + head * w])


def write(path, y, fmt):
    sf.write(str(path), np.clip(y, -1, 1), SR, format=fmt, subtype="VORBIS" if fmt == "OGG" else "PCM_16")
    print(f"{path.relative_to(ROOT)}: {len(y) / SR:.2f} s")


def steps(dl):
    # Grass (the soft crunch of the "Sand" takes, recorded on grassy sand), six.
    names = ["SandL1", "SandR1", "SandL2", "SandR2", "SandL3", "SandR3"]
    for i, n in enumerate(names):
        y = trim(load(dl / "fantozzi/x/Fantozzi-footsteps/flac" / f"Fantozzi-{n}.flac"), most=0.5)
        write(STEPS / f"footstep_grass_{i:03d}.ogg", norm(y, -3.0), "OGG")
    # Metal (deck plates, roofs of cars and tanks), eight of the twenty-five.
    for i, k in enumerate([1, 4, 7, 10, 13, 16, 19, 22]):
        y = trim(load(dl / "metalsteps/x" / f"metal_steps_{k:02d}.wav"), most=0.4)
        write(STEPS / f"footstep_metal_{i:03d}.ogg", norm(y, -3.0), "OGG")
    # Wading (the shortest splashes, their first 0.45 s: a foot in shallow water), four.
    for i, k in enumerate([6, 10, 14, 15]):
        y = trim(load(dl / "water/x" / f"splash_{k:02d}.ogg"), most=0.45)
        write(STEPS / f"footstep_water_{i:03d}.ogg", norm(y, -4.0), "OGG")


def jumps(dl):
    # Landing: qubodup's thud and the three "Jump Landing" takes (boots and gear), the lowest end
    # kept for a hard landing.
    y = trim(load(dl / "jumpland/jumpland.wav"))
    write(WORLD / "land_1.wav", norm(y, -2.0), "WAV")
    for i in range(1, 4):
        y = trim(load(dl / "jump3" / f"Jump {i}.wav"), most=0.6)
        write(WORLD / f"land_{i + 1}.wav", norm(y, -2.0), "WAV")
        heavy = lowpass(y, 1200.0) * 1.6 + y * 0.3
        write(WORLD / f"land_hard_{i}.wav", norm(heavy, -1.0), "WAV")
    # Push-off: a short rustle of the kit (two slices of the fabric take).
    r = load(dl / "rustle/rustling.ogg")
    env = np.convolve(np.abs(r), np.ones(2205) / 2205, mode="same")
    picks = np.argsort(env)[::-1]
    used = []
    for p in picks:
        if all(abs(p - u) > SR for u in used):
            used.append(int(p))
        if len(used) == 2:
            break
    for i, p in enumerate(sorted(used)):
        a = max(p - int(0.12 * SR), 0)
        y = r[a:a + int(0.32 * SR)].copy()
        y *= np.hanning(len(y)) ** 0.5
        write(WORLD / f"jump_kit_{i + 1}.wav", norm(highpass(y, 300.0), -4.0), "WAV")


def sky(dl):
    # Free fall: the wind whoosh loop, seamed, as the roar past the ears (played louder and higher
    # the faster the fall: AudioMix "sky").
    w = load(dl / "windloop/wind woosh loop.ogg")
    write(WORLD / "sky_wind.wav", norm(loop_seam(w), -2.0), "WAV")
    # The canopy opening: the air whoosh's peak with a burst of the fabric take over it, and a low
    # snap as the lines take the weight.
    wh = load(dl / "whoosh/whoosh2_0.wav")
    pk = int(np.argmax(np.convolve(np.abs(wh), np.ones(4410) / 4410, mode="same")))
    wh = wh[max(pk - int(0.45 * SR), 0): pk + int(0.55 * SR)]
    wh *= np.hanning(len(wh)) ** 0.4
    r = load(dl / "rustle/rustling.ogg")
    r = r[int(3.0 * SR): int(3.0 * SR) + len(wh)]
    t = np.arange(len(wh)) / SR
    snap_at = 0.48
    snap = lowpass(RNG.standard_normal(len(wh)), 180.0, 1023) * np.exp(-np.maximum(t - snap_at, 0) / 0.07) * (t >= snap_at)
    y = norm(wh, -6) + norm(highpass(r, 400.0), -10) * np.clip((t - 0.3) / 0.2, 0, 1) + norm(snap, -3)
    write(WORLD / "chute_open.wav", norm(y, -1.0), "WAV")
    # Under the canopy: the fabric's flutter, made here: band-passed noise beating at an uneven
    # 9..14 Hz, with a slow sway; three seconds, seamed.
    n = int(3.25 * SR)
    t = np.arange(n) / SR
    noise = highpass(lowpass(RNG.standard_normal(n), 2400.0), 250.0)
    rate = 11.0 + 2.5 * np.sin(2 * np.pi * 0.37 * t) + 1.0 * np.sin(2 * np.pi * 1.3 * t)
    phase = 2 * np.pi * np.cumsum(rate) / SR
    beat = 0.55 + 0.45 * np.abs(np.sin(phase)) ** 3
    sway = 0.75 + 0.25 * np.sin(2 * np.pi * 0.31 * t)
    write(WORLD / "chute_flap.wav", norm(loop_seam(noise * beat * sway), -3.0), "WAV")
    # The transport plane's drone, made here: four turboprops (blade passing near 87 Hz and its
    # harmonics, the engines a hair apart so they beat), turbine whine, cabin rumble; four
    # seconds, seamed. Played in the cabin and, placed on the plane, heard from the ground.
    n = int(4.25 * SR)
    t = np.arange(n) / SR
    y = np.zeros(n)
    for eng, f0 in enumerate([86.6, 87.1, 87.9, 88.3]):
        ph = RNG.uniform(0, 2 * np.pi)
        for h, a in [(1, 1.0), (2, 0.55), (3, 0.3), (4, 0.18), (6, 0.08)]:
            y += a * np.sin(2 * np.pi * f0 * h * t + ph * h)
    y += 0.06 * np.sin(2 * np.pi * 4110 * t) * (0.8 + 0.2 * np.sin(2 * np.pi * 0.7 * t))
    y += 1.2 * lowpass(RNG.standard_normal(n), 140.0, 1023)
    y += 0.25 * highpass(lowpass(RNG.standard_normal(n), 1800.0), 500.0)
    write(WORLD / "plane_drone.wav", norm(loop_seam(lowpass(y, 5000.0)), -2.0), "WAV")


def impacts(dl):
    # A round into water: the three shortest splashes, their first 0.3 s, the low end thinned (a
    # bullet's plop and spray, not a body going in).
    for i, k in enumerate([9, 10, 6]):
        y = trim(load(dl / "water/x" / f"splash_{k:02d}.ogg"), most=0.3)
        write(WEAPONS / f"impact_water_{i + 1}.wav", norm(highpass(y, 260.0), -3.0), "WAV")
    # Ricochets, made here (no recording): the tick of the round glancing off, then its whine as
    # it tumbles away, a tone falling from 2.4-4 kHz to about a third of that with a fast warble
    # (the tumble) and a little hiss, fading as it goes.
    for i in range(4):
        rng = np.random.default_rng(20261213 + i)
        dur = rng.uniform(0.32, 0.6)
        n = int(dur * SR)
        t = np.arange(n) / SR
        f0 = rng.uniform(2400.0, 4000.0)
        f1 = f0 * rng.uniform(0.28, 0.42)
        bend = rng.uniform(1.6, 2.6)
        f = f1 + (f0 - f1) * (1.0 - t / dur) ** bend
        f *= 1.0 + 0.025 * np.sin(2 * np.pi * rng.uniform(38.0, 60.0) * t)
        phase = 2 * np.pi * np.cumsum(f) / SR
        env = np.minimum(t / 0.012, 1.0) * np.exp(-t / (dur * 0.42))
        whine = (np.sin(phase) + 0.18 * np.sin(2 * phase + 1.1)) * env
        hiss = highpass(RNG.standard_normal(n), 3000.0) * env * 0.05
        tick = highpass(RNG.standard_normal(n), 1500.0) * np.exp(-t / 0.004) * 0.8
        y = np.zeros(n + int(0.03 * SR))
        y[:n] += tick
        lag = int(rng.uniform(0.008, 0.02) * SR)
        y[lag:lag + n] += (whine + hiss)[: len(y) - lag]
        fade = int(0.03 * SR)
        y[-fade:] *= np.linspace(1.0, 0.0, fade)
        write(WEAPONS / f"ricochet_{i + 1}.wav", norm(y, -4.0), "WAV")


def wood(dl):
    # A round into wood (a door, a shutter's frame, a bench): the three shortest, driest knocks,
    # their first 0.28 s, the boom under 180 Hz thinned (a round's crack, not a fist on a door),
    # and a 4 ms crack of noise on the front for the splinters.
    for i, k in enumerate([5, 9, 1]):
        y = highpass(trim(load(dl / "woodmetal/x" / f"wood_hit_{k:02d}.ogg"), tail_fade=0.35, most=0.28), 180.0)
        n = len(y)
        t = np.arange(n) / SR
        crack = highpass(RNG.standard_normal(n), 2500.0) * np.exp(-t / 0.004)
        y = norm(y, -1.0) + 0.35 * crack
        write(WEAPONS / f"impact_wood_{i + 1}.wav", norm(y, -3.0), "WAV")


def cars(dl):
    # Car doors (looneybits' "Car door SFX", CC0): opening (the handle and the latch letting go)
    # and closing (the slam), as a seat is taken or left.
    y = trim(load(dl / "cardoor" / "door_opening.wav"), tail_fade=0.2, most=0.9)
    write(WORLD / "car_door_open.wav", norm(y, -2.0), "WAV")
    y = trim(load(dl / "cardoor" / "door_closing.wav"), tail_fade=0.2, most=0.8)
    write(WORLD / "car_door_close.wav", norm(y, -2.0), "WAV")


def main():
    # (Name parts after <downloads> to make only those: Vorbis encodes differ run to run, so a
    # full run rewrites every footstep Ogg.)
    dl = Path(sys.argv[1])
    parts = sys.argv[2:] or ["steps", "jumps", "sky", "impacts"]
    for name in parts:
        {"steps": steps, "jumps": jumps, "sky": sky, "impacts": impacts, "cars": cars, "wood": wood}[name](dl)


if __name__ == "__main__":
    main()
