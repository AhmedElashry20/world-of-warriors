"""Makes the Unreal project's text data from the test bed's (one source for both):

- Content/Data/Weapons.csv: a row per firearm for FWowWeaponRow (import as a Data Table). The four
  built-in weapons (data/weapons/*.tres) and the playable entries of the owner's list
  (data/weapons/catalog.json), each made the way the test bed's WeaponCatalog.make_data does: its
  category's built-in weapon as the template, the list's numbers on it.
- Content/Data/Jobs.csv: Life mode's delivery jobs for FWowJobRow (data/life/jobs.json).
- Content/Data/Store/wardrobe.json, store.json: what can be worn and what it costs (scenes/range/outfits.gd, data/shop.json).
- Content/Data/Shops.csv: Life mode's stall offers for FWowShopRow (data/life/shops.json).
- Content/Data/Animals.csv: Life mode's game animals for FWowAnimalRow (data/life/animals.json).
- Content/Data/Escorts.csv: Life mode's caravan escorts for FWowEscortRow (data/life/escorts.json).
- Content/Data/Story/<id>.story and order.txt: the story missions (data/story/*.json) as the
  rules' Wow::Story::Parse reads them.
- Content/Data/Credits/credits.json: whom the game thanks (data/credits.json), as its credits page shows it.
- Content/Localization/WowStrings.csv: the string table (key, English source) for LOCTABLE: the
  test bed's words (localization/strings.csv) and this game's own (Tools/ui_strings.csv).
- Content/Localization/ar/WowStrings.po: the Arabic for it (msgctxt "WowStrings,<key>").

    python3 unreal/Tools/make_data.py           # write
    python3 unreal/Tools/make_data.py --check   # fail if the files are out of date
    python3 unreal/Tools/make_data.py --strings # only the words and the credits
"""

from __future__ import annotations

import ast
import csv
import io
import json
import pathlib
import re
import sys

ROOT = pathlib.Path(__file__).resolve().parents[2]
OUT = ROOT / "unreal" / "Content"

# The columns of FWowWeaponRow, in order, with the .tres name each comes from.
COLUMNS = [
    ("NameKey", "name_key"), ("Category", "category"), ("UnlockLevel", "unlock_level"), ("Model", "model"),
    ("Damage", "damage"), ("HeadshotMultiplier", "headshot_multiplier"), ("FalloffStart", "falloff_start"),
    ("FalloffEnd", "falloff_end"), ("MinDamageFactor", "min_damage_factor"), ("MaxRange", "max_range"),
    ("Pellets", "pellets"), ("PelletSpread", "pellet_spread"), ("bAutomatic", "automatic"),
    ("RoundsPerMinute", "rounds_per_minute"), ("Magazine", "magazine"), ("Reserve", "reserve"),
    ("ReloadTime", "reload_time"), ("ReloadEmptyTime", "reload_empty_time"), ("bReloadPerRound", "reload_per_round"),
    ("AdsTime", "ads_time"), ("AdsMoveFactor", "ads_move_factor"), ("SprintOutTime", "sprint_out_time"),
    ("EquipTime", "equip_time"), ("SpreadHip", "spread_hip"), ("SpreadAds", "spread_ads"), ("SpreadMove", "spread_move"),
    ("SpreadAir", "spread_air"), ("SpreadCrouchFactor", "spread_crouch_factor"), ("SpreadPerShot", "spread_per_shot"),
    ("SpreadMaxBloom", "spread_max_bloom"), ("SpreadRecovery", "spread_recovery"), ("RecoilUp", "recoil_up"),
    ("RecoilSide", "recoil_side"), ("RecoilAdsFactor", "recoil_ads_factor"), ("RecoilRecovery", "recoil_recovery"),
    ("bScope", "scope"), ("AdsFovFactor", "ads_fov_factor"), ("Sound", "sound"), ("SoundPitch", "sound_pitch"),
    ("WeightKg", "weight_kg"), ("RoundKg", "round_kg"), ("DriftK", "drift_k"),
    ("MuzzleSpeed", "muzzle_mps"), ("ZeroRange", "zero_m"),
    ("FireModes", "fire_modes"), ("BurstRounds", "burst_rounds"), ("BurstRpm", "burst_rpm"),
    ("PatternStraight", "pattern_straight"), ("PatternClimb", "pattern_climb"), ("PatternWidth", "pattern_width"),
    ("PatternPace", "pattern_pace"), ("PatternSide", "pattern_side"), ("PatternJitter", "pattern_jitter"),
    ("KickBack", "kick_back"), ("KickRot", "kick_rot"), ("CameraPunch", "camera_punch"),
]
# Taken as the running Godot game says them (data/export/weapons.json: fire_modes.json and
# recoil_patterns.json already laid on each weapon).
AS_EXPORTED = COLUMNS[-12:]
# WeaponData's defaults (core/net/weapon_data.gd): a .tres lists only what differs from them.
DEFAULTS = {
    "name_key": "", "category": "", "unlock_level": 1, "model": "", "damage": 25.0, "headshot_multiplier": 2.0,
    "falloff_start": 30.0, "falloff_end": 70.0, "min_damage_factor": 0.7, "max_range": 300.0, "pellets": 1,
    "pellet_spread": 0.0, "automatic": True, "rounds_per_minute": 750.0, "magazine": 30, "reserve": 120,
    "reload_time": 2.1, "reload_empty_time": 2.6, "reload_per_round": False, "ads_time": 0.22, "ads_move_factor": 0.7,
    "sprint_out_time": 0.15, "equip_time": 0.6, "spread_hip": 2.4, "spread_ads": 0.12, "spread_move": 1.6,
    "spread_air": 3.0, "spread_crouch_factor": 0.75, "spread_per_shot": 0.18, "spread_max_bloom": 1.8,
    "spread_recovery": 6.0, "recoil_up": 0.55, "recoil_side": 0.22, "recoil_ads_factor": 0.75, "recoil_recovery": 5.0,
    "scope": False, "ads_fov_factor": 0.72, "sound": "", "sound_pitch": 1.0,
}
CATEGORY_OF = {"rifle": "assault_rifle", "dmr": "dmr", "pistol": "pistol", "shotgun": "shotgun"}
TEMPLATE = {"assault_rifle": "rifle", "smg": "rifle", "dmr": "dmr", "sniper": "dmr", "shotgun": "shotgun",
            "pistol": "pistol", "lmg": "rifle"}
