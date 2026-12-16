"""Download reference images from Wikimedia Commons for art direction (not shipped in the game).

    python3 tools/refs/fetch_commons.py

For each entry in CATEGORIES: take the first 5 image files of the category (going into its first
subcategories if it has fewer than 5 images of its own), at most 1280 px wide, into refs/<key>/.
A missing category is replaced by the closest category name Commons search finds. Title, author,
licence and source page of every image go into refs/SOURCES.md.
"""
import html
import json
import re
import ssl
import time
import urllib.error
import urllib.parse
import urllib.request
from pathlib import Path

ROOT = Path(__file__).resolve().parents[2]
OUT = ROOT / "refs"
API = "https://commons.wikimedia.org/w/api.php"
UA = {"User-Agent": "WorldOfWarriors-refs/1.0 (game art direction; contact via repository owner)"}
# A standard Commons thumbnail width: these are cached, other widths are rendered on demand and
# rate-limited.
WIDTH = 1280
PER_CATEGORY = 5
## Seconds between requests, to stay within Commons' rate limits.
PAUSE = 1.0
IMAGE_MIME = {"image/jpeg", "image/png", "image/webp"}
_CA = Path("/etc/ssl/cert.pem")
SSL = ssl.create_default_context(cafile=str(_CA)) if _CA.exists() else ssl.create_default_context()

## Requested names that were replaced by hand: the request had no images, did not exist, or
## matched a different garment.
REPLACED = {
    "town_hijazi": "Al-Balad, Jeddah (exists but holds no files)",
    "town_shami": "Old City of Damascus (does not exist; search offered a single gate)",
    "men_galabeya": "Djellabas (resolved to the Moroccan djellaba, not the Egyptian galabeya)",
}
CATEGORIES = {
    "town_najdi": "Diriyah",
    "town_hijazi": "Old Jeddah",
    "town_shami": "Ancient City of Damascus",
    "town_egypt_rural": "Villages in Egypt",
    "men_thobe": "Thawb",
    "men_shemagh": "Keffiyeh",
    "men_galabeya": "Jellabiya",
    "men_bedouin": "Bedouin people",
    "women_abaya": "Abayas",
    "place_souq": "Khan el-Khalili",
    "place_oasis": "Al-Ahsa Oasis",
    "place_fort": "Masmak Fort",
    "place_pyramids": "Giza pyramid complex",
    "place_luxor": "Luxor Temple",
    "place_dubai": "Dubai",
}
## Second pass for categories whose first five files missed the subject: the first image results
## of Commons file searches (several queries, in order) instead of a category listing.
SEARCHES = {
    "town_najdi_more": ["Najd vernacular architecture", "Ushaiger Heritage Village", "At-Turaif District", "Diriyah mud brick", "Al Bassam Mansion"],
    "town_hijazi_roshan": ["Old Jeddah roshan", "Old Jeddah house", "Al-Balad Jeddah house"],
    "men_agal": ["Category:Agal"],
    # "Category:Bisht" is a village in Chechnya; the cloak is also called mishlah.
    "men_bisht": ["خياطة المشلح الحساوي", "His Highness Sheikh Chassib"],
}


def _get(url, timeout):
    """GET with polite retries: Commons answers 429 when asked too fast; wait as it says."""
    for attempt in range(8):
        try:
            with urllib.request.urlopen(urllib.request.Request(url, headers=UA), timeout=timeout, context=SSL) as r:
                data = r.read()
            time.sleep(PAUSE)
            return data
        except urllib.error.HTTPError as e:
            if e.code not in (429, 503) or attempt == 7:
                raise
            time.sleep(float(e.headers.get("Retry-After") or 5 * (attempt + 1)))
    return b""


def api(**params):
    params.update({"format": "json", "formatversion": "2", "maxlag": "5"})
    for attempt in range(6):
        data = json.loads(_get(API + "?" + urllib.parse.urlencode(params), 60))
        # A lagged or throttled answer comes back as {"error": ...}; wait and ask again.
        if "error" not in data:
            return data
        time.sleep(5 * (attempt + 1))
    raise RuntimeError(f"Commons kept refusing: {data['error']}")


def download(url, dest):
    if dest.exists() and dest.stat().st_size > 0:
        return
    dest.write_bytes(_get(url, 120))


def exists(cat):
    pages = api(action="query", titles="Category:" + cat)["query"]["pages"]
    return not pages[0].get("missing", False)


def closest(cat):
    hits = api(action="query", list="search", srsearch=cat, srnamespace=14, srlimit=5)["query"]["search"]
    return hits[0]["title"].split(":", 1)[1] if hits else None


