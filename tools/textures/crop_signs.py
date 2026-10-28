#!/usr/bin/env python3
"""The owner's shop signs (assets/ui/street/sign_shop_NN.jpg, a sign on its wall) cut to the board
alone (sign_NN.jpg, 512 wide), for hanging on the shop fronts. (Signs 3 and 10 are the owner's
second takes, Arabic only: the first had English on them.) The boxes are by eye, as shares of
the picture: (left, top, right, bottom).

    python3 -I tools/textures/crop_signs.py assets/ui/street
"""
import os
import sys

from PIL import Image

BOXES = {
    1: (0.22, 0.08, 0.77, 0.46), 2: (0.15, 0.21, 0.84, 0.67), 3: (0.105, 0.23, 0.905, 0.72),
    4: (0.15, 0.12, 0.85, 0.60), 5: (0.23, 0.16, 0.775, 0.74), 6: (0.15, 0.14, 0.84, 0.87),
    7: (0.125, 0.09, 0.87, 0.82), 8: (0.11, 0.19, 0.89, 0.75), 9: (0.175, 0.16, 0.83, 0.84),
    10: (0.11, 0.14, 0.945, 0.61),
}


def main():
    d = sys.argv[1]
    for n, (l, t, r, b) in BOXES.items():
        src = os.path.join(d, "sign_shop_%02d.jpg" % n)
        im = Image.open(src)
        w, h = im.size
        board = im.crop((int(l * w), int(t * h), int(r * w), int(b * h)))
        board = board.resize((512, max(int(512 * board.height / board.width), 1)), Image.LANCZOS)
        board.save(os.path.join(d, "sign_%02d.jpg" % n), quality=90)
        print(n, board.size)


if __name__ == "__main__":
    main()