CATEGORY_MODEL = {"lmg": "LMG"}
MODELS = {"AK47", "MP5", "M14", "M700", "1911", "Mac10", "Tec9", "carbine", "Shotgun", "LMG"}
HANDLING = 70.0


def read_tres(path: pathlib.Path) -> dict:
    out = dict(DEFAULTS)
    for line in path.read_text(encoding="utf-8").splitlines():
        m = re.match(r'^(\w+) = (.+)$', line)
        if not m or m.group(1) not in DEFAULTS:
            continue
        raw = m.group(2).strip()
        if raw in ("true", "false"):
            out[m.group(1)] = raw == "true"
        elif raw.startswith('"'):
            out[m.group(1)] = raw.strip('"')
        else:
            out[m.group(1)] = float(raw) if "." in raw else int(raw)
    return out


def builtins() -> dict[str, dict]:
    out = {}
    for name in ("rifle", "dmr", "pistol", "shotgun"):
        w = read_tres(ROOT / "data" / "weapons" / f"{name}.tres")
        w["category"] = CATEGORY_OF[name]
        w["name_key"] = f"weapon.{name}"
        # The recording its shots use (WeaponData.sound_kind(): empty means the id).
        w["sound"] = w["sound"] or name
        out[name] = w
    return out


def catalog_rows(templates: dict[str, dict]) -> dict[str, dict]:
    entries = json.loads((ROOT / "data" / "weapons" / "catalog.json").read_text(encoding="utf-8"))["weapons"]
    out = {}
    for e in entries:
        cat = e["category"]
        model = e.get("model") or CATEGORY_MODEL.get(cat, "")
        if cat not in TEMPLATE or model not in MODELS:
            continue
        t = dict(templates[TEMPLATE[cat]])
        t.update(category=cat, name_key="weapon." + e["id"], unlock_level=int(e["level"]), model=model,
                 damage=float(e["damage"]), rounds_per_minute=float(e["rpm"]), magazine=int(e["magazine"]))
        t["reserve"] = t["magazine"] * (5 if cat in ("sniper", "shotgun") else 4)
        t["reload_time"] = float(e["reload"])
        t["reload_empty_time"] = round(float(e["reload"]) * 1.2, 4)
        k = float(e["range"]) / max(t["max_range"], 1.0)
        t["max_range"] = float(e["range"])
        t["falloff_start"] = round(t["falloff_start"] * k, 4)
        t["falloff_end"] = round(t["falloff_end"] * k, 4)
        h = HANDLING / min(max(float(e["handling"]), 20.0), 100.0)
        for key in ("spread_hip", "ads_time", "equip_time"):
            t[key] = round(t[key] * h, 4)
        if cat == "pistol" and "آلي" in e.get("like", ""):
            t["automatic"] = True
        if cat == "smg":
            t["sound"] = "smg"
        if cat == "sniper":
            t["sound"] = "sniper"
            t["automatic"] = False
            t["ads_fov_factor"] = 0.22
        out[e["id"]] = t
    return out


