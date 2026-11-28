"""Turn one generated photo (for example a Gemini image) into a PBR texture set the maps can load.

    python3 tools/assets/make_pbr_set.py <source.png> <set_name> [--tile|--panel] [--crop 0.86]
            [--normal 2.0] [--rough 0.88] [--match <scanned_set>] [--out assets/textures]

Writes assets/textures/<set_name>/<set_name>_{diff,nor_gl,rough,ao}_{2k,1k}.jpg, the same layout as
the Poly Haven sets, so MapKit.building / ground / pbr load it unchanged.

--tile  (default) for surfaces that repeat (plaster, paving, sand, bark): the corner holding the
        generator's visible mark is cropped away (`--crop` keeps that fraction from the top-left),
        then the picture is made seamless by cutting, not blending: the copy shifted by half a
        tile replaces the edges along the path where the two differ least (seam carving), so
        stones and cracks stay whole instead of ghosting.
--panel for one-off pictures put on a single face (a door, a shutter): not tiled; the mark's
        corner is covered with a patch cloned from just left of it.

--match <set> scales the colour map (in linear light) so its mean brightness is that of a scanned
        set's diffuse map (assets/textures/<set>/<set>_diff_1k.jpg): a generated "photo" is exposed
        for the eye, several times brighter than a calibrated albedo, and would glow in the game's light.
        Hue and detail are the picture's own.

The height used for the normal and AO maps is the picture's brightness with its broad shading
removed (fine detail only), so it is an estimate: good for plaster, stone and wood grain, not a
scan. Prints the wrap-around seam error against the picture's own pixel-to-pixel error.
"""
import argparse
from pathlib import Path

import numpy as np
from PIL import Image
from scipy import ndimage

SIZE = 2048


def load(path: Path) -> np.ndarray:
    return np.asarray(Image.open(path).convert("RGB"), dtype=np.float32) / 255.0


def save_jpg(a: np.ndarray, path: Path, quality: int = 92) -> None:
    img = Image.fromarray(np.clip(a * 255.0 + 0.5, 0, 255).astype(np.uint8))
    img.save(path, quality=quality, subsampling=0 if quality >= 92 else 2)


def resize(a: np.ndarray, size: int) -> np.ndarray:
    img = Image.fromarray(np.clip(a * 255.0 + 0.5, 0, 255).astype(np.uint8))
    return np.asarray(img.resize((size, size), Image.LANCZOS), dtype=np.float32) / 255.0


def _vertical_path(cost: np.ndarray) -> np.ndarray:
    """Seam carving: one x per row, moving at most one pixel a row, least total cost."""
    h, w = cost.shape
    acc = cost.copy()
    back = np.zeros((h, w), dtype=np.int64)
    for y in range(1, h):
        prev = acc[y - 1]
        left = np.r_[np.inf, prev[:-1]]
        right = np.r_[prev[1:], np.inf]
        stack = np.vstack([left, prev, right])
        k = np.argmin(stack, axis=0)
        acc[y] += stack[k, np.arange(w)]
        back[y] = np.arange(w) + k - 1
    xs = np.zeros(h, dtype=np.int64)
    xs[-1] = int(np.argmin(acc[-1]))
    for y in range(h - 1, 0, -1):
        xs[y - 1] = back[y, xs[y]]
    return xs


def _cyclic_vertical_path(cost: np.ndarray, starts: int = 24) -> np.ndarray:
    """A vertical path whose last row ends next to its first (so the cut wraps without a step)."""
    h, w = cost.shape
    best, best_xs = np.inf, None
    for x0 in np.linspace(1, w - 2, starts).astype(int):
        c = cost.copy()
        c[0, :] = np.inf
        c[0, x0] = cost[0, x0]
        xs = _vertical_path(c)
        if abs(int(xs[-1]) - int(x0)) > 1:
            # Pull the end back to the start: forbid the last rows from straying far from it.
            c2 = c.copy()
            for y in range(h - 8, h):
                band = np.full(w, np.inf)
                lo, hi = max(0, x0 - (h - 1 - y) - 1), min(w, x0 + (h - 1 - y) + 2)
                band[lo:hi] = 0.0
                c2[y] += band
            xs = _vertical_path(c2)
        total = cost[np.arange(h), xs].sum()
        if total < best:
            best, best_xs = total, xs
    return best_xs


