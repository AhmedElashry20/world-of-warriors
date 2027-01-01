"""Writes Content/Data/Ambience/sounds.json, the table Wow::Ambience reads: every sound of a city's life, where
it is made, how loud and how far, at what hours, in what weather, and how much of it each city has. How many
takes there are, how long they last and how loud they are is read from the recordings (Import/Sounds: run make_sounds.py first).

    python3 Tools/make_ambience_table.py

"db" is what is added to the recording at `near` metres. A street with nobody fighting in it should lie some
30 dB under one's own shot (Tools/listen.sh measures it)."""

import json
import os
import sys

HERE = os.path.dirname(os.path.abspath(__file__))
sys.path.insert(0, HERE)
import make_sounds  # noqa: E402  (its book: takes, loops)

# How much of a thing there is by the hour: (hour, share), straight between, round the clock.
HOURS = {
    "work": [(0, 0), (7, 0), (8.5, 0.8), (10, 1), (13, 0.9), (14.5, 0.35), (16, 0.9), (18.5, 1), (20, 0.2), (20.7, 0)],
    "shop": [(0, 0.05), (2, 0), (7.5, 0), (9, 0.6), (11, 0.9), (14, 0.5), (16.5, 0.9), (20, 1), (22.5, 0.5)],
    "cafe": [(0, 0.6), (2, 0.1), (5.5, 0), (7, 0.5), (10, 0.8), (15, 0.6), (18, 1), (23, 1)],
    "crowd": [(0, 0.18), (2, 0.03), (6, 0.03), (8, 0.4), (11, 0.85), (14, 0.5), (17, 1), (21, 0.95), (23, 0.4)],
    "bread": [(0, 0), (4, 0.1), (5, 1), (9, 1), (11, 0.5), (16, 0.7), (20, 0.5), (22, 0)],
    "open": [(0, 0.3), (1.5, 0), (6.5, 0), (8, 1), (10, 0.7), (11, 0.15), (15, 0.15), (16, 0.6), (17, 0.15), (21, 0.3), (23, 1)],
    "traffic": [(0, 0.35), (3, 0.12), (5, 0.2), (7.5, 1), (10, 0.85), (15, 0.9), (18, 1), (21, 0.8), (23, 0.55)],
    "night": [(0, 1), (4.5, 1), (6, 0), (18.5, 0), (20, 0.8), (22, 1)],
    "dead": [(0, 0.8), (1, 1), (4.5, 1), (5.5, 0), (22, 0), (23, 0.5)],
    "birds": [(0, 0), (4.8, 0), (5.5, 1), (8, 0.8), (12, 0.35), (15, 0.4), (17, 0.9), (18.2, 0.8), (18.8, 0)],
    "roost": [(0, 0), (5, 0), (5.6, 0.7), (6.6, 0.2), (16.2, 0), (17, 0.7), (17.8, 1), (18.6, 0.8), (19, 0)],
    "dusk": [(0, 0), (5.2, 0), (5.8, 0.4), (7, 0), (16, 0.2), (17.5, 1), (18.6, 0.6), (19, 0)],
    "noon": [(0, 0), (8.5, 0), (10.5, 1), (16.5, 1), (18.2, 0)],
    "day": [(0, 0), (5.5, 0), (7, 1), (17.5, 1), (18.8, 0)],
    "cock": [(0, 0), (3.5, 0), (4.3, 1), (6, 1), (8, 0.2), (14, 0.08), (18, 0)],
    "heat": [(0, 0.6), (6, 0.45), (10, 0.9), (13, 1), (18, 0.9), (22, 0.75)],
    "dark": [(0, 1), (2, 0.7), (6, 0.3), (7.5, 0.1), (17, 0.1), (18.5, 1)],
    "radio": [(0, 0.5), (1.5, 0.06), (6, 0.06), (7.5, 0.7), (10, 1), (23, 1)],
}

# ---- What makes the difference between one city and another (their names, regions, ways of building, water).
OLD_TOWNS = {"cairo": 1, "damascus": 1, "tripoli": 0.8, "algiers": 0.8, "jeddah": 0.7, "baghdad": 0.8, "dubai": 0.3, "deira": 0.4, "riyadh": 0.25, "town": 0.8,
             "beirut": 0.2, "amman": 0.5, "khartoum": 0.7}
