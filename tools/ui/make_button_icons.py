#!/usr/bin/env python3
"""The stance buttons' pictures, made here (no outside art), one soldier in a helmet drawn the same
way in each: leaning (his body bent hard to one side from the hips, a curved arrow over him the way
he leans; the lean buttons), down on one knee with the rifle up (crouch) and lying flat aiming
(prone); and a closed fist (the fists button: the weapon put away). Also the extra buttons that
had only shapes drawn in code: an eye (first or third person view), an eye in a turning arrow
(free look), an energy drink can (boost) and a falcon seen from below. Two styles as the
other button pictures: the thin outline (assets/ui/icons_line) and the flat white (assets/ui/icons),
each 256 px, white on clear; the left one is the right one mirrored.

    python3 tools/ui/make_button_icons.py <repo root>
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


def fist() -> tuple:
    """A closed fist seen from the back of the hand, knuckles up, the wrist below: the shape, and
    the lines between the fingers and round the thumb (cut out of the flat one, drawn in the thin)."""
    m = Image.new("L", (BIG, BIG), 0)
    d = ImageDraw.Draw(m)
    # Four knuckles in a slight arch, the folded fingers under them, the back of the hand.
    for i, (x, y) in enumerate([(300, 300), (430, 260), (560, 270), (680, 320)]):
        d.rounded_rectangle((x - 70, y - 20, x + 70, y + 250), 70, fill=255)
    d.rounded_rectangle((240, 380, 760, 700), 90, fill=255)
    # The thumb folded across the front of the fingers, from the left.
    d.rounded_rectangle((170, 450, 560, 590), 70, fill=255)
    # The wrist and the cuff of the sleeve.
    d.rectangle((340, 650, 660, 900), fill=255)
    d.rounded_rectangle((300, 820, 700, 930), 30, fill=255)
    lines = Image.new("L", (BIG, BIG), 0)
    e = ImageDraw.Draw(lines)
    for x, y0 in [(365, 280), (495, 265), (620, 295)]:
        e.line([(x, y0 + 40), (x, 440)], fill=255, width=LINE)
    e.rounded_rectangle((170, 450, 560, 590), 70, outline=255, width=LINE)
    e.line([(340, 815), (660, 815)], fill=255, width=LINE)
    return m, lines


def eye(m: Image.Image, cx: float, cy: float, w: float, h: float) -> None:
    """An eye: a pointed almond (two arcs) with a round pupil, cut out of the mask's white."""
    d = ImageDraw.Draw(m)
    # The almond: the part shared by two big circles, one above and one below.
    r = (w * w / 4 + h * h / 4) / h
    top = Image.new("L", m.size, 0)
    ImageDraw.Draw(top).ellipse((cx - r, cy + h / 2 - 2 * r, cx + r, cy + h / 2), fill=255)
    bot = Image.new("L", m.size, 0)
    ImageDraw.Draw(bot).ellipse((cx - r, cy - h / 2, cx + r, cy - h / 2 + 2 * r), fill=255)
    m.paste(ImageChops.lighter(m, ImageChops.darker(top, bot)))
    d.ellipse((cx - h * 0.3, cy - h * 0.3, cx + h * 0.3, cy + h * 0.3), fill=0)
    d.ellipse((cx - h * 0.15, cy - h * 0.15, cx + h * 0.15, cy + h * 0.15), fill=255)


def view_eye() -> Image.Image:
    """The view button: an eye over a small soldier's head and shoulders (seen from behind)."""
    m = Image.new("L", (BIG, BIG), 0)
    eye(m, 512, 380, 820, 420)
    d = ImageDraw.Draw(m)
    d.ellipse((440, 640, 584, 784), fill=255)
    d.pieslice((330, 780, 694, 1060), 180, 360, fill=255)
    return m


