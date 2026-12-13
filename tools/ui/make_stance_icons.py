#!/usr/bin/env python3
"""The stance buttons' pictures, made here (no outside art), one soldier in a helmet drawn the same
way in each: leaning (his body bent hard to one side from the hips, a curved arrow over him the way
he leans; the lean buttons), down on one knee with the rifle up (crouch) and lying flat aiming
(prone). Two styles as the
other button pictures: the thin outline (assets/ui/icons_line) and the flat white (assets/ui/icons),
each 256 px, white on clear; the left one is the right one mirrored.

    python3 tools/ui/make_stance_icons.py <repo root>
"""
import math
import sys
from pathlib import Path

from PIL import Image, ImageChops, ImageDraw, ImageFilter

BIG = 1024          # drawn large, then made 256 (smooth edges)
OUT = 256
LINE = 58          # the outline's width at BIG: thick enough to stay whole at a button's size on a phone


def rot(p, centre, deg):
    a = math.radians(deg)
    x, y = p[0] - centre[0], p[1] - centre[1]
    return (centre[0] + x * math.cos(a) - y * math.sin(a), centre[1] + x * math.sin(a) + y * math.cos(a))


def silhouette() -> Image.Image:
    """The soldier leaning right, filled white (a mask)."""
    m = Image.new("L", (BIG, BIG), 0)
    d = ImageDraw.Draw(m)
    hip = (430, 700)
    tilt = 32
    # Legs: two, a little apart, standing upright.
    d.polygon([(370, 690), (505, 690), (530, 950), (360, 950)], fill=255)
    d.polygon([(445, 790), (500, 950), (390, 950)], fill=0)
    # The body, from the hips up, tilted toward the lean: a tapered block with square shoulders.
    body = [(375, 720), (485, 720), (535, 470), (515, 405), (325, 405), (310, 470)]
    d.polygon([rot(p, hip, tilt) for p in body], fill=255)
    # The arm across the chest to the rifle held up (a short block), and the rifle's line.
    arm = [(470, 470), (610, 430), (625, 480), (490, 525)]
    d.polygon([rot(p, hip, tilt) for p in arm], fill=255)
    gun = [(520, 420), (760, 395), (762, 430), (525, 458)]
    d.polygon([rot(p, hip, tilt) for p in gun], fill=255)
    # Neck and head in a helmet (a dome with a brim).
    neck = rot((420, 365), hip, tilt)
    d.ellipse((neck[0] - 45, neck[1] - 45, neck[0] + 45, neck[1] + 45), fill=255)
    head = rot((420, 290), hip, tilt)
    d.ellipse((head[0] - 78, head[1] - 82, head[0] + 78, head[1] + 82), fill=255)
    brim = [rot(p, hip, tilt) for p in [(325, 285), (520, 285), (520, 312), (325, 312)]]
    d.polygon(brim, fill=255)
    return m


def arrow() -> Image.Image:
    """A curved arrow over his head, the way he leans."""
    m = Image.new("L", (BIG, BIG), 0)
    d = ImageDraw.Draw(m)
    c = (470, 800)
    r = 740
    a0, a1 = -120, -60
    d.arc((c[0] - r, c[1] - r, c[0] + r, c[1] + r), a0, a1, fill=255, width=72)
    # The head of the arrow at the end, pointing along the arc.
    end = (c[0] + r * math.cos(math.radians(a1)), c[1] + r * math.sin(math.radians(a1)))
    t = math.radians(a1 + 90)
    fwd = (math.cos(t), math.sin(t))
    side = (-fwd[1], fwd[0])
    tip = (end[0] + fwd[0] * 150, end[1] + fwd[1] * 150)
    left = (end[0] + side[0] * 100, end[1] + side[1] * 100)
    right = (end[0] - side[0] * 100, end[1] - side[1] * 100)
    d.polygon([tip, left, right], fill=255)
    return m


def limb(d: ImageDraw.ImageDraw, pts: list, w: float) -> None:
    """A thick bent limb through the points, with round joints and ends."""
    for p, q in zip(pts, pts[1:]):
        d.line([p, q], fill=255, width=int(w))
    for p in pts:
        d.ellipse((p[0] - w / 2, p[1] - w / 2, p[0] + w / 2, p[1] + w / 2), fill=255)