def _mask_between(paths_lo: np.ndarray, paths_hi: np.ndarray, w: int) -> np.ndarray:
    """1 between the two vertical paths (per row), 0 outside."""
    x = np.arange(w)[None, :]
    return ((x >= paths_lo[:, None]) & (x < paths_hi[:, None])).astype(np.float32)


def _seamless_x(img: np.ndarray, cyclic: bool, scale: int = 4, feather: float = 3.0) -> np.ndarray:
    """Make the picture wrap left-right: keep the middle, take the edges from the half-shifted copy."""
    h, w, _ = img.shape
    shifted = np.roll(img, w // 2, axis=1)
    diff = np.abs(img - shifted).sum(axis=2)
    small = diff[::scale, ::scale]
    sh, sw = small.shape
    paths = []
    for lo, hi in ((sw // 8, 3 * sw // 8), (5 * sw // 8, 7 * sw // 8)):
        band = np.full_like(small, 1e3)
        band[:, lo:hi] = small[:, lo:hi]
        xs = _cyclic_vertical_path(band) if cyclic else _vertical_path(band)
        xs_full = np.repeat(xs * scale + scale // 2, scale)[:h]
        paths.append(xs_full)
    keep = _mask_between(paths[0], paths[1], w)
    keep = ndimage.gaussian_filter(keep, feather, mode="wrap" if cyclic else "nearest")
    return img * keep[..., None] + shifted * (1.0 - keep[..., None])


def make_seamless(img: np.ndarray) -> np.ndarray:
    # Left-right first (its paths need not wrap top-bottom: the next pass replaces the top and bottom rows),
    # then top-bottom on the transposed picture with paths that wrap, so the left-right wrap survives.
    once = _seamless_x(img, cyclic=False)
    both = _seamless_x(np.transpose(once, (1, 0, 2)), cyclic=True)
    return np.transpose(both, (1, 0, 2))


def cover_mark(img: np.ndarray, frac: float = 0.12) -> np.ndarray:
    """Cover the bottom-right corner (the visible mark) with a feathered patch from just left of it."""
    h, w, _ = img.shape
    ph, pw = int(h * frac), int(w * frac)
    out = img.copy()
    src = img[h - ph:, w - 2 * pw:w - pw]
    m = np.ones((ph, pw), np.float32)
    m[:, : pw // 4] = np.linspace(0, 1, pw // 4)[None, :]
    m[: ph // 4, :] *= np.linspace(0, 1, ph // 4)[:, None]
    out[h - ph:, w - pw:] = src * m[..., None] + img[h - ph:, w - pw:] * (1 - m[..., None])
    return out


def height_from(img: np.ndarray, sigma_px: float) -> np.ndarray:
    lum = img @ np.array([0.2126, 0.7152, 0.0722], np.float32)
    broad = ndimage.gaussian_filter(lum, sigma_px, mode="wrap")
    h = lum - broad
    h = ndimage.gaussian_filter(h, 1.0, mode="wrap")
    return (h - h.mean()) / (h.std() + 1e-6)


def normal_gl(height: np.ndarray, strength: float) -> np.ndarray:
    # OpenGL convention (Poly Haven's nor_gl): green points up the picture.
    dx = ndimage.sobel(height, axis=1, mode="wrap") / 8.0
    dy = ndimage.sobel(height, axis=0, mode="wrap") / 8.0
    n = np.dstack([-dx * strength, dy * strength, np.ones_like(height)])
    n /= np.linalg.norm(n, axis=2, keepdims=True)
    return n * 0.5 + 0.5


def roughness(img: np.ndarray, height: np.ndarray, base: float) -> np.ndarray:
    # Raised, sun-polished bits a touch smoother; crevices rougher. Plaster and stone stay matte.
    r = base - 0.05 * np.tanh(height)
    return np.repeat(np.clip(r, 0.0, 1.0)[..., None], 3, axis=2)


def ambient_occlusion(height: np.ndarray) -> np.ndarray:
    cavity = ndimage.gaussian_filter(height, 6.0, mode="wrap") - height
    ao = 1.0 - 0.18 * np.clip(cavity, 0.0, None)
    ao = ndimage.gaussian_filter(np.clip(ao, 0.55, 1.0), 1.0, mode="wrap")
    return np.repeat(ao[..., None], 3, axis=2)


LUMA = np.array([0.2126, 0.7152, 0.0722], np.float32)


def to_linear(a: np.ndarray) -> np.ndarray:
    return np.where(a <= 0.04045, a / 12.92, ((a + 0.055) / 1.055) ** 2.4)


def to_srgb(a: np.ndarray) -> np.ndarray:
    a = np.clip(a, 0.0, 1.0)
    return np.where(a <= 0.0031308, a * 12.92, 1.055 * a ** (1.0 / 2.4) - 0.055)


def mean_luminance(a: np.ndarray) -> float:
    return float((to_linear(a) @ LUMA).mean())


def match_brightness(img: np.ndarray, reference: np.ndarray) -> tuple[np.ndarray, float]:
    k = mean_luminance(reference) / max(mean_luminance(img), 1e-6)
    return to_srgb(to_linear(img) * k).astype(np.float32), k


def wrap_error(img: np.ndarray) -> tuple[float, float, float]:
    """Mean step across the left-right and top-bottom wrap, and the picture's own mean neighbour step."""
    lr = np.abs(img[:, 0] - img[:, -1]).mean()
    tb = np.abs(img[0, :] - img[-1, :]).mean()
    inner = (np.abs(np.diff(img, axis=1)).mean() + np.abs(np.diff(img, axis=0)).mean()) / 2.0
    return float(lr), float(tb), float(inner)


def main() -> None:
    ap = argparse.ArgumentParser()
    ap.add_argument("source", type=Path)
    ap.add_argument("set_name")
    mode = ap.add_mutually_exclusive_group()
    mode.add_argument("--tile", action="store_true", default=True)
    mode.add_argument("--panel", action="store_true")
    ap.add_argument("--crop", type=float, default=0.86, help="fraction kept from the top-left (tile mode)")
    ap.add_argument("--normal", type=float, default=2.0)
    ap.add_argument("--rough", type=float, default=0.88)
    ap.add_argument("--detail", type=float, default=24.0, help="blur (px at 2K) removed from the height")
    ap.add_argument("--match", default="", help="scanned set whose mean brightness the colour map takes")
    ap.add_argument("--out", type=Path, default=Path("assets/textures"))
    a = ap.parse_args()

    img = load(a.source)
    h, w, _ = img.shape
    side = min(h, w)
    img = img[(h - side) // 2:(h - side) // 2 + side, (w - side) // 2:(w - side) // 2 + side]
    if a.panel:
        img = resize(cover_mark(img), SIZE)
    else:
        keep = int(side * a.crop)
        img = resize(img[:keep, :keep], SIZE)
        img = make_seamless(img)

    scale = 1.0
    if a.match:
        img, scale = match_brightness(img, load(a.out / a.match / f"{a.match}_diff_1k.jpg"))

    height = height_from(img, a.detail)
    maps = {
        "diff": img,
        "nor_gl": normal_gl(height, a.normal),
        "rough": roughness(img, height, a.rough),
        "ao": ambient_occlusion(height),
    }
    folder = a.out / a.set_name
    folder.mkdir(parents=True, exist_ok=True)
    for name, m in maps.items():
        save_jpg(m, folder / f"{a.set_name}_{name}_2k.jpg")
        save_jpg(resize(m, SIZE // 2), folder / f"{a.set_name}_{name}_1k.jpg", 90)
    lr, tb, inner = wrap_error(img)
    print(f"{a.set_name}: wrap step left-right {lr:.4f}, top-bottom {tb:.4f}, inner neighbour step {inner:.4f}; "
          f"linear brightness x{scale:.3f}{' to match ' + a.match if a.match else ''}")


if __name__ == "__main__":
    main()
