#!/usr/bin/env python3
"""Half-size copies of the 2K textures and skies for phones (MobileRes picks them on mobile;
the Android export leaves the 2K files out):

    python3 tools/make_mobile_textures.py

For every assets/**/*_2k.{jpg,png,hdr} writes *_1k.* next to it: images with Lanczos, Radiance HDR
skies by averaging 2 x 2 blocks of linear colour (read RLE or flat RGBE, written flat).
Needs numpy and Pillow.
"""
from pathlib import Path

import numpy as np
from PIL import Image

ROOT = Path(__file__).resolve().parents[1] / "assets"


def read_hdr(path):
    data = path.read_bytes()
    end = data.index(b"\n\n") + 2
    header = data[:end].decode("ascii", "replace")
    rest = data[end:]
    line_end = rest.index(b"\n")
    dims = rest[:line_end].decode().split()
    h, w = int(dims[1]), int(dims[3])
    pos = line_end + 1
    out = np.zeros((h, w, 4), dtype=np.uint8)
    buf = rest
    for y in range(h):
        if w >= 8 and w < 32768 and buf[pos] == 2 and buf[pos + 1] == 2 and buf[pos + 2] < 128:
            pos += 4
            for c in range(4):
                x = 0
                while x < w:
                    n = buf[pos]
                    pos += 1
                    if n > 128:
                        n -= 128
                        out[y, x:x + n, c] = buf[pos]
                        pos += 1
                    else:
                        out[y, x:x + n, c] = np.frombuffer(buf[pos:pos + n], dtype=np.uint8)
                        pos += n
                    x += n
        else:
            out[y] = np.frombuffer(buf[pos:pos + w * 4], dtype=np.uint8).reshape(w, 4)
            pos += w * 4
    e = out[..., 3].astype(np.int32)
    scale = np.where(e > 0, np.ldexp(1.0, e - 136), 0.0)
    rgb = out[..., :3].astype(np.float64) * scale[..., None]
    return header, rgb


def write_hdr(path, header, rgb):
    h, w, _ = rgb.shape
    m = rgb.max(axis=2)
    mant, ex = np.frexp(m)
    scale = np.where(m > 1e-32, mant * 256.0 / np.maximum(m, 1e-32), 0.0)
    rgbe = np.zeros((h, w, 4), dtype=np.uint8)
    rgbe[..., :3] = np.clip(rgb * scale[..., None], 0, 255).astype(np.uint8)
    rgbe[..., 3] = np.where(m > 1e-32, ex + 128, 0).astype(np.uint8)
    lines = [l for l in header.strip().split("\n") if l.startswith("#?") or l.startswith("FORMAT")]
    head = "\n".join(lines) + "\n\n" + f"-Y {h} +X {w}\n"
    path.write_bytes(head.encode("ascii") + rgbe.tobytes())


def main():
    for src in sorted(ROOT.rglob("*_2k.*")):
        if src.suffix not in (".jpg", ".png", ".hdr"):
            continue
        dst = src.with_name(src.name.replace("_2k.", "_1k."))
        if src.suffix == ".hdr":
            header, rgb = read_hdr(src)
            h, w, _ = rgb.shape
            half = rgb[: h // 2 * 2, : w // 2 * 2].reshape(h // 2, 2, w // 2, 2, 3).mean(axis=(1, 3))
            write_hdr(dst, header, half)
        else:
            im = Image.open(src)
            im.resize((im.width // 2, im.height // 2), Image.LANCZOS).save(dst, quality=92)
        print(f"{dst.relative_to(ROOT.parent)}  {dst.stat().st_size / 1e6:.1f} MB")


if __name__ == "__main__":
    main()
