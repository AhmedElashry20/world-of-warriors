"""Download Sketchfab models (glTF) after checking their licence, and record the credits.

    python3 tools/assets/fetch_sketchfab.py <dest_folder_name> <model_uid>

The API token is read from ~/.config/wow/sketchfab_token (or SKETCHFAB_TOKEN) and never written to
the repository. Only CC0 and CC-BY models are accepted. The zip is unpacked into
assets/<dest>/ keeping only model files (gltf, bin, textures, licence text). Credits (title,
author, licence, URL) are merged into assets/sketchfab_credits.json for docs/ASSETS.md.
"""
import io
import json
import os
import ssl
import sys
import urllib.request
import zipfile
from pathlib import Path

ROOT = Path(__file__).resolve().parents[2]
CREDITS = ROOT / "assets" / "sketchfab_credits.json"
API = "https://api.sketchfab.com/v3"
ALLOWED_LICENCES = {"cc0", "by"}
KEEP = {".gltf", ".bin", ".png", ".jpg", ".jpeg", ".txt"}
_CA = Path("/etc/ssl/cert.pem")
SSL = ssl.create_default_context(cafile=str(_CA)) if _CA.exists() else ssl.create_default_context()


def token():
    t = os.environ.get("SKETCHFAB_TOKEN", "")
    if not t:
        t = (Path.home() / ".config" / "wow" / "sketchfab_token").read_text().strip()
    return t


def get(url, auth=True):
    headers = {"User-Agent": "WorldOfWarriors-asset-fetch/1.0"}
    if auth:
        headers["Authorization"] = "Token " + token()
    with urllib.request.urlopen(urllib.request.Request(url, headers=headers), timeout=600, context=SSL) as r:
        return r.read()


def main():
    dest_name, uid = sys.argv[1], sys.argv[2]
    info = json.loads(get(f"{API}/models/{uid}", auth=False))
    lic = info["license"]["slug"]
    if lic not in ALLOWED_LICENCES:
        sys.exit(f"Refused: licence {lic!r} is not CC0 or CC-BY")
    links = json.loads(get(f"{API}/models/{uid}/download"))
    archive = get(links["gltf"]["url"], auth=False)
    dest = ROOT / "assets" / dest_name
    dest.mkdir(parents=True, exist_ok=True)
    kept = []
    with zipfile.ZipFile(io.BytesIO(archive)) as z:
        for member in z.infolist():
            name = Path(member.filename)
            if member.is_dir() or name.suffix.lower() not in KEEP or ".." in name.parts or name.is_absolute():
                continue
            target = dest / name
            target.parent.mkdir(parents=True, exist_ok=True)
            target.write_bytes(z.read(member))
            kept.append(str(name))
    credits = json.loads(CREDITS.read_text()) if CREDITS.exists() else {}
    credits[dest_name] = {
        "title": info["name"],
        "author": info["user"]["displayName"] or info["user"]["username"],
        "author_url": info["user"]["profileUrl"],
        "licence": info["license"]["label"],
        "licence_url": info["license"]["url"],
        "source": info["viewerUrl"],
        "uid": uid,
        "description_credits": (info.get("description") or "")[:600],
        "changes": credits.get(dest_name, {}).get("changes", "None"),
    }
    CREDITS.write_text(json.dumps(credits, indent=2, ensure_ascii=False) + "\n")
    print(f"{info['name']} ({info['license']['label']}) by {credits[dest_name]['author']}: {len(kept)} files -> assets/{dest_name}")
    for k in sorted(kept):
        print("  ", k)


if __name__ == "__main__":
    main()
    # Keep CREDITS.md in step with what was downloaded.
    sys.path.insert(0, str(Path(__file__).parent))
    import make_credits
    make_credits.main()
