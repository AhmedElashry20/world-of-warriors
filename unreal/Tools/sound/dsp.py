"""What every maker of sounds here is built from: noise shaped in time and pitch, struck metal and glass by
their modes, water by its bubbles, engines by their strokes, a thing going past, a place's echoes; loops
without a seam; and loudness as the ear has it (ITU-R BS.1770). numpy only, no recordings of anybody's."""

import os
import wave

import numpy as np

SR = 32000
OUT = os.path.join(os.path.dirname(os.path.dirname(os.path.dirname(os.path.abspath(__file__)))), "Import", "Sounds")


def rng_of(name, take=0):
    """The same takes every time they are made, each its own."""
    return np.random.default_rng([sum((i + 1) * ord(c) for i, c in enumerate(name)), take, 2026])


def secs(t):
    return int(round(t * SR))


def times(n):
    return np.arange(n) / SR


# ---------------------------------------------------------------- Pitch by pitch

def _fft(x, n, gain):
    f = np.fft.rfftfreq(n, 1.0 / SR)
    return np.fft.irfft(np.fft.rfft(x, n) * gain(f), n)


def shape(x, gain, loop=False):
    """`x` through a filter given as its gain at each frequency. `loop`: x goes round (no edges)."""
    if loop:
        return _fft(x, len(x), gain)
    n = 1 << int(np.ceil(np.log2(len(x) + 4096)))
    return _fft(x, n, gain)[:len(x)]


def low(x, hz, order=2, loop=False):
    return shape(x, lambda f: 1.0 / np.sqrt(1.0 + (f / hz) ** (2 * order)), loop)


def high(x, hz, order=2, loop=False):
    return shape(x, lambda f: 1.0 / np.sqrt(1.0 + (hz / np.maximum(f, 1e-3)) ** (2 * order)), loop)


def band(x, lo, hi, order=2, loop=False):
    return shape(x, lambda f: 1.0 / np.sqrt((1.0 + (lo / np.maximum(f, 1e-3)) ** (2 * order)) * (1.0 + (f / hi) ** (2 * order))), loop)


def resonances(x, peaks, dry=0.0, loop=False):
    """`x` through resonances (Hz, width in Hz, gain), as a tube, a box or a mouth has them: each a true
    two-pole ringing (it sounds after what struck it, not before)."""
    def gain(f):
        s = 1j * f
        g = np.full(len(f), dry, complex)
        for hz, wide, a in peaks:
            g += a * wide * s / (s * s + wide * s + hz * hz)
        return g
    return shape(x, gain, loop)


def pink(n, r, tilt=-3.0, lo=20.0):
    """Noise falling `tilt` dB an octave above `lo`, level 1 (rms); it goes round without a seam."""
    f = np.fft.rfftfreq(n, 1.0 / SR)
    g = np.maximum(f, lo) ** (tilt / 6.02)
    g[0] = 0.0
    x = np.fft.irfft(np.fft.rfft(r.standard_normal(n)) * g, n)
    return x / x.std()


def drift(n, rate, r, loop=True):
    """A slow curve 0 .. 1 turning about `rate` times a second; round without a seam when `loop`."""
    k = max(int(round(n / SR * rate)), 2)
    v = r.random(k + (0 if loop else 1))
    t = np.arange(n) / n * k
    i = t.astype(int)
    f = 0.5 - 0.5 * np.cos((t - i) * np.pi)
    return v[i % len(v)] * (1 - f) + v[(i + 1) % len(v)] * f


def painted(n, picture, r, hop=256):
    """Noise painted in time and pitch: `picture(t, f)` gives its strength (amplitude) for a grid of
    seconds (rows) and Hz (columns). Goes round without a seam when the picture does."""
    size = hop * 4
    frames = int(np.ceil(n / hop))
    total = frames * hop
    f = np.fft.rfftfreq(size, 1.0 / SR)
    g = picture((np.arange(frames) * hop / SR)[:, None], f[None, :])
    g = np.broadcast_to(g, (frames, len(f)))
    spec = g * np.exp(2j * np.pi * r.random((frames, len(f)))) * np.sqrt(size)
    spec[:, 0] = 0
    bits = np.fft.irfft(spec, size, axis=1) * np.hanning(size + 1)[:-1]
    out = np.zeros(total)
    for q in range(4):
        # (Frame i lies from i*hop to i*hop + size, round the end into the start.)
        at = (np.arange(frames)[:, None] * hop + q * hop + np.arange(hop)[None, :]) % total
        np.add.at(out, at.ravel(), bits[:, q * hop:(q + 1) * hop].ravel())
    return out[:n] * 0.5