def weights() -> dict[str, dict]:
    """data/weapons/weights.json: each category's weight and its round's."""
    table = json.loads((ROOT / "data" / "weapons" / "weights.json").read_text(encoding="utf-8"))["categories"]
    for cat, w in table.items():
        if not (0 < w["kg"] <= 30 and 0 < w["round_kg"] <= 5 and 0 <= w.get("drift_k", -1) <= 1e-4
                and 50 <= w.get("muzzle_mps", 0) <= 2000 and 5 <= w.get("zero_m", 0) <= 1000):
            sys.exit(f"data/weapons/weights.json: {cat} has an impossible weight")
    return table


def weapons_csv() -> str:
    rows = builtins()
    rows.update(catalog_rows(dict(rows)))
    table = weights()
    said = json.loads((ROOT / "data" / "export" / "weapons.json").read_text(encoding="utf-8"))["weapons"]
    said = {w["id"]: w for w in (said.values() if isinstance(said, dict) else said)}
    for name, row in rows.items():
        if row["category"] not in table:
            sys.exit(f"data/weapons/weights.json: no weight for {row['category']} ({name})")
        row["weight_kg"] = table[row["category"]]["kg"]
        row["round_kg"] = table[row["category"]]["round_kg"]
        # (Written out in full: no exponent for the engine's CSV reader to misread.)
        row["drift_k"] = f'{table[row["category"]]["drift_k"]:.9f}'.rstrip("0")
        row["muzzle_mps"] = float(table[row["category"]]["muzzle_mps"])
        row["zero_m"] = float(table[row["category"]]["zero_m"])
        for _, key in AS_EXPORTED:
            v = said[name][key]
            row[key] = " ".join(v) if isinstance(v, list) else round(v, 6) if isinstance(v, float) else v
    buf = io.StringIO()
    w = csv.writer(buf, lineterminator="\n")
    w.writerow(["Name"] + [c for c, _ in COLUMNS])
    for name, row in rows.items():
        cells = []
        for _, key in COLUMNS:
            v = row[key]
            cells.append("True" if v is True else "False" if v is False else v)
        w.writerow([name] + cells)
    return buf.getvalue()


JOB_COLUMNS = [("From", "from"), ("To", "to"), ("Pay", "pay"), ("Xp", "xp"), ("Hours", "hours"), ("WeightKg", "weight_kg")]


def jobs_csv() -> str:
    jobs = json.loads((ROOT / "data" / "life" / "jobs.json").read_text(encoding="utf-8"))["jobs"]
    ids = [j["id"] for j in jobs]
    if len(set(ids)) != len(ids):
        sys.exit("data/life/jobs.json: duplicate job ids")
    buf = io.StringIO()
    w = csv.writer(buf, lineterminator="\n")
    w.writerow(["Name"] + [c for c, _ in JOB_COLUMNS])
    for j in jobs:
        if j["from"] == j["to"] or j["pay"] < 0 or j["xp"] < 0 or j["hours"] <= 0 or j["weight_kg"] < 0:
            sys.exit(f"data/life/jobs.json: {j['id']} is not a valid delivery")
        w.writerow([j["id"]] + [j[k] for _, k in JOB_COLUMNS])
    return buf.getvalue()


SHOP_COLUMNS = [("Shop", "shop"), ("Item", "item"), ("Count", "count"), ("Price", "price"), ("bBuys", "buys")]
SHOPS = {"camp", "village", "oasis"}  # the shop accounts backend/db/migrations/005_life_shops.sql makes


