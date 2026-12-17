from itertools import combinations
from pathlib import Path
from PIL import Image, ImageChops
import re

shots = Path("shots")
log = (shots / "results.txt").read_text()
images = []
for city in ("riyadh", "cairo", "damascus"):
    counts = []
    for stage in ("before", "after"):
        counts.append(int(re.search(f"CITY {city} {stage} draws=([0-9]+)", log)[1]))
        im = Image.open(shots / f"{city}_{stage}.png").convert("RGB")
        assert len(im.getcolors(im.width * im.height)) > 500
    assert counts[0] == counts[1] > 0
    images.append(im)
for a, b in combinations(images, 2):
    changed = sum(max(rgb) > 10 for rgb in ImageChops.difference(a, b).getdata())
    print("CITY different pixels", changed)
    assert changed > 1000

lineup = re.findall(r"CITY lineup (?:before|after) draws=(\d+) materials=(\d+)", log)
assert len(lineup) == 2 and lineup[0][0] == lineup[1][0] and lineup[1][1] == "1"