# ---------------------------------------------------------------- Putting together

def add(x, at, y, amp=1.0, loop=False):
    """`y` laid on `x` from sample `at`; past the end it is cut, or goes round (`loop`)."""
    at = int(at)
    if loop:
        i = (at + np.arange(len(y))) % len(x)
        np.add.at(x, i, y * amp)
        return
    a, b = max(at, 0), min(at + len(y), len(x))
    if b > a:
        x[a:b] += y[a - at:b - at] * amp


def seamless(x, n, fade):
    """The first `n` samples, the `fade` after them crossed into the start."""
    out = x[:n].copy()
    k = np.linspace(0, np.pi / 2, fade)
    out[:fade] = x[:fade] * np.sin(k) + x[n:n + fade] * np.cos(k)
    return out


def ease(n, attack, release):
    """0 to 1 over `attack` seconds, 1, and down over the last `release`."""
    e = np.ones(n)
    a, b = min(secs(attack), n), min(secs(release), n)
    if a > 0:
        e[:a] *= 0.5 - 0.5 * np.cos(np.linspace(0, np.pi, a))
    if b > 0:
        e[n - b:] *= 0.5 + 0.5 * np.cos(np.linspace(0, np.pi, b))
    return e


def curve(n, points):
    """Straight between (share of the length, value)."""
    p = np.array(points, float)
    return np.interp(np.linspace(0, 1, n), p[:, 0], p[:, 1])


def sweep(hz):
    """The running phase of a pitch that changes (radians)."""
    return 2 * np.pi * np.cumsum(hz) / SR


# ---------------------------------------------------------------- Struck things

def struck(modes, n, contact=0.0, r=None):
    """A struck body: `modes` as (Hz, seconds to fall 60 dB, strength). `contact`: how long the hammer
    stays on it (s): the longer the duller (a half sine's own spectrum)."""
    t = times(n)
    out = np.zeros(n)
    for hz, ring, a in modes:
        if hz >= SR * 0.47 or a == 0.0:
            continue
        if contact > 0.0:
            u = 2.0 * hz * contact
            a = a * (np.pi / 4 if abs(u - 1) < 1e-3 else abs(np.cos(np.pi * hz * contact) / (1.0 - u * u)))
        k = min(n, secs(ring * 1.2) + 1)
        phase = 0.0 if r is None else r.uniform(-0.6, 0.6)
        out[:k] += a * np.exp(-6.91 * t[:k] / ring) * np.sin(2 * np.pi * hz * t[:k] + phase)
    # (The first moment not a step.)
    k = min(n, secs(0.0004) + 2)
    out[:k] *= np.linspace(0, 1, k)
    return out


def split(modes, r, by=0.004, share=1.0):
    """Each mode two a little apart, as on anything not quite round: it beats as it rings."""
    out = []
    for hz, ring, a in modes:
        d = hz * by * r.uniform(0.3, 1.0)
        w = r.uniform(0.35, 0.65) * share
        out += [(hz - d, ring, a * (1 - w)), (hz + d, ring * r.uniform(0.8, 1.1), a * w)]
    return out


def click(r, seconds, lo, hi):
    """A dry short knock of noise, `seconds` to die away."""
    n = secs(seconds * 6)
    return band(r.standard_normal(n) * np.exp(-times(n) / seconds), lo, hi)


# ---------------------------------------------------------------- Water

def bubble(radius, r, rise=0.1, amp=1.0):
    """One bubble ringing under water (Minnaert's pitch for its `radius` in metres, van den Doel's
    damping): higher as it nears the surface."""
    f0 = 3.0 / radius
    d = 0.13 / radius + 0.0072 * radius ** -1.5
    n = min(secs(5.0 / d), secs(0.25)) + 8
    t = times(n)
    f = f0 * (1.0 + rise * d * t)
    return amp * np.sin(sweep(f) + r.uniform(0, 6.28)) * np.exp(-d * t) * np.minimum(t / 0.0006, 1.0)