def shops_csv() -> str:
    offers = json.loads((ROOT / "data" / "life" / "shops.json").read_text(encoding="utf-8"))["offers"]
    ids = [o["id"] for o in offers]
    if len(set(ids)) != len(ids):
        sys.exit("data/life/shops.json: duplicate offer ids")
    # The items the backend knows (every migration's INSERT INTO items).
    known = set()
    for m in sorted((ROOT / "backend" / "db" / "migrations").glob("*.sql")):
        for stmt in re.findall(r"INSERT INTO items\b[^;]*;", m.read_text(encoding="utf-8"), re.S):
            known |= set(re.findall(r"\('(item\.[a-z_]+)'", stmt))
    buf = io.StringIO()
    w = csv.writer(buf, lineterminator="\n")
    w.writerow(["Name"] + [c for c, _ in SHOP_COLUMNS])
    for o in offers:
        if o["shop"] not in SHOPS or o["item"] not in known or not 1 <= o["count"] <= 99 or o["price"] <= 0:
            sys.exit(f"data/life/shops.json: {o['id']} is not a valid offer")
        w.writerow([o["id"]] + [("True" if o[k] else "False") if k == "buys" else o[k] for _, k in SHOP_COLUMNS])
    return buf.getvalue()


ANIMAL_KEYS = ["health", "walk_speed", "run_speed", "sense_range", "crouch_sense", "prone_sense", "hear_shot", "flee_seconds", "roam",
               "body_height", "body_length", "body_radius", "head_forward", "head_height", "head_radius", "meat_item", "meat",
               "respawn_seconds"]


def animals_csv() -> str:
    animals = json.loads((ROOT / "data" / "life" / "animals.json").read_text(encoding="utf-8"))["animals"]
    ids = [a["id"] for a in animals]
    if len(set(ids)) != len(ids):
        sys.exit("data/life/animals.json: duplicate ids")
    camel = lambda k: "".join(w.capitalize() for w in k.split("_"))
    buf = io.StringIO()
    w = csv.writer(buf, lineterminator="\n")
    w.writerow(["Name"] + [camel(k) for k in ANIMAL_KEYS])
    for a in animals:
        if (not (0 < a["walk_speed"] < a["run_speed"]) or a["health"] <= 0 or not 1 <= a["meat"] <= 20
                or not 0 < a["prone_sense"] <= a["crouch_sense"] <= 1):
            sys.exit(f"data/life/animals.json: {a['id']} is not a valid animal")
        w.writerow([a["id"]] + [a[k] for k in ANIMAL_KEYS])
    return buf.getvalue()


ESCORT_KEYS = ["route", "pay", "xp", "speed", "health", "waves", "raiders_per_wave", "raid_range", "raid_damage_per_sec", "leash",
               "leash_seconds"]


def escorts_csv() -> str:
    escorts = json.loads((ROOT / "data" / "life" / "escorts.json").read_text(encoding="utf-8"))["escorts"]
    ids = [e["id"] for e in escorts]
    if len(set(ids)) != len(ids):
        sys.exit("data/life/escorts.json: duplicate ids")
    camel = lambda k: "".join(w.capitalize() for w in k.split("_"))
    buf = io.StringIO()
    w = csv.writer(buf, lineterminator="\n")
    w.writerow(["Name"] + [camel(k) for k in ESCORT_KEYS])
    for e in escorts:
        if (not e["route"] or e["pay"] < 0 or e["xp"] < 0 or e["speed"] <= 0 or e["health"] <= 0 or not 0 <= e["waves"] <= 5
                or not 1 <= e["raiders_per_wave"] <= 8 or e["leash"] <= 0 or e["leash_seconds"] <= 0):
            sys.exit(f"data/life/escorts.json: {e['id']} is not a valid escort")
        w.writerow([e["id"]] + [e[k] for k in ESCORT_KEYS])
    return buf.getvalue()


STORY_KINDS = {"goto", "clear", "hold", "plant", "extract", "search", "rescue"}
# Every field of a mission and of a step: one not listed stops the build rather than being lost.
STORY_FIELDS = {"id", "title", "map", "time", "allies", "allies_follow", "xp", "chapter", "tier", "briefing", "steps"}
STORY_STEP_NUMBERS = ("radius", "seconds", "count", "guards", "guard_near", "guard_radius", "chase", "limit")
STORY_STEP_FIELDS = {"kind", "at", "objective", "lines", "ally", "lost", "unseen", "blast", "escort", *STORY_STEP_NUMBERS}


