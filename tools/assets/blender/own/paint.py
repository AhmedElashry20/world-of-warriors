"""The painted half of our own models: one picture sheet drawn in layers (colour, where the paint shows,
roughness, metal, glow, height), all with the same strokes, saved as the three maps a model's shader
reads: <name>_diff (colour, alpha = painted by the car's colour), <name>_mre (glow, roughness,
metal) and <name>_nor (normals worked out of the height)."""
import numpy as np
from PIL import Image, ImageDraw, ImageFilter, ImageFont

SS = 2


class Sheet:
    def __init__(self, size=2048, col=(128, 128, 128), rough=0.6, metal=0.0):
        self.size = size
        n = size * SS
        self.im = {"col": Image.new("RGB", (n, n), col), "paint": Image.new("L", (n, n), 0),
                   "rough": Image.new("L", (n, n), int(rough * 255)), "metal": Image.new("L", (n, n), int(metal * 255)),
                   "glow": Image.new("L", (n, n), 0), "h": Image.new("L", (n, n), 128)}
        self.d = {k: ImageDraw.Draw(v) for k, v in self.im.items()}

    @staticmethod
    def _v(k, v):
        if k == "col":
            return tuple(int(c) for c in v)
        if k == "h":
            return int(max(0, min(255, 128 + v)))
        return int(max(0.0, min(1.0, v)) * 255)

    def poly(self, pts, **lay):
        p = [(x * SS, y * SS) for x, y in pts]
        for k, v in lay.items():
            self.d[k].polygon(p, fill=self._v(k, v))

    def rect(self, x0, y0, x1, y1, r=0, **lay):
        x0, x1 = sorted((x0, x1))
        y0, y1 = sorted((y0, y1))
        for k, v in lay.items():
            self.d[k].rounded_rectangle([x0 * SS, y0 * SS, x1 * SS - 1, y1 * SS - 1], r * SS, fill=self._v(k, v))

    def line(self, pts, w, **lay):
        p = [(x * SS, y * SS) for x, y in pts]
        for k, v in lay.items():
            self.d[k].line(p, fill=self._v(k, v), width=max(1, int(round(w * SS))), joint="curve")

    def disc(self, x, y, r, r1=None, **lay):
        r1 = r if r1 is None else r1
        for k, v in lay.items():
            self.d[k].ellipse([(x - r) * SS, (y - r1) * SS, (x + r) * SS, (y + r1) * SS], fill=self._v(k, v))

    def text(self, x, y, s, size, font, anchor="mm", **lay):
        f = ImageFont.truetype(font, int(size * SS))
        for k, v in lay.items():
            self.d[k].text((x * SS, y * SS), s, font=f, fill=self._v(k, v), anchor=anchor)

    def noise(self, x0, y0, x1, y1, amount, scale=1, seed=0, layer="col"):
        """Grain over a rect: `amount` in 0..255, `scale` px a grain."""
        rng = np.random.default_rng(seed)
        b = (int(x0 * SS), int(y0 * SS), int(x1 * SS), int(y1 * SS))
        w, h = b[2] - b[0], b[3] - b[1]
        g = rng.normal(0, 1, (max(2, int(h / SS / scale)), max(2, int(w / SS / scale)))).astype(np.float32)
        g = np.asarray(Image.fromarray(g).resize((w, h), Image.BICUBIC))
        a = np.asarray(self.im[layer].crop(b)).astype(np.float32)
        a = a + (g[..., None] if a.ndim == 3 else g) * amount
        self.im[layer].paste(Image.fromarray(np.clip(a, 0, 255).astype(np.uint8)), b[:2])

    def shade_down(self, x0, y0, x1, y1, top, bottom, layer="col"):
        """Multiplied from `top` at y0 to `bottom` at y1."""
        b = (int(x0 * SS), int(y0 * SS), int(x1 * SS), int(y1 * SS))
        a = np.asarray(self.im[layer].crop(b)).astype(np.float32)
        k = np.linspace(top, bottom, a.shape[0], dtype=np.float32).reshape([-1] + [1] * (a.ndim - 1))
        self.im[layer].paste(Image.fromarray(np.clip(a * k, 0, 255).astype(np.uint8)), b[:2])

    def save(self, base, small=1024, strength=3.0):
        n = self.size
        def down(k, size):
            return self.im[k].resize((size, size), Image.BOX if self.size * SS % size == 0 else Image.LANCZOS)
        for size, tag in ((n, "2k" if n == 2048 else "1k"), (n // 2, "1k" if n == 2048 else "512")):
            d = down("col", size).convert("RGBA")
            d.putalpha(down("paint", size))
            d.save(f"{base}_diff_{tag}.png", optimize=True)
        Image.merge("RGB", [down(k, small) for k in ("glow", "rough", "metal")]).save(f"{base}_mre_1k.png", optimize=True)
        h = np.asarray(self.im["h"].filter(ImageFilter.GaussianBlur(SS * 0.8)).resize((n, n), Image.BOX)).astype(np.float32) / 255
        gx = (np.roll(h, -1, 1) - np.roll(h, 1, 1)) * strength
        gy = (np.roll(h, -1, 0) - np.roll(h, 1, 0)) * strength
        nn = np.stack([-gx, gy, np.ones_like(h)], -1)
        nn /= np.linalg.norm(nn, axis=-1, keepdims=True)
        im = Image.fromarray(((nn * 0.5 + 0.5) * 255).round().astype(np.uint8))
        im.resize((small, small), Image.BOX).save(f"{base}_nor_1k.png", optimize=True)