def members(cat, kind, limit):
    data = api(action="query", list="categorymembers", cmtitle="Category:" + cat, cmtype=kind, cmlimit=limit)
    return [m["title"] for m in data["query"]["categorymembers"]]


def image_info(titles):
    data = api(action="query", titles="|".join(titles), prop="imageinfo",
               iiprop="url|mime|size|extmetadata", iiurlwidth=WIDTH)
    out = []
    for p in data["query"]["pages"]:
        info = (p.get("imageinfo") or [None])[0]
        if info and info.get("mime") in IMAGE_MIME:
            out.append((p["title"], info))
    order = {t: i for i, t in enumerate(titles)}
    return sorted(out, key=lambda x: order.get(x[0], 0))


def search(queries):
    """First image files of a list of searches; "Category:X" means the files of that category."""
    picked = []
    for q in queries:
        if q.startswith("Category:"):
            files = members(q.split(":", 1)[1], "file", 25)
        else:
            hits = api(action="query", list="search", srsearch=q, srnamespace=6, srlimit=10)["query"]["search"]
            files = [h["title"] for h in hits]
        files = [f for f in files if f.lower().endswith((".jpg", ".jpeg", ".png", ".webp"))]
        for title, info in image_info(files) if files else []:
            if len(picked) < PER_CATEGORY and title not in [p[0] for p in picked]:
                picked.append((title, info, q))
        if len(picked) >= PER_CATEGORY:
            break
    return picked


def plain(value):
    text = re.sub(r"<[^>]+>", "", html.unescape(value or "")).strip()
    return re.sub(r"\s+", " ", text) or "unknown"


def collect(cat):
    """First image files of the category, then of its first subcategories, until there are enough."""
    picked = []
    queue = [cat]
    seen = set()
    while queue and len(picked) < PER_CATEGORY:
        c = queue.pop(0)
        if c in seen:
            continue
        seen.add(c)
        # Photos only: a TIFF or PDF in the batch makes the thumbnail request fail.
        files = [f for f in members(c, "file", 25) if f.lower().endswith((".jpg", ".jpeg", ".png", ".webp"))]
        for title, info in image_info(files[:25]) if files else []:
            if len(picked) < PER_CATEGORY and title not in [p[0] for p in picked]:
                picked.append((title, info, c))
        if len(picked) < PER_CATEGORY:
            queue += [s.split(":", 1)[1] for s in members(c, "subcat", 10)]
        time.sleep(0.2)
    return picked


def main():
    lines = ["# Reference images", "", "Downloaded from Wikimedia Commons for art direction only. They are not part of the",
             "game and are never copied into game assets (PROJECT_NOTES.md rule 7). Generated by",
             "`tools/refs/fetch_commons.py`.", ""]
    jobs = [(key, cat, None) for key, cat in CATEGORIES.items()] + [(key, None, qs) for key, qs in SEARCHES.items()]
    for key, cat, queries in jobs:
        folder = OUT / key
        folder.mkdir(parents=True, exist_ok=True)
        if queries:
            used = None
            picked = search(queries)
            lines += [f"## {key}: Search:{' / '.join(queries)}", ""]
        else:
            used = cat if exists(cat) else (closest(cat) or cat)
            picked = collect(used)
            note = "" if used == cat else f" (requested \"{cat}\" does not exist; closest: \"{used}\")"
            if key in REPLACED:
                note = f" (requested: {REPLACED[key]})"
            lines += [f"## {key}: Category:{used}{note}", ""]
        lines += ["| File | Author | Licence | Source |", "|---|---|---|---|"]
        for n, (title, info, from_cat) in enumerate(picked, 1):
            ext = ".png" if info["mime"] == "image/png" else ".jpg"
            name = f"{n:02d}_" + re.sub(r"[^A-Za-z0-9._-]+", "_", title.split(":", 1)[1].rsplit(".", 1)[0])[:60] + ext
            download(info.get("thumburl") or info["url"], folder / name)
            meta = info.get("extmetadata", {})
            artist = plain(meta.get("Artist", {}).get("value"))
            lic = plain(meta.get("LicenseShortName", {}).get("value"))
            lic_url = meta.get("LicenseUrl", {}).get("value", "")
            lic_cell = f"[{lic}]({lic_url})" if lic_url else lic
            sub = "" if from_cat == used else (f" (search: {from_cat})" if queries else f" (from Category:{from_cat})")
            lines.append(f"| `{key}/{name}` | {artist} | {lic_cell} | {info['descriptionurl']}{sub} |")
            time.sleep(0.2)
        print(f"{key}: {len(picked)} images from {used or queries}")
        lines.append("")
    (OUT / "SOURCES.md").write_text("\n".join(lines))


if __name__ == "__main__":
    main()