def _plain(v: str, what: str) -> str:
    if "\n" in v or "|" in v or "=" in v and what != "value":
        sys.exit(f"data/story: {what} {v!r} cannot be written")
    return v


def story_files() -> dict[pathlib.Path, str]:
    folder = ROOT / "data" / "story"
    order = json.loads((folder / "order.json").read_text(encoding="utf-8"))
    out = {OUT / "Data" / "Story" / "order.txt": "".join(f"{i}\n" for i in order)}
    for mid in order:
        d = json.loads((folder / f"{mid}.json").read_text(encoding="utf-8"))
        if set(d) - STORY_FIELDS:
            sys.exit(f"data/story/{mid}.json: unknown field(s) {sorted(set(d) - STORY_FIELDS)}")
        lines = [f"# Made by unreal/Tools/make_data.py from data/story/{mid}.json", f"id={d['id']}", f"title={d['title']}",
                 f"map={d['map']}", f"time={d.get('time', 'noon')}", f"follow={1 if d.get('allies_follow') else 0}",
                 f"xp={d.get('xp', 0)}", f"chapter={d.get('chapter', 1)}", f"tier={d.get('tier', 0)}"]
        lines += [f"briefing={_plain(b, 'key')}" for b in d.get("briefing", [])]
        lines += [f"ally={_plain(a, 'key')}" for a in d.get("allies", [])]
        for st in d.get("steps", []):
            if st.get("kind") not in STORY_KINDS:
                sys.exit(f"data/story/{mid}.json: unknown step kind {st.get('kind')!r}")
            if set(st) - STORY_STEP_FIELDS:
                sys.exit(f"data/story/{mid}.json: unknown step field(s) {sorted(set(st) - STORY_STEP_FIELDS)}")
            lines.append(f"step={st['kind']}")
            lines.append(f"at={_plain(st.get('at', ''), 'key')}")
            lines.append(f"objective={_plain(st.get('objective', ''), 'key')}")
            for k in STORY_STEP_NUMBERS:
                if k in st:
                    lines.append(f"{k}={st[k]}")
            if "ally" in st:
                lines.append(f"ally_index={st['ally']}")  # ("ally" names one of the mission's)
            if "lost" in st:
                lines.append(f"lost={_plain(st['lost'], 'key')}")
            if "unseen" in st:
                lines.append(f"unseen={1 if st['unseen'] else 0}")
            if "blast" in st:
                lines.append(f"blast={1 if st['blast'] else 0}")
            if "escort" in st:
                lines.append(f"escort={st['escort']['ally']}|{_plain(st['escort']['lost'], 'key')}")
            for ln in st.get("lines", []):
                lines.append(f"line={_plain(ln['who'], 'key')}|{_plain(ln['say'], 'key')}|{ln.get('after', 0)}")
        out[OUT / "Data" / "Story" / f"{mid}.story"] = "\n".join(lines) + "\n"
    return out


def strings() -> list[tuple[str, str, str]]:
    out: dict[str, tuple[str, str]] = {}
    # The Godot game's texts, and this engine's own by their area (ui_strings.csv, strings_unreal.csv, …).
    tools = ROOT / "unreal" / "Tools"
    for path in (ROOT / "localization" / "strings.csv", tools / "strings_unreal.csv", *sorted(tools.glob("*_strings.csv"))):
        with open(path, encoding="utf-8", newline="") as f:
            for r in csv.DictReader(f):
                if r["keys"] and r["keys"] in out and path.parent == tools:
                    raise SystemExit(f"{path.name}: {r['keys']} is there already")
                if r["keys"]:
                    out[r["keys"]] = (r["en"], r["ar"])
    return [(key, en, ar) for key, (en, ar) in out.items()]