def bubbles(n, rate, smallest, biggest, r, power=1.7, strength=None, loop=True, rise=0.1):
    """Water running: `rate` bubbles a second from `smallest` to `biggest` (metres), many small and few
    big. `strength`: a curve of how hard it runs."""
    out = np.zeros(n + secs(0.3))
    count = r.poisson(rate * n / SR)
    a = 1.0 - power if abs(power - 1.0) > 1e-3 else -1e-3
    u = r.random(count)
    size = (smallest ** a + u * (biggest ** a - smallest ** a)) ** (1 / a)
    at = r.integers(0, n, count)
    for s, k in zip(size, at):
        g = 1.0 if strength is None else strength[k]
        if g <= 0.0:
            continue
        # (A big bubble is the louder, and few ring hard.)
        add(out, k, bubble(s * (0.7 + 0.3 * g), r, rise), g * (s / biggest) ** 1.1 * r.random() ** 2.2)
    if loop:
        out[:secs(0.3)] += out[n:n + secs(0.3)]
    return out[:n]


# ---------------------------------------------------------------- Rubbed things

def stick_slip(n, hz, rough, r, sharp=0.25):
    """A thing that sticks and slips as it is dragged (a rope, a hinge, a pulley): a train of jerks `hz`
    a second (a curve), each a little early or late (`rough`)."""
    hz = np.broadcast_to(np.asarray(hz, float), (n,))
    out = np.zeros(n)
    t = 0.0
    while t < n - 1:
        k = int(t)
        out[k] += r.uniform(0.5, 1.0)
        t += SR / max(hz[k], 1.0) * (1.0 + rough * r.standard_normal())
        if t <= k:
            t = k + 1.0
    m = max(secs(sharp / 1000.0), 2)
    return np.convolve(out, np.exp(-np.linspace(0, 5, m)), "full")[:n]


# ---------------------------------------------------------------- Engines

def engine(rpm, cylinders, r, stroke=4, uneven=0.12, tube=0.9, muffle=900.0, rattle=0.25, grit=0.3, exhaust=1.1):
    """An engine from its strokes: a burst of gas for each cylinder's firing (`rpm` a curve), down an
    exhaust `tube` metres long, through a muffler; the valves' and the fan's noise with it."""
    n = len(rpm)
    turn = np.cumsum(rpm / 60.0) / SR * (1.0 if stroke == 2 else 0.5)
    fire = np.floor(turn * cylinders)
    at = np.nonzero(np.diff(fire))[0]
    own = 1.0 + uneven * r.standard_normal(cylinders)
    x = np.zeros(n + 2400)
    noise = r.standard_normal(n + 2400)
    for j, k in enumerate(at):
        # A burst: up in a moment, gone in a share of the turn; each cylinder its own strength.
        k = int(k + r.normal(0, 0.012) * SR / max(rpm[k], 60) * 60 / cylinders)
        k = min(max(k, 0), n - 1)
        m = int(min(max(SR * 60.0 / max(rpm[k], 60.0) * 0.16, 40), 2200))
        e = np.exp(-np.linspace(0, 6, m)) * np.minimum(np.linspace(0, 12, m), 1.0)
        g = own[j % cylinders] * r.uniform(0.86, 1.1)
        x[k:k + m] += e * g * (1.0 + grit * noise[k:k + m])
    x = x[:n]
    # The tube: the pulse runs to its open end and back, turned over.
    delay = 2.0 * tube / 343.0
    y = shape(x, lambda f: 1.0 / (1.0 + 0.55 * np.exp(-2j * np.pi * f * delay) * np.exp(-f / 1800.0)))
    y = low(high(y, 34), muffle, exhaust)
    y /= y.std() + 1e-9
    if rattle > 0.0:
        beat = np.interp(np.arange(n), at if len(at) else [0], np.ones(max(len(at), 1)))
        ticks = np.zeros(n)
        ticks[np.minimum(at + secs(0.002), n - 1)] = r.uniform(0.4, 1.0, len(at))
        m = band(np.convolve(ticks, np.exp(-np.linspace(0, 6, 220)), "full")[:n] * r.standard_normal(n) * beat, 1300, 5200)
        y += rattle * m / (m.std() + 1e-9) * 0.35
        w = band(r.standard_normal(n), 500, 3000)
        y += rattle * 0.12 * w / w.std()
    return y


