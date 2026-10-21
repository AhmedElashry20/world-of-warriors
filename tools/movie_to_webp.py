"""Turn a Godot Movie Maker PNG sequence into an animated WebP.

    python3 tools/movie_to_webp.py <frames_dir> <first> <count> <out.webp> [width] [fps]

Frames are named f00000001.png ... (Godot's --write-movie <dir>/f.png). Only data is read.
"""
import sys
from pathlib import Path

from PIL import Image


def main():
    src, first, count, out = Path(sys.argv[1]), int(sys.argv[2]), int(sys.argv[3]), sys.argv[4]
    width = int(sys.argv[5]) if len(sys.argv) > 5 else 640
    fps = int(sys.argv[6]) if len(sys.argv) > 6 else 30
    frames = []
    for i in range(first, first + count):
        p = src / f"f{i:08d}.png"
        if not p.exists():
            break
        im = Image.open(p).convert("RGB")
        frames.append(im.resize((width, int(im.height * width / im.width)), Image.LANCZOS))
    frames[0].save(out, save_all=True, append_images=frames[1:], duration=int(1000 / fps), loop=0, quality=72, method=4)
    print(f"{len(frames)} frames -> {out}")


if __name__ == "__main__":
    main()