# The credits page: the shared list's sections by their string key, and what is said shorter there
# (no real weapon is named on the screen; a long note about files is for the repository, not a player).
CREDIT_SECTIONS = {
    "Weapons and first-person arms (Sketchfab)": "weapons", "Soldier and gear (Sketchfab)": "soldier", "Vehicles": "vehicles",
    "Characters and animations (Microsoft Rocketbox)": "people", "Motion capture (100STYLE)": "people",
    "Animations (Quaternius Universal Animation Library)": "people", "Models and textures (Poly Haven)": "world",
    "Textures (ambientCG)": "world", "Engine, fonts and sounds": "sound", "Map data": "maps",
}
CREDIT_ORDER = ["engine", "weapons", "soldier", "people", "vehicles", "world", "maps", "sound", "fonts"]
CREDIT_NAMES = {"Lockheed C-130 Hercules": "Transport plane", "FP arms": "First-person arms", "LMG": "Machine gun"}
# This game's own: its engine, and the lobby's music and buttons (docs/ASSETS.md).
CREDIT_MORE = {
    "engine": [{"what": "Unreal Engine", "who": "Epic Games, Inc.",
                "licence": "Unreal, Unreal Engine and MetaHuman are trademarks of Epic Games, Inc. in the United States and elsewhere",
                "link": "https://www.unrealengine.com"}],
    "maps": [{"what": "Map data", "who": "\u00a9 OpenStreetMap contributors", "licence": "ODbL 1.0", "link": "https://www.openstreetmap.org/copyright"}],
    "sound": [{"what": "Interface Sounds (buttons)", "who": "Kenney", "licence": "CC0 1.0", "link": "https://kenney.nl/assets/interface-sounds"}],
}


def credits_json() -> str:
    by: dict[str, list[dict]] = {k: list(v) for k, v in CREDIT_MORE.items()}
    for section in json.loads((ROOT / "data" / "credits.json").read_text(encoding="utf-8")):
        where = CREDIT_SECTIONS.get(section["section"])
        if where is None:
            raise SystemExit(f"data/credits.json: no string key for the section {section['section']!r} (CREDIT_SECTIONS)")
        for item in section["items"]:
            what, who, licence = item["what"], item["who"], item["licence"]
            if what == "Godot Engine":
                continue  # (the other game's)
            if not (who or licence or item["link"]):
                continue  # (a note on how a building was drawn: OpenStreetMap is thanked once)
            told = re.match(r'"(.+?)" by (.+?), licensed under ([^ ]+?)\.( |$)', what)
            if told:
                what, who, licence = told.group(1), told.group(2), told.group(3)
            what = CREDIT_NAMES.get(what, what)
            what = re.sub(r"\s*\(styles/[^)]*\)|, assets/[^);]*|, drawn by tools/[^);]*", "", what)
            if len(what) > 110:
                what = re.split(r": | \(|; |, ", what)[0].rstrip(".")
            # (A model's page by its number: the maker's title in the address may name a real weapon.)
            link = re.sub(r"(sketchfab\.com)/3d-models/.*-([0-9a-f]{32})$", r"\1/models/\2", item["link"])
            entry = {"what": what, "who": re.sub(r"\s*\([^)]*[\u0600-\u06ff][^)]*\)", "", who), "licence": licence, "link": link}
            by.setdefault("fonts" if "font" in what else where, []).append(entry)
    out = [{"title": f"ui.credits.{k}", "items": by[k]} for k in CREDIT_ORDER if by.get(k)]
    return json.dumps({"sections": out}, ensure_ascii=False, indent=1) + "\n"


def string_table_csv() -> str:
    buf = io.StringIO()
    w = csv.writer(buf, lineterminator="\n")
    w.writerow(["Key", "SourceString"])
    for key, en, _ in strings():
        w.writerow([key, en])
    return buf.getvalue()


def _po(s: str) -> str:
    return '"' + s.replace("\\", "\\\\").replace('"', '\\"').replace("\n", "\\n") + '"'


def arabic_po() -> str:
    lines = ['msgid ""', 'msgstr ""', '"Content-Type: text/plain; charset=UTF-8\\n"', '"Language: ar\\n"', ""]
    for key, en, ar in strings():
        lines += [f"msgctxt {_po('WowStrings,' + key)}", f"msgid {_po(en)}", f"msgstr {_po(ar)}", ""]
    return "\n".join(lines)


def words() -> dict[pathlib.Path, str]:
    return {
        OUT / "Data" / "Credits" / "credits.json": credits_json(),
        OUT / "Localization" / "WowStrings.csv": string_table_csv(),
        OUT / "Localization" / "ar" / "WowStrings.po": arabic_po(),
    }


# ---- The store (Rules/WowWardrobe.h) ----

