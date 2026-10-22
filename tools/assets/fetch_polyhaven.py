"""Download Poly Haven glTF models (CC0) into assets/models/<id>/ and record their credits.

    python3 tools/assets/fetch_polyhaven.py 1k Barrel_01 concrete_road_barrier ...
    python3 tools/assets/fetch_polyhaven.py --textures 1k clay_plaster dirt ...   (PBR sets)
    python3 tools/assets/fetch_polyhaven.py --hdris 2k kloppenheim_06_puresky ...  (skies)

Every file is checked against the MD5 that Poly Haven publishes. Credits (name, authors, licence,
source URL, polycount) are merged into assets/models/polyhaven_credits.json, which feeds
docs/ASSETS.md. Re-running skips files that are already present and valid.
"""
import hashlib
import json
import ssl
import sys
import urllib.request
from pathlib import Path

API = "https://api.polyhaven.com"
ROOT = Path(__file__).resolve().parents[2]
OUT = ROOT / "assets" / "models"
CREDITS = OUT / "polyhaven_credits.json"
# python.org builds on macOS ship without CA certificates; fall back to the system bundle.
_SYSTEM_CA = Path("/etc/ssl/cert.pem")
SSL = ssl.create_default_context(cafile=str(_SYSTEM_CA)) if _SYSTEM_CA.exists() else ssl.create_default_context()


# Poly Haven refuses the default Python user agent and asks API users to identify themselves.
HEADERS = {"User-Agent": "WorldOfWarriors-asset-fetch/1.0 (game prototype; CC0 asset import)"}


def _open(url, timeout):
    return urllib.request.urlopen(urllib.request.Request(url, headers=HEADERS), timeout=timeout, context=SSL)


def get_json(url):
    with _open(url, 60) as r:
        return json.load(r)


def md5(path):
    h = hashlib.md5()
    with open(path, "rb") as f:
        for chunk in iter(lambda: f.read(1 << 20), b""):
            h.update(chunk)
    return h.hexdigest()


def fetch(url, dest, want_md5=None):
    if dest.exists() and (want_md5 is None or md5(dest) == want_md5):
        return
    dest.parent.mkdir(parents=True, exist_ok=True)
    with _open(url, 300) as r, open(dest, "wb") as f:
        f.write(r.read())
    if want_md5 and md5(dest) != want_md5:
        dest.unlink()
        raise RuntimeError(f"MD5 mismatch for {url}")


TEX_OUT = ROOT / "assets" / "textures"
TEX_MAPS = {"Diffuse": "diff", "nor_gl": "nor_gl", "Rough": "rough"}


def fetch_textures(res, ids, credits):
    """PBR texture sets (albedo, OpenGL normal, roughness) as JPG into assets/textures/<id>/."""
    for asset in ids:
        info = get_json(f"{API}/info/{asset}")
        files = get_json(f"{API}/files/{asset}")
        for key, short in TEX_MAPS.items():
            f = files[key][res]["jpg"]
            fetch(f["url"], TEX_OUT / asset / f"{asset}_{short}_{res}.jpg", f.get("md5"))
        credits[asset] = {
            "name": info.get("name", asset),
            "authors": sorted(info.get("authors", {}).keys()),
            "license": "CC0 1.0",
            "source": f"https://polyhaven.com/a/{asset}",
            "polycount": None,
            "resolution": res,
            "kind": "texture",
        }
        print(f"{asset}: texture set {res}")


def fetch_hdris(res, ids, credits):
    """Sky panoramas (Radiance .hdr) into assets/hdri/<id>_<res>.hdr."""
    for asset in ids:
        info = get_json(f"{API}/info/{asset}")
        f = get_json(f"{API}/files/{asset}")["hdri"][res]["hdr"]
        fetch(f["url"], ROOT / "assets" / "hdri" / f"{asset}_{res}.hdr", f.get("md5"))
        credits[asset] = {
            "name": info.get("name", asset),
            "authors": sorted(info.get("authors", {}).keys()),
            "license": "CC0 1.0",
            "source": f"https://polyhaven.com/a/{asset}",
            "polycount": None,
            "resolution": res,
            "kind": "hdri",
        }
        print(f"{asset}: sky {res}, {f['size'] / 1e6:.1f} MB")


def main():
    credits = json.loads(CREDITS.read_text()) if CREDITS.exists() else {}
    if sys.argv[1] == "--hdris":
        fetch_hdris(sys.argv[2], sys.argv[3:], credits)
        CREDITS.write_text(json.dumps(credits, indent=2, sort_keys=True) + "\n")
        return
    if sys.argv[1] == "--textures":
        fetch_textures(sys.argv[2], sys.argv[3:], credits)
        CREDITS.write_text(json.dumps(credits, indent=2, sort_keys=True) + "\n")
        return
    res, ids = sys.argv[1], sys.argv[2:]
    for asset in ids:
        info = get_json(f"{API}/info/{asset}")
        files = get_json(f"{API}/files/{asset}")["gltf"][res]["gltf"]
        folder = OUT / asset
        fetch(files["url"], folder / f"{asset}.gltf", files.get("md5"))
        for rel, inc in files["include"].items():
            fetch(inc["url"], folder / rel, inc.get("md5"))
        credits[asset] = {
            "name": info.get("name", asset),
            "authors": sorted(info.get("authors", {}).keys()),
            "license": "CC0 1.0",
            "source": f"https://polyhaven.com/a/{asset}",
            "polycount": info.get("polycount"),
            "resolution": res,
        }
        size = sum(p.stat().st_size for p in folder.rglob("*") if p.is_file())
        print(f"{asset}: {size / 1e6:.1f} MB, {info.get('polycount')} tris")
    CREDITS.write_text(json.dumps(credits, indent=2, sort_keys=True) + "\n")


if __name__ == "__main__":
    main()
    # Keep CREDITS.md in step with what was downloaded.
    sys.path.insert(0, str(Path(__file__).parent))
    import make_credits
    make_credits.main()