SEA = {"water:sea": 1, "jeddah": 0.5, "dubai": 0.8, "deira": 0.8, "dubai_marina": 0.9}
QUAY = {"dubai": 1, "deira": 1, "dubai_marina": 0.8, "doha_westbay": 0.3, "beirut": 0.6, "tripoli": 0.8, "algiers": 0.8, "abudhabi": 0.5}

T = []
OUT = os.path.join(HERE, "..", "Content", "Data", "Ambience", "sounds.json")
# (A sound whose recordings are not at hand keeps the length and loudness the table already has for it.)
with open(OUT, encoding="utf-8") as _f:
    BEFORE = {t["id"]: t for t in json.load(_f)["sounds"]}


def put(name, kind, of, at="", key="", **more):
    """One sound. `takes` and `long` come from its recordings; `key` when it is not its own name."""
    e = make_sounds.BOOK[key or name]
    long, loud = 0.0, -99.0
    files = [os.path.join(make_sounds.dsp.OUT, e.folder, make_sounds.file_of(key or name, k) + ".wav") for k in range(e.takes)]
    if name in BEFORE and not all(map(os.path.exists, files)):
        long, loud, files = BEFORE[name]["long"], BEFORE[name]["loud"], []
    for file in files:
        x, sr = make_sounds.dsp.read(file)
        long = max(long, x.shape[1] / sr)
        loud = max(loud, make_sounds.measure.facts(x, sr, e.loop, e.whole)["loud"])
    out = {"id": name}
    if key:
        out["key"] = key
    out.update(kind=kind, of=of)
    if at:
        out["at"] = at
    out.update(takes=e.takes, long=round(long, 2), loud=round(loud, 1))
    out.update(more)
    T.append(out)


# ---- The city itself, from no side
put("jam", "bed", "machine", db=-13, hours="traffic", **{"in": -12, "where": {"cairo": 0.85, "cairo_downtown": 1.2, "beirut": 0.9, "baghdad": 0.8, "amman": 0.8, "khartoum": 0.7,
    "algiers": 0.7, "tripoli": 0.5, "damascus": 0.45, "jeddah_hamra": 0.4}})
put("highway", "bed", "machine", db=-14, hours="traffic", **{"in": -12, "where": {"riyadh_olaya": 1.2, "abudhabi": 1.1, "jeddah_hamra": 0.9, "riyadh": 0.8, "dubai": 0.6, "deira": 0.7,
    "jeddah": 0.6, "amman": 0.4, "dubai_downtown": 1.2, "dubai_marina": 1.1, "riyadh_kafd": 1.2, "doha_westbay": 0.9, "capital_cbd": 0.45}})
put("night_town", "bed", "machine", db=-13, hours="night", **{"in": -10, "where": {"town": 0.25, "damascus": 0.7, "*": 1}})

# ---- People
put("market", "loop", "people", "market", key="murmur", db=-9, near=9, reach=75, most=4, hours="crowd", rain=0.2, storm=0.4)
put("cafe_talk", "loop", "people", "cafe", key="murmur", db=-15, near=4, reach=26, most=2, hours="cafe", rain=0.5)
put("tea", "once", "people", "cafe", db=-13, near=2.5, reach=24, gap=[5, 14], most=2, places=2, hours="cafe")
put("backgammon", "once", "people", "cafe", db=-9, near=2.5, reach=26, gap=[7, 20], most=1, places=2, hours="cafe",
    where={"egypt": 1, "levant": 1, "iraq": 1, "maghreb": 0.5, "gulf": 0.3, "hijaz": 0.5, "*": 0.15})
put("burner", "loop", "machine", "cafe", db=-12, near=2, reach=14, most=2, hours="cafe")
put("copper", "once", "people", "smith", db=-8, near=4, reach=95, gap=[4, 11], most=3, places=5, hours="work",
    where={"cairo": 1, "damascus": 1, "baghdad": 0.9, "tripoli": 0.6, "algiers": 0.4, "town": 0.7})
put("anvil", "once", "people", "smith", db=-11, near=5, reach=130, gap=[40, 100], most=1, places=2, hours="work", least=25,
    where={"cairo": 0.6, "damascus": 0.6, "baghdad": 0.8, "tripoli": 0.6, "town": 1, "khartoum": 0.8})
put("mortar", "once", "people", "cafe", db=-10, near=3, reach=60, gap=[50, 120], most=1, places=2, hours="cafe",
    where={"najd": 1, "gulf": 0.5, "riyadh_olaya": 0.2, "abudhabi": 0.2})