def passing(x, speed, nearest, r, start=None, ground=0.35, top=9000.0):
    """`x` going past at `speed` m/s, `nearest` metres off at its nearest, half-way through: louder and
    quieter, higher and lower, the air taking its top off when it is far, the road giving it back."""
    n = len(x)
    t = times(n)
    mid = n / SR / 2 if start is None else start
    way = (t - mid) * speed
    d = np.sqrt(way ** 2 + nearest ** 2)
    # What is heard at t left it when it was d(t') away.
    heard = t - d / 343.0
    y = np.interp(heard - heard[0], t, x)
    lag = secs(0.0009 + 0.0006 * r.random())
    y = y + ground * np.concatenate([np.zeros(lag), y[:-lag]])
    near = low(y, top)
    far = low(y, 900.0)
    w = np.clip(1.25 * nearest / d, 0, 1) ** 0.7
    return (near * w + far * (1 - w)) * (nearest / d) ** 1.0


# ---------------------------------------------------------------- A place

def tail_of(seconds, r, top=5000.0, bottom=150.0, gap=0.004):
    """A diffuse tail falling 60 dB in `seconds`, its top going first."""
    n = secs(seconds * 1.1)
    t = times(n)
    x = np.zeros(n)
    for lo, hi, k in ((bottom, 500, 1.15), (500, 1500, 1.0), (1500, 3500, 0.75), (3500, top if top > 3600 else 3600, 0.5)):
        b = band(r.standard_normal(n), lo, hi, 3)
        x += b / b.std() * np.exp(-6.91 * t / (seconds * k)) * (0.8 if lo > 1000 else 1.0)
    x[:secs(gap)] = 0
    return x / np.sqrt((x ** 2).sum())


def among(x, wet, seconds, r, top=4500.0, loop=False, extra=0.0):
    """`x` with the tail of the walls round it; `extra` seconds more at the end for it to die in."""
    ir = tail_of(seconds, r, top)
    if loop:
        return x + wet * np.fft.irfft(np.fft.rfft(x) * np.fft.rfft(ir, len(x)), len(x))
    n = len(x) + (len(ir) if extra < 0 else secs(extra))
    size = 1 << int(np.ceil(np.log2(len(x) + len(ir))))
    y = np.fft.irfft(np.fft.rfft(x, size) * np.fft.rfft(ir, size), size)
    y = np.concatenate([y, np.zeros(max(0, n - size))])[:n] * wet
    y[:len(x)] += x
    return y


def far(x, metres, r, loop=False):
    """As from `metres` away: the air has its top (about what a warm dry evening takes)."""
    return shape(x, lambda f: 10.0 ** (-(metres / 100.0) * (0.35 * (f / 1000.0) ** 1.35 + 0.05) / 20.0), loop)


# ---------------------------------------------------------------- Loudness