def _gd_const(text: str, name: str):
    """A plain constant of a GDScript file (numbers, words, lists, dictionaries) as Python has it."""
    bare = re.sub(r'("(?:[^"\\\n]|\\.)*")|#[^\n]*', lambda m: m[1] or "", text)
    m = re.search(rf"^const {name}\b[^=\n]*:?=\s*", bare, re.M)
    if not m:
        sys.exit(f"outfits.gd: no {name}")
    depth = 0
    for t in re.finditer(r'"(?:[^"\\\n]|\\.)*"|[\[\]{}]', bare[m.end():]):
        depth += {"[": 1, "{": 1, "]": -1, "}": -1}.get(t[0], 0)
        if depth == 0:
            return ast.literal_eval(bare[m.end():m.end() + t.end()])
    sys.exit(f"outfits.gd: {name} does not end")


def wardrobe_json() -> str:
    """What can be worn, its colours and how they lie, and the sets, from the wardrobe of the Godot game."""
    text = (ROOT / "scenes" / "range" / "outfits.gd").read_text(encoding="utf-8")
    cities = (ROOT / "core" / "city_looks.gd").read_text(encoding="utf-8")
    store, bodies = set(_gd_const(text, "STORE_CHOICES")), set(_gd_const(text, "BODIES"))
    plain, woven = set(_gd_const(text, "PLAIN")), set(_gd_const(text, "PATTERNED"))
    main, lays = _gd_const(cities, "MAIN"), _gd_const(cities, "CHUTE_LAY")
    table = {"top": "CLOTH", "pants": "CLOTH", "shoes": "BOOTS", "head": "HELMETS", "face": "FACES", "gun": "GUNS", "chute": "CHUTES"}

    def choice(slot: str, name: str, stops: list[str]) -> dict:
        out = {"name": name, "stops": stops, "store": name in store}
        city = re.sub(r"^(k|gk|ck)_", "", name)
        if name in bodies:
            out["body"] = True  # a civilian's own body: none of them has the soldier's bones here yet, so none is offered
        if city in main and city != name:
            out |= {"city": city, "main": main[city]}
        if slot == "chute" and city in lays:
            figure, turns, *slope = lays[city]
            out |= {"figure": figure, "turns": turns, "slope": slope[0] if slope else 0}
        elif slot not in ("gun", "chute") and stops:
            out["print"] = "woven" if name in woven else "plain" if slot in ("shoes", "face") or name in plain else "city" if "city" in out else "blobs"
        return out

    slots = [{"slot": slot, "choices": [choice(slot, n, stops) for n, stops in _gd_const(text, table[slot]).items() if slot == "top" or n not in bodies]}
             for slot in _gd_const(text, "SLOTS")]
    free, civilian = set(_gd_const(text, "FREE_SETS")), set(_gd_const(text, "CIVILIAN_SETS"))
    sets = [{"name": n, "free": n in free, "civilian": n in civilian, "pieces": p} for n, p in _gd_const(text, "SETS").items()]
    return json.dumps({"slots": slots, "sets": sets}, indent=1) + "\n"


def store_json() -> str:
    """The prices and the season, as the Godot game has them (data/shop.json), without what is said of them."""
    d = json.loads((ROOT / "data" / "shop.json").read_text(encoding="utf-8"))
    d.pop("_about", None)
    return json.dumps(d, indent=1) + "\n"


def outputs() -> dict[pathlib.Path, str]:
    return {
        **story_files(),
        OUT / "Data" / "Weapons.csv": weapons_csv(),
        OUT / "Data" / "Jobs.csv": jobs_csv(),
        OUT / "Data" / "Shops.csv": shops_csv(),
        OUT / "Data" / "Animals.csv": animals_csv(),
        OUT / "Data" / "Escorts.csv": escorts_csv(),
        OUT / "Data" / "Store" / "wardrobe.json": wardrobe_json(),
        OUT / "Data" / "Store" / "store.json": store_json(),
        **words(),
    }


if __name__ == "__main__":
    files = words() if "--strings" in sys.argv else outputs()
    if "--check" in sys.argv:
        stale = [str(p.relative_to(ROOT)) for p, t in files.items() if not p.exists() or p.read_text(encoding="utf-8") != t]
        if stale:
            sys.exit(f"out of date: {stale}: run unreal/Tools/make_data.py")
        print("Unreal data is up to date")
    else:
        for p, t in files.items():
            p.parent.mkdir(parents=True, exist_ok=True)
            p.write_text(t, encoding="utf-8")
            print("wrote", p.relative_to(ROOT), f"({t.count(chr(10))} lines)")