put("pestle", "once", "people", "cafe", db=-9, near=3, reach=45, gap=[30, 80], most=1, places=2, hours="cafe", where={"khartoum": 1})
put("sewing", "once", "people", "tailor", db=-14, near=3, reach=26, gap=[9, 26], most=1, places=2, hours="work")
put("scissors", "once", "people", "barber", db=-17, near=2, reach=14, gap=[5, 14], most=1, places=1, hours="shop")
put("bakery", "once", "people", "bakery", db=-11, near=3, reach=24, gap=[6, 16], most=1, places=1, hours="bread")
put("oven", "loop", "machine", "bakery", db=-11, near=2.5, reach=16, most=1, hours="bread")
put("press", "once", "people", "juice", db=-15, near=3, reach=28, gap=[25, 70], most=1, places=2, hours="shop", where={"egypt": 1, "sudan": 1, "gulf": 0.6, "hijaz": 0.6, "*": 0.35})
put("pages", "once", "people", "books", db=-18, near=1.5, reach=11, gap=[6, 18], most=1, places=2, hours="shop")
put("shutter", "once", "people", "shutter", db=-8, near=4, reach=85, gap=[45, 130], most=1, places=3, hours="open", least=10)
put("gas_bottles", "once", "people", "street", db=-10, near=5, reach=110, gap=[150, 400], most=1, places=2, hours="work", least=24,
    where={"capital_cbd": 0, "egypt": 1, "levant": 0.8, "iraq": 0.8, "maghreb": 0.5, "*": 0})
put("brass_cups", "once", "people", "market", db=-11, near=4, reach=60, gap=[45, 120], most=1, places=2, hours="shop", least=9, where={"cairo": 1, "damascus": 1, "cairo_downtown": 0.4})
put("handcart", "moving", "people", "lane", db=-12, near=4, reach=52, gap=[28, 80], most=1, places=3, hours="work", least=15, speed=1.15, rain=0.2,
    where=OLD_TOWNS)
put("hooves", "moving", "beast", "street", db=-10, near=5, reach=80, gap=[70, 200], most=1, places=3, hours="day", least=24, speed=1.5, rain=0.2,
    where={"cairo": 1, "khartoum": 1, "baghdad": 0.4, "tripoli": 0.3, "algiers": 0.3, "town": 0.6, "damascus": 0.3})
put("bicycle", "moving", "people", "lane", db=-13, near=3, reach=40, gap=[40, 110], most=1, places=3, hours="shop", least=12, speed=3.2, rain=0.2,
    where={"cairo": 1, "cairo_downtown": 1, "damascus": 0.9, "baghdad": 0.6, "deira": 0.7, "dubai": 0.5, "*": 0.25})
for region in ("gulf", "najd", "hijaz", "egypt", "levant", "iraq", "maghreb", "sudan"):
    # (A set in a shop plays its own country's; a quarter of the cafes have one on too.)
    put("radio_" + region, "loop", "music", "radio", db=-13, near=2.5, reach=34, most=2, hours="radio", where={region: 1})
    put("cafe_radio_" + region, "loop", "music", "cafe", key="radio_" + region, db=-16, near=2.5, reach=26, most=1, hours="cafe", where={region: 0.25})

# ---- Engines and horns
put("car", "once", "machine", "road", db=-11, near=6, reach=120, gap=[9, 24], most=2, places=4, hours="traffic", least=32, where={"town": 0, "*": 1})
put("car_street", "once", "machine", "street", key="car", db=-14, near=6, reach=90, gap=[30, 90], most=1, places=3, hours="traffic", least=32, where={"town": 0, "*": 1})
put("minibus", "once", "machine", "road", db=-10, near=6, reach=130, gap=[18, 50], most=1, places=3, hours="traffic", least=32,
    where={"capital_cbd": 0.2, "egypt": 1, "sudan": 1, "damascus": 0.8, "amman": 0.6, "baghdad": 0.8, "maghreb": 0.5})
put("scooter", "once", "machine", "street", db=-12, near=5, reach=100, gap=[26, 70], most=1, places=3, hours="shop", least=28, where={"town": 0, "gulf_modern": 0.4, "*": 1})
put("tuktuk", "once", "machine", "street", db=-10, near=5, reach=110, gap=[14, 38], most=1, places=3, hours="traffic", least=28,
    where={"cairo": 1, "khartoum": 1, "cairo_downtown": 0.15, "baghdad": 0.5})
