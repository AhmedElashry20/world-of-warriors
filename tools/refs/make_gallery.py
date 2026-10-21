"""Build a reference gallery page (HTML + downsized JPEGs) from refs/ and refs/SOURCES.md.

    python3 tools/refs/make_gallery.py <out_dir>

Writes <out_dir>/index.html and <out_dir>/img/<key>/<file>.jpg (900 px wide) with each image's
author and licence under it. Only reads the images; the page is for the owner to choose a style.
"""
import html
import re
import sys
from pathlib import Path

from PIL import Image

ROOT = Path(__file__).resolve().parents[2]
REFS = ROOT / "refs"

TITLES = {
    "town_najdi": "بلدة نجدية (الدرعية)", "town_hijazi": "بلدة حجازية (جدة البلد)", "town_shami": "مدينة شامية (دمشق القديمة)",
    "town_egypt_rural": "قرية مصرية", "men_thobe": "الثوب", "men_shemagh": "الشماغ والكوفية", "men_galabeya": "الجلابية",
    "men_bedouin": "البدو", "women_abaya": "العباية", "place_souq": "سوق (خان الخليلي)", "place_oasis": "واحة (الأحساء)",
    "place_fort": "قلعة (المصمك)", "place_pyramids": "الأهرامات", "place_luxor": "معبد الأقصر", "place_dubai": "دبي",
    "town_najdi_more": "عمارة نجدية (الطريف، أشيقر)", "town_hijazi_roshan": "رواشين جدة", "men_agal": "الغترة والعقال",
    "men_bisht": "البشت (المشلح)",
}


def parse_sources():
    rows = {}
    key = None
    for line in (REFS / "SOURCES.md").read_text().splitlines():
        m = re.match(r"## (\w+): (?:Category|Search):(.+)", line)
        if m:
            key = m.group(1)
            rows[key] = {"category": m.group(2), "items": []}
            continue
        m = re.match(r"\| `([^`]+)` \| (.*?) \| (.*?) \| (\S+)", line)
        if m and key:
            lic = re.sub(r"\[([^\]]+)\]\([^)]+\)", r"\1", m.group(3))
            rows[key]["items"].append({"file": m.group(1), "author": m.group(2), "licence": lic, "source": m.group(4)})
    return rows


def main():
    out = Path(sys.argv[1])
    (out / "img").mkdir(parents=True, exist_ok=True)
    rows = parse_sources()
    sections = []
    for key, data in rows.items():
        cards = []
        for it in data["items"]:
            src = REFS / it["file"]
            if not src.exists():
                continue
            dst = out / "img" / (Path(it["file"]).with_suffix(".jpg"))
            dst.parent.mkdir(parents=True, exist_ok=True)
            im = Image.open(src).convert("RGB")
            im.thumbnail((900, 900))
            im.save(dst, quality=82)
            cards.append(
                f'<figure><a href="{html.escape(it["source"])}"><img loading="lazy" src="img/{html.escape(str(Path(it["file"]).with_suffix(".jpg")))}" '
                f'alt="{html.escape(TITLES.get(key, key))}"></a><figcaption dir="ltr">{html.escape(it["author"][:80])} · {html.escape(it["licence"])}</figcaption></figure>')
        sections.append(f'<section id="{key}"><h2>{html.escape(TITLES.get(key, key))}</h2>'
                        f'<p class="cat" dir="ltr">Category:{html.escape(data["category"])}</p><div class="grid">{"".join(cards)}</div></section>')
    (out / "sections.html").write_text("\n".join(sections))
    print(f"{len(sections)} sections")


if __name__ == "__main__":
    main()