def k_weight(x, sr=SR):
    """BS.1770's weighting, its two filters as they are at any sample rate."""
    n = len(x) + sr // 5
    n = min(m << k for m in (1, 3, 5, 9, 15) for k in range(1, 40) if m << k >= n)   # (a length the transform is quick with)
    f = np.fft.rfftfreq(n, 1.0 / sr)
    z1 = np.exp(-2j * np.pi * f / sr)
    k = np.tan(np.pi * 1681.974450955533 / sr)
    vh, q = 10.0 ** (3.999843853973347 / 20.0), 0.7071752369554196
    vb = vh ** 0.4996667741545416
    a0 = 1 + k / q + k * k
    shelf = ((vh + vb * k / q + k * k) / a0 + 2 * (k * k - vh) / a0 * z1 + (vh - vb * k / q + k * k) / a0 * z1 ** 2) \
        / (1 + 2 * (k * k - 1) / a0 * z1 + (1 - k / q + k * k) / a0 * z1 ** 2)
    k = np.tan(np.pi * 38.13547087602444 / sr)
    q = 0.5003270373238773
    a0 = 1 + k / q + k * k
    lowcut = (1 - 2 * z1 + z1 ** 2) / (1 + 2 * (k * k - 1) / a0 * z1 + (1 - k / q + k * k) / a0 * z1 ** 2)
    return np.fft.irfft(np.fft.rfft(x, n) * shelf * lowcut, n)[:len(x) + sr // 10]


def lufs(x, sr=SR):
    """The loudness of a whole recording (gated, -0.691 as the standard has it); x: samples or (2, n)."""
    chans = np.atleast_2d(x)
    w, hop = int(0.4 * sr), int(0.1 * sr)
    if chans.shape[1] < w:
        chans = np.pad(chans, ((0, 0), (0, w - chans.shape[1])))
    z = 0.0
    for c in chans:
        e = np.concatenate([[0.0], np.cumsum(k_weight(c, sr)[:len(c)] ** 2)])
        i = np.arange(0, len(c) - w + 1, hop)
        z = z + (e[i + w] - e[i]) / w
    db = -0.691 + 10 * np.log10(z + 1e-12)
    keep = db > -70
    if not keep.any():
        return -70.0
    rel = -0.691 + 10 * np.log10(z[keep].mean()) - 10
    keep &= db > rel
    return float(-0.691 + 10 * np.log10(z[keep].mean()))


def loudest(x, sr=SR, window=0.1):
    """The loudest `window` seconds (K-weighted, dB): how loud a short sound is taken to be."""
    y = np.concatenate([[0.0], np.cumsum(k_weight(x, sr) ** 2)])
    w = min(int(window * sr), len(y) - 1)
    return float(-0.691 + 10 * np.log10((y[w:] - y[:-w]).max() / int(window * sr) + 1e-12))


# ---------------------------------------------------------------- Out

def level(x, db, loop=False, whole=False, peak=-1.5, press=3.0):
    """`x` (samples, or left and right together under one gain) at `db`: its loudness as a
    `whole` (a loop, music), or that of its loudest tenth of a second. No standing offset, its ends at nothing. Its peaks are bent softly
    under `peak` dB, and by no more than `press` dB: a sharp knock is left quieter rather than flattened."""
    x = np.asarray(x, float)
    one = x.ndim == 1
    # (No offset, and nothing under what a loudspeaker moves.)
    x = np.stack([high(c - c.mean(), 24.0, 2, loop) for c in np.atleast_2d(x)])
    top = 10 ** (peak / 20.0)
    now = lufs(x) if whole else max(loudest(c) for c in x)
    most = 20 * np.log10(top / (np.abs(x).max() + 1e-12)) + press
    x = x * 10 ** (min(db - now, most) / 20.0)
    over = np.abs(x) > top * 0.7
    if over.any():
        y = np.abs(x[over]) / top
        x[over] = np.sign(x[over]) * top * (0.7 + 0.3 * np.tanh((y - 0.7) / 0.3))
    if not loop:
        x = x * ease(x.shape[1], 0.0006, min(0.03, x.shape[1] / SR / 6))
    return x[0] if one else x


def write(folder, name, x, sr=None, to=None):
    """16 bits, with a last-bit dither. `to`: another sample rate (what has no top needs no more)."""
    sr = sr or SR
    x = np.atleast_2d(np.asarray(x, float))
    if to and to != sr:
        n = int(round(x.shape[1] * to / sr))
        half = min(n, x.shape[1]) // 2 + 1
        y = np.fft.rfft(x, axis=1)[:, :half]
        x = np.fft.irfft(y, n, axis=1) * (n / x.shape[1])
        x *= min(1.0, 0.87 / (np.abs(x).max() + 1e-9))   # (Between two samples there can be more than at either.)
        sr = to
    r = np.random.default_rng(5)
    d = (r.random(x.shape) - r.random(x.shape)) * 0.5
    s = np.clip(np.round(x * 32767.0 + d), -32767, 32767).astype("<i2")
    os.makedirs(os.path.join(OUT, folder), exist_ok=True)
    with wave.open(os.path.join(OUT, folder, name + ".wav"), "wb") as w:
        w.setnchannels(x.shape[0])
        w.setsampwidth(2)
        w.setframerate(sr)
        w.writeframes(s.T.tobytes())


def read(path):
    with wave.open(path, "rb") as w:
        a = np.frombuffer(w.readframes(w.getnframes()), "<i2").reshape(-1, w.getnchannels()).T / 32768.0
        return a, w.getframerate()
