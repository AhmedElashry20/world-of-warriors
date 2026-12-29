"""What can be known of a sound without ears: how loud, its peaks, a standing offset, a jump at a loop's seam,
one moment that stands out of a loop (it would be heard coming round), and its picture (pitch over time)."""

import os

import numpy as np

from dsp import k_weight, loudest, lufs


def facts(x, sr, loop, whole):
    """x: (channels, n). A dict of numbers and the faults they show."""
    m = x.mean(axis=0)
    peak = 20 * np.log10(np.abs(x).max() + 1e-9)
    out = {"seconds": x.shape[1] / sr, "peak": peak, "offset": float(np.abs(x.mean(axis=1)).max())}
    out["loud"] = lufs(x, sr) if whole else loudest(m, sr)
    faults = []
    if peak > -0.5:
        faults.append("peak")
    if out["offset"] > 0.002:
        faults.append("offset")
    if np.abs(x).max() > 0 and (np.abs(x) >= np.abs(x).max() * 0.9999).sum() > 6:
        faults.append("flat top")
    if loop:
        # The step from the end into the start, beside the steps there are anywhere.
        step = np.abs(np.diff(m))
        near = np.concatenate([step[:200], step[-200:]])
        out["seam"] = float(abs(m[0] - m[-1]) / (near.std() * 3 + near.mean() + 1e-9))
        if out["seam"] > 1.6:
            faults.append("seam")
        # Tenths of a second, round: does the loudness jump at the seam, does one moment stand out?
        w = sr // 10
        y = k_weight(np.concatenate([m, m[:w]]), sr)[:len(m)]
        e = 10 * np.log10((y[:len(y) // w * w].reshape(-1, w) ** 2).mean(axis=1) + 1e-12)
        out["stands out"] = float(np.sort(e)[-2] - np.median(e))
    else:
        a = np.abs(m)
        if a[0] > 0.01 or a[-1] > 0.01:
            faults.append("cut")
    out["faults"] = faults
    return out


def line(name, f):
    return "%-26s %6.2f s  loud %6.1f  peak %6.1f  offset %.4f%s%s%s" % (
        name, f["seconds"], f["loud"], f["peak"], f["offset"],
        "  seam %.2f" % f["seam"] if "seam" in f else "", "  stands out %4.1f" % f["stands out"] if "stands out" in f else "",
        "  <- " + ", ".join(f["faults"]) if f["faults"] else "")


def spectrum(x, sr, size=1024, hop=None):
    hop = hop or size // 4
    n = max(1 + (len(x) - size) // hop, 1)
    x = np.pad(x, (0, max(0, size - len(x))))
    i = np.arange(size)[None, :] + hop * np.arange(n)[:, None]
    return np.abs(np.fft.rfft(x[i] * np.hanning(size), axis=1)).T / size * 4


def sheet(path, sounds, across=4, top=None):
    """A sheet of pictures: [(name, samples, rate)]; pitch upward (as the ear spaces it), time to the right."""
    import matplotlib
    matplotlib.use("Agg")
    import matplotlib.pyplot as plt
    down = int(np.ceil(len(sounds) / across))
    fig, axes = plt.subplots(down, across, figsize=(across * 4.6, down * 2.5), squeeze=False)
    for ax in axes.ravel():
        ax.axis("off")
    for ax, (name, x, sr) in zip(axes.ravel(), sounds):
        ax.axis("on")
        m = np.atleast_2d(x).mean(axis=0)
        size = 1024 if len(m) / sr < 12 else 2048
        hop = max(size // 8, len(m) // 900)
        s = 20 * np.log10(spectrum(m, sr, size, hop) + 1e-7)
        t = (np.arange(s.shape[1] + 1) * hop) / sr
        f = np.arange(s.shape[0] + 1) * sr / size
        ax.pcolormesh(t, f, s, vmin=-95, vmax=-22, cmap="magma", rasterized=True)
        ax.set_yscale("symlog", linthresh=500, linscale=0.6)
        ax.set_ylim(40, top or sr / 2)
        ax.set_yticks([100, 300, 1000, 3000, 10000])
        ax.set_yticklabels(["100", "300", "1k", "3k", "10k"], fontsize=6)
        ax.tick_params(axis="x", labelsize=6)
        ax.set_title(name, fontsize=8, pad=2)
        w = ax.inset_axes([0, 0, 1, 0.16])
        w.plot(np.arange(len(m)) / sr, m, lw=0.3, color="#7fe0ff")
        w.set_ylim(-1, 1)
        w.set_xlim(0, len(m) / sr)
        w.axis("off")
    fig.tight_layout(pad=0.4)
    os.makedirs(os.path.dirname(path), exist_ok=True)
    fig.savefig(path, dpi=80)
    plt.close(fig)
