#!/usr/bin/env python3
"""Joins the opening film's shots (tools/film/shoot.sh) into the film, with its look, its words and its sound.

  cut.py <dir of the shots> <out dir> [--fast]

Writes  film_ar.mp4       1920x1080, the words in Arabic on the picture (to be sent and shown)
        opening.ogv       1280x536, no words on it, Theora and Vorbis (the game plays it: scenes/boot/intro.gd
                          writes the words over it in the player's language)
        opening.json      the words' times, for the game
Needs numpy, Pillow with raqm, and an ffmpeg with libtheora (FFMPEG)."""
import glob, json, os, subprocess, sys
import numpy as np
from PIL import Image, ImageDraw, ImageFilter, ImageFont

HERE = os.path.dirname(os.path.abspath(__file__))
GAME = os.path.join(HERE, "..", "..")
FFMPEG = os.environ.get("FFMPEG", "ffmpeg")
FPS = 24
W, H, PIC_H = 1920, 1080, 804

# In the film's order: the shot, its place (a plate at its foot), its words. A word: seconds into the shot, for
# how long, who, and its key in localization/strings.csv; `radio`: heard over the radio.
# `gain`: the print's light, [seconds, how much] by [seconds, how much].
CUT = [
    {"name": "wake", "place": "film.place_riyadh", "lines": [{"at": 2.1, "for": 2.6, "who": "story.who.salem", "say": "film.l1", "radio": True}]},
    {"name": "file", "place": "film.place_baghdad", "lines": [{"at": 1.0, "for": 2.6, "who": "", "say": "film.l2", "radio": True}]},
    {"name": "neon", "place": "film.place_dubai", "lines": [{"at": 0.8, "for": 2.2, "who": "", "say": "film.l3", "radio": True}]},
    {"name": "cairo", "place": "film.place_cairo", "lines": [{"at": 0.8, "for": 2.2, "who": "", "say": "film.l4", "radio": True}]},
    {"name": "convoy", "place": "", "lines": [{"at": 0.7, "for": 2.4, "who": "story.who.rashid", "say": "film.l5", "radio": True}]},
    {"name": "face", "gain": [[0, 0.8], [1.88, 0.8], [1.92, 0.36], [9, 0.3]], "place": "film.place_damascus", "lines": [{"at": 0.5, "for": 1.5, "who": "story.who.salem", "say": "film.l6", "radio": True}]},
    {"name": "blackout", "gain": [[0, 1.0], [3.56, 1.0], [3.66, 0.6], [9, 0.5]], "place": "", "lines": []},
    {"name": "fire", "place": "", "lines": []},
    {"name": "blast", "place": "", "lines": []},
    {"name": "door", "place": "", "lines": [{"at": 0.6, "for": 2.6, "who": "story.who.rashid", "say": "film.l7", "radio": False}]},
    {"name": "dawn", "place": "", "lines": [{"at": 1.4, "for": 2.8, "who": "story.who.salem", "say": "film.l8", "radio": True}]},
    {"name": "title", "place": "", "lines": []},
]
TITLE = 4.2


def strings():
    import csv
    return {r[0]: r for r in csv.reader(open(os.path.join(GAME, "localization", "strings.csv"), encoding="utf8")) if r}