put("horn", "far", "machine", db=-12, near=30, reach=340, least=60, gap=[7, 20], most=2, hours="traffic",
    where={"capital_cbd": 0.4, "egypt": 2.0, "beirut": 1.3, "baghdad": 1, "damascus": 0.8, "amman": 0.8, "khartoum": 0.8, "maghreb": 0.6, "gulf": 0.35, "najd": 0.3, "hijaz": 0.45, "town": 0})
put("truck_horn", "far", "machine", db=-13, near=60, reach=600, least=180, gap=[70, 200], most=1, hours="traffic", where={"town": 0, "*": 1})
put("ship", "far", "machine", db=-10, near=80, reach=900, least=300, gap=[110, 320], most=1, where={"dubai": 1, "deira": 1, "jeddah": 1, "water:sea": 1})
put("site", "far", "people", db=0, near=60, reach=500, least=160, gap=[30, 80], most=1, hours="work", where={"gulf_modern": 1, "dubai": 0.4, "amman": 0.3})

# ---- Machines that stand
put("cooler_window", "loop", "machine", "cooler", db=-10, near=2, reach=20, most=3, hours="heat",
    where={"gulf": 0.8, "gulf_modern": 0.35, "riyadh": 0.8, "hijaz": 0.8, "egypt": 0.45, "sudan": 0.6, "iraq": 0.7, "maghreb": 0.3, "levant": 0.25, "town": 0})
put("cooler_split", "loop", "machine", "plant", db=-7, near=3, reach=32, most=2, hours="heat")
put("chiller", "loop", "machine", "roof", db=-8, near=8, reach=60, most=1, hours="heat", where={"gulf_modern": 0.7, "dubai": 0.2, "cairo_downtown": 0.3})
put("transformer", "loop", "machine", "box", db=-8, near=1.2, reach=9, most=1)
put("generator_small", "loop", "machine", "generator", db=-13, near=3, reach=48, most=1, hours="dark", where={"baghdad": 0.5, "beirut": 0.45, "khartoum": 0.45, "tripoli": 0.3, "damascus": 0.15})
put("generator_big", "loop", "machine", "generator", db=-12, near=4, reach=80, most=1, where={"baghdad": 0.4, "beirut": 0.4, "khartoum": 0.15})

# ---- Birds and beasts
put("sparrow", "once", "bird", "tree", db=-15, near=4, reach=42, gap=[4, 12], most=2, places=3, hours="birds", rain=0, storm=0.2, calm=[7, 13])
put("sparrow_eaves", "once", "bird", "wall", key="sparrow", db=-15, near=4, reach=40, gap=[6, 18], most=2, places=3, hours="birds", rain=0, storm=0.2, calm=[7, 13])
put("sparrow_palm", "once", "bird", "palm", key="sparrow", db=-16, near=4, reach=40, gap=[9, 26], most=1, places=3, hours="birds", rain=0, storm=0.2, calm=[7, 13])
put("roost", "loop", "bird", "tree", db=-10, near=5, reach=55, most=2, hours="roost", rain=0, storm=0.3, calm=[8, 13])
put("roost_palm", "loop", "bird", "palm", key="roost", db=-12, near=5, reach=50, most=1, hours="roost", rain=0, storm=0.3, calm=[8, 13],
    where={"gulf": 0.3, "najd": 0.25, "hijaz": 0.3, "iraq": 0.4, "egypt": 0.5, "sudan": 0.4, "*": 0.2})
put("dove", "once", "bird", "roof", db=-15, near=5, reach=60, gap=[12, 34], most=2, places=3, hours="birds", rain=0, storm=0.2, calm=[7, 13])
put("wings", "once", "bird", "square", db=-10, near=5, reach=60, gap=[25, 70], most=1, hours="day", rain=0, calm=[8, 14])
put("bulbul", "once", "bird", "palm", db=-15, near=4, reach=48, gap=[14, 40], most=1, places=3, hours="birds", rain=0, storm=0.2, calm=[7, 13],
    where={"levant": 0.7, "egypt": 0.8, "iraq": 1, "gulf": 0.8, "najd": 0.6, "hijaz": 0.8, "maghreb": 0.6, "*": 0.5})
put("myna", "once", "bird", "palm", db=-14, near=4, reach=55, gap=[10, 30], most=1, places=3, hours="birds", rain=0, storm=0.3, calm=[8, 14],
    where={"gulf": 1, "riyadh": 0.6, "riyadh_olaya": 0.8, "hijaz": 0.7})
