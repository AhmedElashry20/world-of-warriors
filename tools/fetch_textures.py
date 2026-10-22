"""Download CC0 PBR texture sets into assets/textures/<id>/ and credit them in CREDITS.md.

    python3 tools/fetch_textures.py polyhaven 1k dry_riverbed_rock brown_mud_dry ...
    python3 tools/fetch_textures.py ambientcg 1k ThatchedRoof001A ...

Every set is saved as <id>_diff_<res>.jpg, <id>_nor_gl_<res>.jpg, <id>_rough_<res>.jpg and,
when the source has one, <id>_ao_<res>.jpg, the names scenes/maps/map_kit.gd loads. Poly Haven
files are checked against the MD5 it publishes; ambientCG sets come as a zip from its official
API, of which only those four maps are kept. Both libraries are CC0. Credits go to
assets/models/polyhaven_credits.json or assets/textures/ambientcg_credits.json, then
tools/assets/make_credits.py rebuilds CREDITS.md.
"""
import io
import json
import sys
import zipfile
from pathlib import Path

sys.path.insert(0, str(Path(__file__).parent / "assets"))
import fetch_polyhaven as ph  # noqa: E402
import make_credits  # noqa: E402

ROOT = Path(__file__).resolve().parents[1]
OUT = ROOT / "assets" / "textures"
PH_MAPS = {"Diffuse": "diff", "nor_gl": "nor_gl", "Rough": "rough", "AO": "ao"}
# ambientCG file name endings -> our map names.
ACG_MAPS = {"_Color.jpg": "diff", "_NormalGL.jpg": "nor_gl", "_Roughness.jpg": "rough", "_AmbientOcclusion.jpg": "ao"}
ACG_API = "https://ambientcg.com/api/v2/full_json?id={id}&include=downloadData"


def polyhaven(res, ids):
    credits = json.loads(ph.CREDITS.read_text()) if ph.CREDITS.exists() else {}
    for asset in ids:
        info = ph.get_json(f"{ph.API}/info/{asset}")
        files = ph.get_json(f"{ph.API}/files/{asset}")
        got = []
        for key, short in PH_MAPS.items():
            if key in files and res in files[key]:
                f = files[key][res]["jpg"]
                ph.fetch(f["url"], OUT / asset / f"{asset}_{short}_{res}.jpg", f.get("md5"))
                got.append(short)
        credits[asset] = {"name": info.get("name", asset), "authors": sorted(info.get("authors", {}).keys()),
                          "license": "CC0 1.0", "source": f"https://polyhaven.com/a/{asset}",
                          "polycount": None, "resolution": res, "kind": "texture"}
        print(f"{asset}: {', '.join(got)} ({res})")
    ph.CREDITS.write_text(json.dumps(credits, indent=2, sort_keys=True) + "\n")


def ambientcg(res, ids):
    path = OUT / "ambientcg_credits.json"
    credits = json.loads(path.read_text()) if path.exists() else {}
    want = f"{res.upper()}-JPG"
    for asset in ids:
        data = ph.get_json(ACG_API.format(id=asset))["foundAssets"][0]
        url = None
        for folder in data["downloadFolders"].values():
            for cat in folder["downloadFiletypeCategories"].values():
                for d in cat["downloads"]:
                    if d.get("attribute") == want:
                        url = d["fullDownloadPath"]
        if url is None:
            raise SystemExit(f"{asset}: no {want} download")
        with ph._open(url, 120) as r:
            archive = zipfile.ZipFile(io.BytesIO(r.read()))
        got = []
        for name in archive.namelist():
            for ending, short in ACG_MAPS.items():
                # Only plain map files at the top of the archive, never paths.
                if name.endswith(ending) and "/" not in name and ".." not in name:
                    dest = OUT / asset / f"{asset}_{short}_{res}.jpg"
                    dest.parent.mkdir(parents=True, exist_ok=True)
                    dest.write_bytes(archive.read(name))
                    got.append(short)
        credits[asset] = {"name": data.get("displayName", asset), "authors": ["ambientCG (Lennart Demes)"],
                          "license": "CC0 1.0", "source": f"https://ambientcg.com/view?id={asset}"}
        print(f"{asset}: {', '.join(sorted(got))} ({res})")
    path.write_text(json.dumps(credits, indent=2, sort_keys=True) + "\n")


def main():
    source, res, ids = sys.argv[1], sys.argv[2], sys.argv[3:]
    {"polyhaven": polyhaven, "ambientcg": ambientcg}[source](res, ids)
    make_credits.main()


if __name__ == "__main__":
    main()