def picture(path, i, dark=0.0, gain=1.0):
    im = Image.open(path).convert("RGB")
    # A whole 16 : 9 picture gives its middle; one drawn as wide as the film is taken as it is.
    high = H if im.width / im.height < 2 else PIC_H
    if im.size != (W, high):
        im = im.resize((W, high), Image.LANCZOS)
    y = (high - PIC_H) // 2
    x = np.asarray(im.crop((0, y, W, y + PIC_H))).astype(np.float32) / 255
    if gain != 1.0:
        x *= gain
    # The lens: what is bright spreads a little, warm; the corners fall off.
    small = Image.fromarray((np.clip(x - 0.62, 0, 1) * 2.6 * 255).clip(0, 255).astype(np.uint8)).resize((W // 4, PIC_H // 4), Image.BILINEAR)
    halo = np.asarray(small.filter(ImageFilter.GaussianBlur(9)).resize((W, PIC_H), Image.BILINEAR)).astype(np.float32) / 255
    x = 1 - (1 - x) * (1 - halo * np.array([0.42, 0.32, 0.24], np.float32))
    x *= VIGNETTE
    # The print: a little more contrast, cool in the shade and warm in the light; its grain.
    x = np.clip(x, 0, 1)
    x = x + (x * x * (3 - 2 * x) - x) * 0.28
    lum = x.mean(2, keepdims=True)
    x += (0.5 - lum) * np.array([-0.012, 0.0, 0.02], np.float32)
    grain = GRAIN[(i * 37) % 200:, (i * 53) % 200:][:PIC_H, :W, None]
    x += grain * 0.022 * (1.1 - lum)
    return np.clip(x * (1 - dark), 0, 1)


yy, xx = np.mgrid[-1:1:PIC_H * 1j, -1:1:W * 1j].astype(np.float32)
VIGNETTE = (1 - 0.34 * np.clip((xx ** 2 * 0.75 + yy ** 2 * 0.6), 0, 1.4) ** 1.5)[:, :, None]
GRAIN = np.asarray(Image.fromarray((np.random.default_rng(3).standard_normal((PIC_H + 200, W + 200)) * 40 + 128).clip(0, 255).astype(np.uint8)).filter(ImageFilter.GaussianBlur(0.6))).astype(np.float32) / 40 - 3.2


def font(size, bold=True):
    return ImageFont.truetype(os.path.join(GAME, "assets", "fonts", "IBMPlexSansArabic-%s.ttf" % ("Bold" if bold else "Regular")), size)


def words(frame, text, y, size, alpha, bold=True, colour=(255, 255, 255), x=None):
    if alpha <= 0.01 or not text:
        return
    layer = Image.new("RGBA", frame.size, (0, 0, 0, 0))
    d = ImageDraw.Draw(layer)
    f = font(size, bold)
    kw = {"font": f, "direction": "rtl", "language": "ar"}
    wide = d.textlength(text, **kw)
    left = (W - wide) / 2 if x is None else x - wide
    d.text((left + 2, y + 2), text, fill=(0, 0, 0, int(190 * alpha)), **kw)
    d.text((left, y), text, fill=colour + (int(255 * alpha),), **kw)
    frame.paste(Image.alpha_composite(frame.convert("RGBA"), layer).convert("RGB"))


def fade(t, start, length, ease=0.3):
    return max(0.0, min(1.0, (t - start) / ease, (start + length - t) / ease))


def main():
    src, out = sys.argv[1], sys.argv[2]
    fast = "--fast" in sys.argv
    os.makedirs(out, exist_ok=True)
    s = strings()
    cut, at = [], 0.0
    for shot in CUT:
        pics = sorted(glob.glob(os.path.join(src, shot["name"], "*.jpg")))
        if shot["name"] != "title" and not pics:
            print("no pictures of", shot["name"])
            continue
        length = TITLE if shot["name"] == "title" else len(pics) / FPS
        cut.append({**shot, "pics": pics, "start": at, "length": length})
        at += length
    bangs = []
    for c in cut:
        log = os.path.join(src, c["name"], "bangs.json")
        if os.path.exists(log):
            bangs += [[k, c["start"] + t, p] for k, t, p in json.load(open(log))]
    json.dump({"total": at, "bangs": bangs, "shots": [{k: c[k] for k in ("name", "start", "length", "lines", "place")} for c in cut]},
              open(os.path.join(out, "cut.json"), "w"), indent=1)
    subprocess.run([sys.executable, os.path.join(HERE, "make_sound.py"), os.path.join(out, "cut.json"), os.path.join(out, "film.wav")], check=True)
    raw = ["-f", "rawvideo", "-pix_fmt", "rgb24", "-r", str(FPS)]
    full = subprocess.Popen([FFMPEG, "-y", "-loglevel", "error", *raw, "-s", "%dx%d" % (W, H), "-i", "-", "-i", os.path.join(out, "film.wav"), "-c:v", "libx264",
                             "-preset", "medium", "-crf", "19", "-pix_fmt", "yuv420p", "-c:a", "aac", "-b:a", "192k", "-movflags", "+faststart", "-shortest", os.path.join(out, "film_ar.mp4")], stdin=subprocess.PIPE)
    game = subprocess.Popen([FFMPEG, "-y", "-loglevel", "error", *raw, "-s", "%dx%d" % (W, PIC_H), "-i", "-", "-i", os.path.join(out, "film.wav"), "-vf", "scale=1280:536:flags=lanczos,hqdn3d=1.2:1.2:4:4",
                             "-c:v", "libtheora", "-q:v", "5", "-g", "96", "-c:a", "libvorbis", "-q:a", "4", "-shortest", os.path.join(out, "opening.ogv")], stdin=subprocess.PIPE)
    path = os.path.join(GAME, "assets/ui/art", "logo_game.png")
    logo = Image.open(path).convert("RGBA") if os.path.exists(path) else None
    n, last = 0, None
    for c in cut:
        for i in range(round(c["length"] * FPS)):
            t = i / FPS
            if c["name"] == "title":
                # The dawn goes on, dimmed, under the name.
                x = last * max(0.0, 1.0 - t / 1.1) ** 1.5 if last is not None else np.zeros((PIC_H, W, 3), np.float32)
            else:
                x = picture(c["pics"][i], n, max(0.0, 1.0 - n / FPS / 1.2) if n < 2 * FPS else 0.0,
                            float(np.interp(t, *zip(*c["gain"]))) if "gain" in c else 1.0)
                last = x
            clean = (x * 255).astype(np.uint8)
            frame = Image.new("RGB", (W, H))
            frame.paste(Image.fromarray(clean), (0, (H - PIC_H) // 2))
            if c["place"]:
                words(frame, s[c["place"]][2], H - 260, 40, fade(t, 0.3, min(2.6, c["length"] - 0.3)), True, x=W - 110)
            for l in c["lines"]:
                who = s[l["who"]][2] + ": " if l["who"] else ""
                words(frame, who + s[l["say"]][2], H - 116, 44, fade(t, l["at"], l["for"], 0.15), False)
            if c["name"] == "title":
                a = min(1.0, max(0.0, t - 0.15) / 0.5) * min(1.0, (TITLE - t) / 0.8)
                name_card(frame, logo, a, t, s)
                clean = np.asarray(frame.crop((0, (H - PIC_H) // 2, W, (H + PIC_H) // 2)))
            full.stdin.write(frame.tobytes())
            game.stdin.write(clean.tobytes())
            n += 1
    for p in (full, game):
        p.stdin.close()
        p.wait()
    json.dump([{"at": round(c["start"] + l["at"], 2), "for": l["for"], "who": l["who"], "say": l["say"]} for c in cut for l in c["lines"]]
              + [{"at": round(c["start"] + 0.3, 2), "for": round(min(2.6, c["length"] - 0.3), 2), "place": c["place"]} for c in cut if c["place"]],
              open(os.path.join(out, "opening.json"), "w"), indent=1)
    for f in ("film_ar.mp4", "opening.ogv"):
        print(f, round(os.path.getsize(os.path.join(out, f)) / 1e6, 1), "MB", round(at, 2), "s")


def name_card(frame, logo, a, t, s):
    if logo is None:
        words(frame, s["game.title"][2], H // 2 - 90, 130, a)
        return
    k = 0.96 + 0.04 * min(1.0, t / 3.5)
    size = (int(logo.width * 620 / logo.height * k), int(620 * k))
    im = logo.resize(size, Image.LANCZOS)
    im.putalpha(Image.fromarray((np.asarray(im.split()[3]) * a).astype(np.uint8)))
    frame.paste(im, ((W - size[0]) // 2, (H - size[1]) // 2), im)


main()
