"""sheet.py out.jpg cols width [crop=x,y,w,h in shares] pics... : a contact sheet"""
import os, struct, subprocess, sys, tempfile
out, cols, width = sys.argv[1], int(sys.argv[2]), int(sys.argv[3])
rest = sys.argv[4:]
crop = None
if rest[0].startswith("crop="):
    crop = [float(x) for x in rest.pop(0)[5:].split(",")]
tiles = []
with tempfile.TemporaryDirectory() as d:
    for i, p in enumerate(rest):
        b = os.path.join(d, "%d.bmp" % i)
        w = int(width / crop[2]) if crop else width
        subprocess.run(["sips", "--resampleWidth", str(w), "-s", "format", "bmp", p, "--out", b], stdout=subprocess.DEVNULL, stderr=subprocess.DEVNULL)
        r = open(b, "rb").read()
        off, = struct.unpack("<I", r[10:14]); W, H = struct.unpack("<ii", r[18:26]); bpp, = struct.unpack("<H", r[28:30])
        n = bpp // 8; row = (W * n + 3) & ~3; up = H > 0; H = abs(H)
        rows = [r[off + row * y: off + row * y + W * n] for y in range(H)]
        if up: rows.reverse()
        if n == 4: rows = [bytes(b for k in range(0, len(q), 4) for b in q[k:k+3]) for q in rows]
        if crop:
            x0, y0 = int(crop[0] * W), int(crop[1] * H); h = int(crop[3] * H)
            rows = [q[x0 * 3:(x0 + width) * 3] for q in rows[y0:y0 + h]]
        rows = [q.ljust(width * 3, b"\0") for q in rows]
        tiles.append(rows)
    h = max(len(t) for t in tiles)
    sheet = []
    for i in range(0, len(tiles), cols):
        line = tiles[i:i + cols]
        for y in range(h):
            sheet.append(b"".join((t[y] if y < len(t) else b"\0" * width * 3) for t in line).ljust(cols * width * 3, b"\xff"))
    W, H = cols * width, len(sheet); pad = b"\0" * ((-W * 3) % 4)
    b = os.path.join(d, "out.bmp")
    with open(b, "wb") as f:
        f.write(b"BM" + struct.pack("<IHHI", 54 + (W * 3 + len(pad)) * H, 0, 0, 54) + struct.pack("<IiiHHIIiiII", 40, W, H, 1, 24, 0, 0, 2835, 2835, 0, 0))
        for q in reversed(sheet): f.write(q + pad)
    subprocess.run(["sips", "-s", "format", "jpeg", "-s", "formatOptions", "85", b, "--out", out], stdout=subprocess.DEVNULL)