def helmet(d: ImageDraw.ImageDraw, c: tuple, face: int = 1) -> None:
    """A head in a helmet: a dome, and a brim out over the face (face 1: right)."""
    d.ellipse((c[0] - 78, c[1] - 82, c[0] + 78, c[1] + 82), fill=255)
    d.polygon([(c[0] - 95 * face, c[1] - 8), (c[0] + 100 * face, c[1] - 8), (c[0] + 100 * face, c[1] + 20), (c[0] - 95 * face, c[1] + 20)], fill=255)


def kneeling() -> Image.Image:
    """Down on one knee, facing right, the rifle up at the shoulder: the crouch button."""
    m = Image.new("L", (BIG, BIG), 0)
    d = ImageDraw.Draw(m)
    # The body, a little forward into the rifle: back rounded, chest flat.
    d.polygon([(270, 420), (340, 330), (510, 320), (570, 420), (530, 620), (420, 660), (300, 640), (275, 520)], fill=255)
    helmet(d, (470, 230))
    # The front leg: thigh out level to the knee, shin down to the foot.
    limb(d, [(470, 610), (650, 630), (660, 870)], 130)
    d.polygon([(600, 840), (770, 845), (780, 905), (600, 905)], fill=255)
    # The back leg: knee on the ground, shin lying back to the toes.
    limb(d, [(370, 610), (390, 855), (170, 880)], 130)
    # The arms bent up to the rifle, held to the shoulder and out to the right.
    limb(d, [(470, 410), (570, 495), (670, 425)], 84)
    d.polygon([(500, 395), (920, 355), (922, 395), (505, 437)], fill=255)
    d.polygon([(640, 400), (680, 397), (688, 470), (650, 474)], fill=255)
    return m


def lying() -> Image.Image:
    """Lying flat on the front, facing right, propped on the elbows aiming: the prone button."""
    m = Image.new("L", (BIG, BIG), 0)
    d = ImageDraw.Draw(m)
    # The legs stretched back to the left, a little apart, and the body rising to the shoulders.
    limb(d, [(430, 590), (250, 600), (60, 590)], 84)
    limb(d, [(430, 630), (250, 670), (80, 700)], 80)
    d.polygon([(400, 560), (640, 500), (700, 560), (640, 650), (400, 670)], fill=255)
    helmet(d, (760, 470))
    # The elbow on the ground and the forearm up to the rifle, held out ahead.
    limb(d, [(610, 560), (650, 665), (780, 590)], 72)
    d.polygon([(700, 525), (1000, 505), (1002, 540), (705, 562)], fill=255)
    return m


def outline(mask: Image.Image) -> Image.Image:
    """The shape's edge alone, LINE wide (the shape less itself shrunk)."""
    inner = mask.filter(ImageFilter.MinFilter(LINE | 1))
    return ImageChops.subtract(mask, inner)


def make(style: str, figure: str = "lean") -> Image.Image:
    if figure == "kneel":
        soldier, solid = kneeling(), None
    elif figure == "lie":
        soldier, solid = lying(), None
    else:
        soldier, solid = silhouette(), arrow()
    if style == "line":
        # The arrow stays solid (a thin band): drawn round its edge it doubled into clutter.
        parts = [outline(soldier)] + ([solid] if solid else [])
    else:
        parts = [soldier] + ([solid] if solid else [])
    alpha = parts[0]
    for p in parts[1:]:
        alpha = ImageChops.lighter(alpha, p)
    # Centred in the square, with the same margin as the other button pictures.
    box = alpha.getbbox()
    side = max(box[2] - box[0], box[3] - box[1])
    pad = int(side * 0.06)
    canvas = Image.new("L", (side + 2 * pad, side + 2 * pad), 0)
    canvas.paste(alpha.crop(box), (pad + (side - (box[2] - box[0])) // 2, pad + (side - (box[3] - box[1])) // 2))
    img = Image.new("RGBA", canvas.size, (255, 255, 255, 0))
    img.putalpha(canvas)
    return img.resize((OUT, OUT), Image.LANCZOS)


def main() -> None:
    root = Path(sys.argv[1] if len(sys.argv) > 1 else ".")
    for style, folder in (("line", "icons_line"), ("flat", "icons")):
        right = make(style)
        left = right.transpose(Image.FLIP_LEFT_RIGHT)
        out = root / "assets" / "ui" / folder
        right.save(out / "btn_peek_right.png")
        left.save(out / "btn_peek_left.png")
        make(style, "kneel").save(out / "btn_kneel.png")
        make(style, "lie").save(out / "btn_lie.png")
        print("made", out, "btn_peek_right, btn_peek_left, btn_kneel, btn_lie")


if __name__ == "__main__":
    main()