put("crow", "far", "bird", db=-13, near=14, reach=190, least=20, gap=[16, 50], most=1, hours="day", rain=0.3, calm=[9, 15],
    where={"egypt": 1, "jeddah": 0.9, "jeddah_hamra": 0.9, "beirut": 0.5, "amman": 0.6, "damascus": 0.5, "gulf": 0.6, "iraq": 0.4})
put("kite", "far", "bird", db=-14, near=25, reach=260, least=40, gap=[26, 80], most=1, hours="day", rain=0, storm=0, calm=[10, 15], where={"egypt": 1, "sudan": 1, "iraq": 0.3})
put("gull", "far", "bird", db=-12, near=16, reach=240, least=18, gap=[6, 20], most=2, hours="day", rain=0.4, calm=[12, 18], where=SEA)
put("swifts", "far", "bird", db=-13, near=14, reach=170, least=16, gap=[9, 28], most=2, hours="dusk", rain=0, storm=0.6, calm=[9, 14],
    where={"levant": 1, "maghreb": 1, "iraq": 0.7, "egypt": 0.6, "*": 0.15})
put("owl", "far", "bird", db=-17, near=16, reach=150, least=35, gap=[25, 80], most=1, hours="dead", rain=0, calm=[6, 11],
    where={"levant": 1, "maghreb": 0.8, "najd": 0.4, "iraq": 0.6, "*": 0.2})
put("rooster", "far", "beast", db=-12, near=20, reach=280, least=45, gap=[14, 45], most=2, hours="cock",
    where={"town": 1.5, "cairo": 1, "khartoum": 1.3, "baghdad": 0.7, "damascus": 0.5, "algiers": 0.6, "tripoli": 0.7, "amman": 0.6, "riyadh": 0.3, "jeddah": 0.3})
put("cricket", "loop", "bird", "palm", db=-15, near=3, reach=34, most=3, hours="night", rain=0, calm=[7, 12], where={"*": 0.45, "town": 0.9})
put("cricket_lane", "loop", "bird", "wall", key="cricket", db=-17, near=3, reach=26, most=2, hours="night", rain=0, calm=[7, 12], where={"*": 0.2, "gulf_modern": 0.1})
put("cicada", "loop", "bird", "tree", db=-14, near=5, reach=48, most=2, hours="noon", rain=0, calm=[8, 13], where={"beirut": 0.6, "algiers": 0.5, "tripoli": 0.5, "amman": 0.5})
put("cicada_palm", "loop", "bird", "palm", key="cicada", db=-16, near=5, reach=44, most=1, hours="noon", rain=0, calm=[8, 13], where={"beirut": 0.25, "amman": 0.25, "algiers": 0.2})
put("cat", "once", "beast", "wall", db=-15, near=3, reach=45, gap=[60, 170], most=1, places=4, hours="dark", least=8)
put("dog", "far", "beast", db=-13, near=25, reach=360, least=80, gap=[16, 55], most=1, hours="night",
    where={"capital_cbd": 0.2, "egypt": 1, "sudan": 1.2, "town": 1, "levant": 0.8, "iraq": 0.9, "maghreb": 0.7, "riyadh": 0.5, "hijaz": 0.4, "*": 0.15})
put("goat", "far", "beast", db=-14, near=14, reach=150, least=30, gap=[18, 60], most=1, hours="day", where={"town": 1, "khartoum": 0.6, "baghdad": 0.2})
put("bells", "far", "beast", db=-16, near=14, reach=170, least=35, gap=[22, 70], most=1, hours="day", where={"town": 1, "khartoum": 0.3})
put("well_wheel", "once", "people", "well", db=-9, near=4, reach=80, gap=[14, 40], most=1, hours="day", where={"town": 1})