def look_eye() -> tuple:
    """The free look button: an eye, and an arrow turning round it (kept apart: drawn solid)."""
    m = Image.new("L", (BIG, BIG), 0)
    eye(m, 512, 512, 560, 290)
    arrow_m = Image.new("L", (BIG, BIG), 0)
    d = ImageDraw.Draw(arrow_m)
    d.arc((90, 90, 934, 934), 200, 490, fill=255, width=64)
    a1 = math.radians(130)
    end = (512 + 390 * math.cos(a1), 512 + 390 * math.sin(a1))
    t = math.radians(130 + 90)
    fwd = (math.cos(t), math.sin(t))
    side = (-fwd[1], fwd[0])
    d.polygon([(end[0] + fwd[0] * 130, end[1] + fwd[1] * 130), (end[0] + side[0] * 95, end[1] + side[1] * 95),
               (end[0] - side[0] * 95, end[1] - side[1] * 95)], fill=255)
    return m, arrow_m


def can() -> Image.Image:
    """The boost button: an energy drink can, a lightning bolt cut out of its side."""
    m = Image.new("L", (BIG, BIG), 0)
    d = ImageDraw.Draw(m)
    d.rounded_rectangle((330, 200, 694, 900), 70, fill=255)
    d.rectangle((370, 150, 654, 230), fill=255)
    d.rounded_rectangle((350, 120, 674, 170), 20, fill=255)
    d.polygon([(560, 330), (420, 580), (510, 580), (460, 780), (610, 500), (520, 500), (580, 330)], fill=0)
    return m


def falcon() -> Image.Image:
    """The falcon button: the bird seen from below, long pointed wings swept back."""
    m = Image.new("L", (BIG, BIG), 0)
    d = ImageDraw.Draw(m)
    pts = [(0, -0.42), (0.12, -0.2), (0.45, -0.22), (0.98, 0.08), (0.4, 0.06), (0.12, 0.12), (0.16, 0.5),
           (-0.16, 0.5), (-0.12, 0.12), (-0.4, 0.06), (-0.98, 0.08), (-0.45, -0.22), (-0.12, -0.2)]
    d.polygon([(512 + x * 470, 512 + y * 470) for x, y in pts], fill=255)
    # Thickened, so the thin wings stay whole at a button's size.
    return m.filter(ImageFilter.MaxFilter(31))


def outline(mask: Image.Image) -> Image.Image:
    """The shape's edge alone, LINE wide (the shape less itself shrunk)."""
    inner = mask.filter(ImageFilter.MinFilter(LINE | 1))
    return ImageChops.subtract(mask, inner)


def make(style: str, figure: str = "lean") -> Image.Image:
    if figure == "kneel":
        soldier, solid = kneeling(), None
    elif figure == "lie":
        soldier, solid = lying(), None
    elif figure == "look":
        shape, turn = look_eye()
        return _square(ImageChops.lighter(outline(shape) if style == "line" else shape, turn))
    elif figure == "falcon":
        # Too slender to draw round its edge: filled in both styles (as the arrows).
        return _square(falcon())
    elif figure in ("view", "boost"):
        # Flat shapes with holes (the pupil, the bolt): the thin style draws their edges.
        shape = view_eye() if figure == "view" else can()
        return _square(outline(shape) if style == "line" else shape)
    elif figure == "fist":
        shape, lines = fist()
        if style == "line":
            return _square(ImageChops.lighter(outline(shape), lines))
        return _square(ImageChops.subtract(shape, lines.filter(ImageFilter.MaxFilter(9))))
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
    return _square(alpha)


def _square(alpha: Image.Image) -> Image.Image:
    """White, the given shape as its alpha, centred in the square with the same margin as the
    other button pictures, made OUT across."""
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
        make(style, "fist").save(out / "btn_fist.png")
        for fig in ("view", "look", "boost", "falcon"):
            make(style, fig).save(out / ("btn_%s.png" % fig))
        print("made", out, "btn_peek_right, btn_peek_left, btn_kneel, btn_lie, btn_fist, btn_view, btn_look, btn_boost, btn_falcon")


if __name__ == "__main__":
    main()