# ---- Water
put("surf", "loop", "water", "quay", db=-8, near=6, reach=150, most=3, where={"water:sea": 1})
put("lapping", "loop", "water", "quay", db=-4, near=4, reach=46, most=3, where={"water:creek": 1, "water:river": 1, "water:stream": 0.6})
put("fountain", "loop", "water", "fountain", db=-9, near=3, reach=36, most=2)
put("fountain_yard", "loop", "water", "yard", key="fountain", db=-14, near=4, reach=30, most=2, where={"damascus": 0.7})
put("rope", "once", "machine", "boat", db=-13, near=2.5, reach=26, gap=[6, 18], most=2, places=3, where=QUAY)
put("hull", "once", "water", "boat", db=-10, near=3, reach=30, gap=[8, 24], most=1, places=3, where=QUAY)
put("halyard", "once", "air", "boat", db=-15, near=3, reach=45, gap=[7, 22], most=1, places=3, wind=[2, 9], where=QUAY)
put("rope_quay", "once", "machine", "quay", key="rope", db=-15, near=2.5, reach=24, gap=[14, 40], most=1, places=2, where={"beirut": 0.6, "tripoli": 0.8, "algiers": 0.8})
put("halyard_quay", "once", "air", "quay", key="halyard", db=-15, near=3, reach=50, gap=[9, 26], most=1, places=2, wind=[2, 9], where={"beirut": 1, "tripoli": 1, "algiers": 1, "abudhabi": 1, "jeddah_hamra": 1, "dubai_marina": 1, "doha_westbay": 0.4})
put("boat_idle", "loop", "machine", "boat", db=-9, near=4, reach=52, most=1, hours="day", where={"dubai": 0.25, "deira": 0.25})
put("boat_by", "once", "machine", "quay", db=-10, near=8, reach=130, gap=[24, 60], most=1, places=2, hours="traffic", least=12, where={"dubai": 1, "deira": 1, "dubai_marina": 0.9, "baghdad": 0.4})

# ---- Wind and rain on what there is
put("palms", "loop", "air", "palm", db=-7, near=5, reach=36, most=3, wind=[1.5, 11])
put("leaves", "loop", "air", "tree", db=-6, near=5, reach=36, most=2, wind=[1.5, 11])
put("cloth", "once", "air", "wall", db=-14, near=3, reach=30, gap=[5, 15], most=2, places=3, wind=[2.5, 11], rain=0.2, where={"gulf_modern": 0.1, "gulf": 0.4, "*": 0.8})
put("awning", "once", "air", "awning", db=-12, near=3, reach=32, gap=[7, 20], most=2, places=3, wind=[4, 12])
put("hinge", "once", "air", "awning", key="hinge", db=-19, near=2.5, reach=26, gap=[14, 45], most=1, places=2, wind=[3, 11])
put("tin", "once", "air", "tin", db=-10, near=4, reach=45, gap=[8, 24], most=1, places=2, wind=[4, 12])
put("lattice", "once", "air", "wall", db=-13, near=3, reach=34, gap=[14, 42], most=1, places=3, wind=[3.5, 12], where={"hijazi": 1, "cairene": 0.7, "damascene": 0.6, "maghrebi": 0.6, "*": 0.3})
put("hiss", "loop", "air", "street", db=-11, near=7, reach=44, most=2, wind=[3.5, 13], dust=1.0, rain=0,
    where={"riyadh": 1, "town": 1, "riyadh_olaya": 0.5, "khartoum": 0.8, "gulf": 0.4, "iraq": 0.4, "egypt": 0.25, "tripoli": 0.3, "*": 0.1})
put("moan", "loop", "air", "wall", db=-13, near=6, reach=36, most=1, wind=[7, 14], dust=0.4)
put("rain_canvas", "loop", "water", "awning", db=-8, near=2.5, reach=17, most=2, rain_from=0.08)
put("rain_tin", "loop", "water", "tin", db=-6, near=3, reach=28, most=2, rain_from=0.08)
put("rain_sill", "loop", "water", "cooler", key="rain_tin", db=-15, near=2, reach=13, most=1, rain_from=0.12)
put("drains", "loop", "water", "wall", db=-13, near=2, reach=18, most=2, rain_from=0.3)


def main():
    out = OUT
    rows = ["\t\t" + json.dumps(t) for t in T]
    with open(out, "w", encoding="utf-8") as f:
        f.write('{\n\t"_note": "Written by Tools/make_ambience_table.py; change it there.",\n\t"hours": {\n')
        f.write(",\n".join('\t\t"%s": %s' % (k, json.dumps(v)) for k, v in HOURS.items()))
        f.write('\n\t},\n\t"sounds": [\n' + ",\n".join(rows) + "\n\t]\n}\n")
    print("%d sounds of %d recordings -> %s" % (len(T), len(make_sounds.BOOK), os.path.normpath(out)))
    used = {t.get("key") or t["id"] for t in T}
    print("not in the table: " + " ".join(sorted(k for k in make_sounds.BOOK if k not in used and not k.startswith(("tail_", "lobby_", "radio_")))))


if __name__ == "__main__":
    main()
