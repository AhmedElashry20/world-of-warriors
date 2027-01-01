"""What each city is made of, and what its air and light are like: one row a district. A district not in the
table gets PLAIN's; a row says only what differs. Read by city_materials.py (walls, roofs, ground,
openings), import_look.py (air, light, picture) and make_horizon.py (what stands on the horizon).

Colours are as one would pick them from a photograph (sRGB, "#rrggbb"). A row may hold rows of its own for
the kinds of building its district has: `old` (plaster over brick or coral), `new` (rendered concrete),
`mud`, `stone`, `brick`, `concrete`; role() tells which of the export's materials is which.

  paint    house colours: (of a hundred houses, colour), six at most
  stone    cut stone, pale and warm; course: a course's height (m)
  stripe   ablaq: the other stone's colour, and of the stone houses the share laid so
  brick    its colour, length and height with the mortar (m); mortar: its colour
  share    of the houses: cut stone, brick all over, brick over the finished floors, a painted foot
  posts    what holds the bare floors: "concrete" (brick between) or "timber" (mud and straw between)
  age      soot and grime, plaster fallen, dust, how high the damp climbs (m)
  dust     the ground's dust, on every ledge; cracks 0..1; pocks: the share with the marks of old fighting
  mould    of the plastered houses, the share with mouldings; rich 0..1
  foot     the painted foot's two colours and its height (m)
  roof     screed, tiles, felt; shares tiled and felted; a tile's size (m)
  wood     what the shutters, frames and doors are painted: (of a hundred houses, colour), four;
           bays: of the wooden bays, the share painted too; set: how deep the glass is set in the wall (m)
  up       what stands on its roofs, of each thing (make_roofs.py) so many to a hundred square metres of roof;
           stairs: of the roofs, the share with a stair's head
  ground   lane: what the lanes are laid with (setts, slabs, interlock, earth); side: what lies by the walls;
           earth: bare ground's colour; stone: the laying's tint; sand: how much has blown in; wet: slops and drips
"""

import math

PLAIN = {
    "paint": [(26, "#cdb58c"), (20, "#bfa27a"), (18, "#d9c7a0"), (12, "#b8936a"), (14, "#c9b9a0"), (10, "#c9a184")],
    "stone": ("#cfbd98", "#b99b6e"), "course": 0.36,
    "stripe": ("#8f5a40", 0.0),
    "towers": 0.0,           # from how many metres up a block without windows is a tower clad in glass (0: none here)
    "brick": ("#9c614a", 0.25, 0.078), "mortar": "#a3978a",
    "share": (0.0, 0.0, 0.0, 0.0), "posts": "concrete",
    "age": (0.55, 0.4, 0.5, 0.8), "dust": "#a99474", "cracks": 0.7, "pocks": 0.0,
    "mould": 0.0, "rich": 0.5,
    "foot": ("#5f7f72", "#85604a", 1.25),
    "roof": ("#aa9c86", "#b08c70", "#4b4946"), "roofs": (0.25, 0.15, 0.2),
    "ground": {"lane": "setts", "side": "slabs", "earth": "#9a8468", "stone": "#b3a896", "sand": 0.35, "wet": 0.3},
    "wood": [(38, "#6b4a30"), (26, "#4c6b57"), (18, "#7d8a86"), (18, "#8c7a62")], "bays": 0.12, "set": 0.14,
    "up": {"black": 0.2, "white": 0.4, "blue": 0.1, "cement": 0.1, "dish": 0.4, "dish_small": 0.5, "washing": 0.15, "washing2": 0.2, "cooler": 0.3, "junk": 0.25, "junk2": 0.25, "vent": 0.3, "mast": 0.15},
    "stairs": 0.6,
    # The air: hour of the day a match in the map's own light has; latitude; the sun's strength; `haze`: the
    # dust or damp in the air (1: a clear day); `tall`: how high it reaches (km); `hue`: its own colour;
    # `mist`: how thick it lies in the streets; `cloud` 0..1.
    "air": {"hour": 15.6, "lat": 28.0, "sun": 11.2, "sky": 1.5, "haze": 3.0, "tall": 1.0, "hue": "#efe4d2", "mist": 0.6, "cloud": 0.25},
    # The picture: the light it takes for white, in kelvin (higher: a warmer picture), saturation, contrast, how bright.
    "film": {"warm": 5800, "sat": 1.0, "contrast": 1.03, "bright": 0.0},
    # The night: of its street lamps, the share that is cold LED; the glow over the roofs; windows lit.
    "night": {"led": 0.3, "glow": 1.0, "lit": 0.3},
    "horizon": {},
}

CITIES = {
    # Islamic Cairo: limestone gone the colour of bread, brick storeys nobody plastered, dust on everything.
    "cairo": {
        "up": {"steel": 0.1, "black": 0.25, "white": 0.12, "blue": 0.2, "dish": 0.8, "dish_small": 0.6, "washing": 0.25, "washing2": 0.25, "bars": 0.7, "bars2": 0.7, "cooler": 0.08, "loft": 0.10,
               "reeds": 0.12, "sheet": 0.10, "bricks": 0.3, "junk": 0.5, "junk2": 0.5, "vent": 0.2, "mast": 0.2},
        "wood": [(44, "#66482f"), (22, "#4a6a58"), (18, "#72868a"), (16, "#8a7860")], "bays": 0.08, "set": 0.16,
        "paint": [(24, "#d2ba8e"), (20, "#c2a478"), (18, "#ddcba6"), (14, "#bf976c"), (14, "#c7b79c"), (10, "#cf9f82")],
        "stone": ("#d6c49c", "#c0a06c"), "course": 0.38, "stripe": ("#9c5e43", 0.38),
        "brick": ("#9a6149", 0.25, 0.078), "mortar": "#a89a88",
        "share": (0.15, 0.10, 0.36, 0.34),
        "age": (0.72, 0.55, 0.75, 1.0), "dust": "#ae9670", "cracks": 0.85,
        "mould": 0.10, "foot": ("#4f7466", "#7f5238", 1.3),
        "roof": ("#ad9c7f", "#a98a6c", "#4f4b46"), "roofs": (0.22, 0.10, 0.2),
        "ground": {"lane": "slabs", "side": "interlock", "earth": "#98805f", "stone": "#a79c8a", "sand": 0.5, "wet": 0.45},
        "air": {"hour": 15.9, "lat": 30.05, "sun": 10.8, "haze": 6.5, "tall": 0.9, "hue": "#f3dfb8", "mist": 1.0, "cloud": 0.12},
        "film": {"warm": 5950, "sat": 0.98, "contrast": 1.02},
        "night": {"led": 0.25, "glow": 1.5, "lit": 0.4},
        "horizon": {"far": "cairo", "sprawl": 1.0, "colours": ["#c9b491", "#b79c77", "#a97a5b", "#d6c7a8", "#b88a6a"]},
    },
    # The Khedive's downtown: stucco blocks of seven floors, their ornament under a century of soot.
    "cairo_downtown": {
        "up": {"steel": 0.12, "black": 0.1, "white": 0.15, "blue": 0.1, "cement": 0.1, "dish": 0.7, "dish_small": 0.4, "washing": 0.15, "washing2": 0.2, "cooler": 0.3, "reeds": 0.05, "sheet": 0.08, "bricks": 0.08,
               "junk": 0.35, "junk2": 0.35, "vent": 0.3, "mast": 0.25},
        "wood": [(34, "#54453a"), (30, "#47604f"), (20, "#b3ac9c"), (16, "#7c8580")], "bays": 0.3, "set": 0.22,
        "paint": [(28, "#cfbd9b"), (22, "#bfae90"), (18, "#dacdb3"), (12, "#b1a38a"), (12, "#c9a98a"), (8, "#a89e8b")],
        "stone": ("#d3c5a6", "#bca57e"), "course": 0.42, "stripe": ("#9c5e43", 0.0),
        "share": (0.10, 0.0, 0.04, 0.10),
        "age": (0.95, 0.30, 0.60, 0.7), "dust": "#93866f", "cracks": 0.6,
        "mould": 0.92, "rich": 1.0, "foot": ("#6b6a62", "#7d6551", 1.2),
        "roof": ("#a4967e", "#a08a70", "#4d4a46"), "roofs": (0.35, 0.12, 0.2),
        "ground": {"lane": "interlock", "side": "slabs", "earth": "#8d7d66", "stone": "#a39b8c", "sand": 0.3, "wet": 0.35},
        "air": {"hour": 9.6, "lat": 30.05, "sun": 11.0, "haze": 6.0, "tall": 0.9, "hue": "#efe0c2", "mist": 0.9, "cloud": 0.15},
        "film": {"warm": 5850, "sat": 0.96, "contrast": 1.03},
        "night": {"led": 0.35, "glow": 1.6, "lit": 0.45},
        "horizon": {"far": "cairo", "sprawl": 1.0, "colours": ["#c9b99c", "#b3a180", "#d6cbb2", "#a98e70", "#bcb0a0"]},
    },
    # Low lime-washed houses on red ground, the white of the noon.
    "khartoum": {
        "up": {"steel": 0.1, "black": 0.25, "cement": 0.12, "dish": 0.35, "dish_small": 0.25, "washing2": 0.12, "desert": 0.5, "bars": 0.25, "sheet": 0.15, "reeds": 0.1, "bricks": 0.12, "junk": 0.3}, "stairs": 0.12,
        "wood": [(30, "#4f7d6c"), (28, "#5b86a3"), (22, "#6b4a30"), (20, "#c9c2b2")], "bays": 0.6,
        "paint": [(28, "#dcbf86"), (24, "#cc9d66"), (18, "#e6d8b6"), (10, "#a9c4a8"), (8, "#aac4d2"), (12, "#cf9270")],
        "stone": ("#cdb48a", "#b28e5e"), "brick": ("#a55f3c", 0.24, 0.075),
        "share": (0.02, 0.16, 0.10, 0.30),
        "age": (0.45, 0.45, 0.85, 0.8), "dust": "#b98d5e", "cracks": 0.8,
        "foot": ("#5d86a0", "#8f5a3a", 1.1), "roof": ("#b59a74", "#b08e68", "#55504a"), "roofs": (0.05, 0.10, 0.2),
        "ground": {"lane": "earth", "side": "earth", "earth": "#ab7f52", "stone": "#b09a7c", "sand": 0.8, "wet": 0.15},
        "air": {"hour": 14.6, "lat": 15.6, "sun": 11.8, "haze": 5.5, "tall": 1.3, "hue": "#f2d3a4", "mist": 0.7, "cloud": 0.10},
        "film": {"warm": 6000, "sat": 0.99, "contrast": 1.02},
        "night": {"led": 0.4, "glow": 0.7, "lit": 0.22},
        "horizon": {"far": "khartoum", "sprawl": 0.8, "low": True, "colours": ["#cdaa78", "#d9c69c", "#b98a60", "#c9b48e"]},
    },
    # Old Damascus: a foot of black and ochre courses, mud and poplar floors leaning over the lane, lime gone grey.
    "damascus": {
        "up": {"steel": 0.55, "black": 0.12, "white": 0.1, "dish": 0.6, "dish_small": 0.5, "washing": 0.3, "washing2": 0.3, "solar": 0.15, "reeds": 0.12, "bars": 0.1, "junk": 0.3, "junk2": 0.3, "vent": 0.35, "mast": 0.2}, "stairs": 0.4,
        "wood": [(48, "#5f4531"), (22, "#867f73"), (16, "#53706c"), (14, "#93a19c")], "bays": 0.18, "set": 0.18,
        "paint": [(28, "#ddd2ba"), (24, "#cdb78f"), (18, "#c8c4b8"), (12, "#e4dcca"), (8, "#b9c3c8"), (10, "#cda886")],
        "stone": ("#d8cbaa", "#c0a271"), "course": 0.30, "stripe": ("#403d3a", 0.62),
        "brick": ("#b39a72", 0.30, 0.10), "mortar": "#ab9673",
        "share": (0.16, 0.0, 0.42, 0.12), "posts": "timber",
        "age": (0.60, 0.60, 0.50, 1.0), "dust": "#ad9a7c", "cracks": 0.9, "pocks": 0.05,
        "foot": ("#7b8d8a", "#8a7a60", 1.0), "roof": ("#b3a285", "#b0987a", "#54504a"), "roofs": (0.12, 0.10, 0.2),
        "ground": {"lane": "setts", "side": "slabs", "earth": "#93826a", "stone": "#8f8a80", "sand": 0.2, "wet": 0.4},
        "air": {"hour": 15.3, "lat": 33.5, "sun": 11.2, "haze": 2.6, "tall": 1.2, "hue": "#eee6d6", "mist": 0.5, "cloud": 0.30},
        "film": {"warm": 5750, "sat": 0.99, "contrast": 1.04},
        "night": {"led": 0.2, "glow": 0.9, "lit": 0.3},
        "horizon": {"far": "damascus", "sprawl": 0.8, "colours": ["#c9bda2", "#b8a98c", "#d6cdb8", "#a99a80"]},
    },
    # Amman: every wall of cut white stone, by law, up seven hills.
    "amman": {
        "up": {"steel": 0.6, "white": 0.35, "dish": 0.5, "dish_small": 0.5, "washing": 0.15, "washing2": 0.2, "solar": 0.45, "bars": 0.5, "bars2": 0.4, "cooler": 0.1, "junk": 0.2, "vent": 0.3, "mast": 0.1}, "stairs": 0.75,
        "wood": [(40, "#c6c2b8"), (24, "#5a4636"), (18, "#50705f"), (18, "#8a8d8b")], "bays": 0.7, "set": 0.2,
        "paint": [(30, "#e2d9c6"), (24, "#d5c8ac"), (20, "#ece6d8"), (12, "#c9b897"), (8, "#dcc9b2"), (6, "#c4bcae")],
        "stone": ("#e6dfcd", "#cdbb95"), "course": 0.27, "stripe": ("#c79a7c", 0.05),
        "share": (0.94, 0.0, 0.0, 0.0),
        "age": (0.45, 0.10, 0.45, 0.6), "dust": "#bdae92", "cracks": 0.3, "pocks": 0.0,
        "roof": ("#b7ad9a", "#b8a68c", "#5a5753"), "roofs": (0.15, 0.22, 0.2),
        "ground": {"lane": "interlock", "side": "slabs", "earth": "#a5957b", "stone": "#b8b0a0", "sand": 0.25, "wet": 0.2},
        "air": {"hour": 9.4, "lat": 31.95, "sun": 11.6, "haze": 2.0, "tall": 1.2, "hue": "#ece8de", "mist": 0.4, "cloud": 0.30},
        "film": {"warm": 5700, "sat": 0.98, "contrast": 1.04},
        "night": {"led": 0.35, "glow": 0.9, "lit": 0.35},
        "horizon": {"far": "amman", "sprawl": 1.0, "colours": ["#ddd3bd", "#cfc2a6", "#e6dfcf", "#c3b594"]},
    },
    # Beirut: ramleh, the sandstone of the shore, honey under tiled roofs; concrete after it, and some walls the war kept.
    "beirut": {
        "up": {"steel": 0.45, "white": 0.2, "blue": 0.15, "dish": 0.6, "dish_small": 0.5, "washing": 0.12, "washing2": 0.15, "solar": 0.3, "cooler": 0.35, "bars": 0.12, "junk": 0.25, "vent": 0.35, "mast": 0.2}, "stairs": 0.7,
        "wood": [(34, "#3f6b58"), (24, "#6d8896"), (22, "#d3cdbf"), (20, "#6a4f3a")], "bays": 0.6, "set": 0.2,
        "paint": [(26, "#e7cb98"), (22, "#eddcb8"), (14, "#dfae90"), (12, "#e4d08c"), (12, "#ccd2b8"), (14, "#d3b28c")],
        "stone": ("#dcbd8a", "#c39a66"), "course": 0.32, "stripe": ("#e6dcc6", 0.10),
        "share": (0.34, 0.0, 0.03, 0.06),
        "age": (0.60, 0.42, 0.30, 0.8), "dust": "#a99a80", "cracks": 0.6, "pocks": 0.16,
        "mould": 0.42, "rich": 0.6, "foot": ("#8a8f88", "#9a7a5c", 1.0),
        "roof": ("#aba08c", "#b5876a", "#585551"), "roofs": (0.30, 0.20, 0.2),
        "ground": {"lane": "setts", "side": "slabs", "earth": "#94836a", "stone": "#a59d8f", "sand": 0.12, "wet": 0.35},
        "air": {"hour": 9.8, "lat": 33.9, "sun": 11.6, "haze": 1.7, "tall": 1.1, "hue": "#e4e8ea", "mist": 0.5, "cloud": 0.40},
        "film": {"warm": 5650, "sat": 1.03, "contrast": 1.04},
        "night": {"led": 0.35, "glow": 0.8, "lit": 0.35},
        "horizon": {"far": "beirut", "sprawl": 0.8, "colours": ["#d9c9a8", "#e3d9c4", "#c7a98a", "#cfcabd", "#dcb698"]},
    },
    # Al-Balad: coral stone under white lime, tiers of roshan painted green, blue or left brown, the damp of the sea.
    "jeddah": {
        "up": {"white": 0.3, "black": 0.12, "cement": 0.25, "dish": 0.4, "dish_small": 0.35, "washing": 0.12, "washing2": 0.15, "desert": 0.15, "cooler": 0.25, "reeds": 0.18, "junk": 0.3, "junk2": 0.25, "vent": 0.2, "mast": 0.15}, "stairs": 0.65,
        "wood": [(30, "#4c857f"), (28, "#6e4d34"), (22, "#83a591"), (20, "#8b6c4b")], "bays": 1.0, "set": 0.16,
        "paint": [(28, "#ece5d6"), (22, "#e2d7c1"), (18, "#f1ece1"), (12, "#d8c8a9"), (12, "#dccdb8"), (8, "#cdd6d2")],
        "stone": ("#d8ccb4", "#bfae90"), "course": 0.24,
        "share": (0.06, 0.0, 0.0, 0.05),
        "age": (0.50, 0.70, 0.45, 1.3), "dust": "#b8a88c", "cracks": 0.6,
        "roof": ("#bdb19a", "#bda98c", "#5c5852"), "roofs": (0.10, 0.10, 0.2),
        "ground": {"lane": "slabs", "side": "slabs", "earth": "#a9977b", "stone": "#b0a694", "sand": 0.3, "wet": 0.35},
        "air": {"hour": 16.2, "lat": 21.5, "sun": 11.0, "haze": 5.0, "tall": 0.6, "hue": "#efe9de", "mist": 1.2, "cloud": 0.18},
        "film": {"warm": 5800, "sat": 1.0, "contrast": 1.01},
        "night": {"led": 0.3, "glow": 1.1, "lit": 0.35},
        "horizon": {"far": "jeddah", "sprawl": 0.8, "colours": ["#e2dccf", "#d6ccb8", "#cfc3ab", "#dfe0dc"]},
    },
    "jeddah_hamra": {
        "towers": 26.0,
        "up": {"white": 0.3, "cement": 0.2, "dish": 0.25, "dish_small": 0.2, "cooler": 0.9, "vent": 0.4, "mast": 0.1, "sheet": 0.06}, "stairs": 0.9,
        "wood": [(44, "#b9b6ae"), (24, "#5c4a3c"), (16, "#4c857f"), (16, "#6f7a80")], "bays": 0.8,
        "paint": [(28, "#e6dfd0"), (22, "#d9cdb8"), (18, "#efebe2"), (12, "#cfc0a6"), (12, "#d9c4ae"), (8, "#c8cbc8")],
        "stone": ("#d9cfba", "#c4b393"), "course": 0.5, "share": (0.12, 0.0, 0.0, 0.0),
        "age": (0.35, 0.10, 0.35, 0.5), "dust": "#b8a88c", "cracks": 0.25,
        "roof": ("#bcb3a2", "#bda98c", "#5e5b57"), "roofs": (0.15, 0.30, 0.3),
        "ground": {"lane": "interlock", "side": "slabs", "earth": "#a9977b", "stone": "#b6aea0", "sand": 0.25, "wet": 0.1},
        "air": {"hour": 16.6, "lat": 21.5, "sun": 11.0, "haze": 4.6, "tall": 0.6, "hue": "#efe9de", "mist": 1.1, "cloud": 0.18},
        "night": {"led": 0.75, "glow": 1.2, "lit": 0.5},
        "horizon": {"far": "jeddah", "sprawl": 0.8, "colours": ["#e2dccf", "#d6ccb8", "#cfc3ab", "#dfe0dc"]},
    },
    # Al-Dirah: Najd's mud among the cream blocks of the seventies, Riyadh's own pale limestone, red dust.
    "riyadh": {
        "up": {"white": 0.25, "black": 0.12, "cement": 0.22, "dish": 0.35, "dish_small": 0.3, "washing2": 0.12, "desert": 0.45, "cooler": 0.2, "sheet": 0.06, "junk": 0.2, "vent": 0.2, "mast": 0.12}, "stairs": 0.55,
        "wood": [(44, "#6d4c31"), (22, "#5a7763"), (18, "#a19a8b"), (16, "#7b8b92")], "bays": 0.3,
        "paint": [(28, "#d8c29c"), (22, "#cbb084"), (18, "#e2d6be"), (12, "#c9a988"), (12, "#d5c7ab"), (8, "#c4b9a6")],
        "mud": {"paint": [(28, "#b98c5e"), (22, "#c79b6c"), (18, "#ab7d51"), (12, "#cda97c"), (12, "#b58a62"), (8, "#c19468")],
                "age": (0.35, 0.40, 0.70, 0.9), "cracks": 0.9},
        "stone": ("#c9b38c", "#b4966a"), "course": 0.34, "share": (0.0, 0.0, 0.0, 0.10),
        "age": (0.40, 0.18, 0.70, 0.6), "dust": "#bd9566", "cracks": 0.5,
        "foot": ("#8b7d68", "#8f6a4a", 1.1), "roof": ("#b59d79", "#b79a76", "#59524a"), "roofs": (0.12, 0.14, 0.3),
        "ground": {"lane": "slabs", "side": "interlock", "earth": "#b18a5e", "stone": "#b5a68e", "sand": 0.7, "wet": 0.08},
        "air": {"hour": 15.7, "lat": 24.6, "sun": 11.4, "haze": 4.6, "tall": 1.5, "hue": "#f2dbb6", "mist": 0.6, "cloud": 0.14},
        "film": {"warm": 5900, "sat": 0.99, "contrast": 1.03},
        "night": {"led": 0.35, "glow": 1.0, "lit": 0.3},
        "horizon": {"far": "riyadh", "sprawl": 0.9, "low": True, "colours": ["#d8c5a0", "#cbb48c", "#e0d6c2", "#bfa680"]},
    },
    "town": {
        "paint": [(28, "#b98c5e"), (22, "#c79b6c"), (18, "#ab7d51"), (12, "#cda97c"), (12, "#b58a62"), (8, "#c19468")],
        "age": (0.35, 0.45, 0.75, 1.0), "dust": "#bd9566", "cracks": 0.9, "roof": ("#b18f64", "#b18f64", "#6a5a48"), "roofs": (0.0, 0.0, 0.3),
        "ground": {"lane": "earth", "side": "earth", "earth": "#b18a5e", "stone": "#b5a68e", "sand": 0.9, "wet": 0.1},
        "air": {"hour": 16.1, "lat": 25.0, "sun": 11.4, "haze": 3.6, "tall": 1.5, "hue": "#f2dbb6", "mist": 0.5, "cloud": 0.12},
        "film": {"warm": 5900, "sat": 0.99, "contrast": 1.03},
        "night": {"led": 0.0, "glow": 0.2, "lit": 0.3},
        "horizon": {"far": "najd", "sprawl": 0.0},
    },
    "riyadh_olaya": {
        "towers": 26.0,
        "up": {"white": 0.25, "cement": 0.2, "dish": 0.2, "dish_small": 0.2, "cooler": 0.9, "vent": 0.4, "mast": 0.1}, "stairs": 0.9,
        "wood": [(48, "#a9a69e"), (22, "#5c4c40"), (16, "#6f7a80"), (14, "#d2cdc2")], "bays": 0.8,
        "paint": [(28, "#ddd0b8"), (22, "#cfbd9e"), (18, "#e8e1d2"), (12, "#c7b08e"), (12, "#d6c6ac"), (8, "#c2bdb2")],
        "stone": ("#d3c2a0", "#bda47c"), "course": 0.5, "share": (0.18, 0.0, 0.0, 0.0),
        "age": (0.30, 0.06, 0.55, 0.4), "dust": "#bd9a70", "cracks": 0.2,
        "roof": ("#b9a88c", "#b9a184", "#5d5852"), "roofs": (0.12, 0.30, 0.3),
        "ground": {"lane": "interlock", "side": "slabs", "earth": "#b18f66", "stone": "#b9ad98", "sand": 0.45, "wet": 0.05},
        "air": {"hour": 16.3, "lat": 24.7, "sun": 11.4, "haze": 4.6, "tall": 1.5, "hue": "#f2dbb6", "mist": 0.6, "cloud": 0.14},
        "film": {"warm": 5900, "sat": 0.98, "contrast": 1.03},
        "night": {"led": 0.75, "glow": 1.3, "lit": 0.5},
        "horizon": {"far": "riyadh", "sprawl": 0.9, "low": True, "colours": ["#d8c5a0", "#cbb48c", "#e0d6c2", "#bfa680"]},
    },
    # Bur Dubai: coral and gypsum the colour of the beach, wind towers, and the painted concrete of 1975.
    "dubai": {
        "towers": 26.0,
        "up": {"white": 0.45, "blue": 0.05, "cement": 0.12, "dish": 0.4, "dish_small": 0.4, "washing": 0.15, "washing2": 0.2, "cooler": 0.8, "sheet": 0.08, "junk": 0.2, "vent": 0.35, "mast": 0.12}, "stairs": 0.6,
        "wood": [(36, "#6d4e35"), (26, "#aaa79f"), (20, "#6b8a93"), (18, "#8a7355")], "bays": 0.2,
        "paint": [(26, "#e4dac4"), (22, "#d9c8a6"), (18, "#ece7da"), (12, "#d6bf98"), (12, "#cfd6cf"), (10, "#dcc2a6")],
        "old": {"paint": [(30, "#cdb084"), (24, "#d6bd94"), (18, "#c2a274"), (14, "#dcc9a6"), (8, "#c9ab88"), (6, "#b99a70")],
                "age": (0.30, 0.45, 0.55, 0.9)},
        "stone": ("#d6c49e", "#c0a578"), "course": 0.34, "share": (0.03, 0.0, 0.0, 0.08),
        "age": (0.45, 0.16, 0.50, 0.7), "dust": "#bfa67e", "cracks": 0.4,
        "foot": ("#7f9a98", "#a58a68", 1.2), "roof": ("#bcab8e", "#b8a487", "#5b5650"), "roofs": (0.10, 0.25, 0.3),
        "ground": {"lane": "interlock", "side": "slabs", "earth": "#b3966e", "stone": "#b8ab96", "sand": 0.5, "wet": 0.12},
        "air": {"hour": 16.1, "lat": 25.26, "sun": 11.0, "haze": 6.0, "tall": 0.5, "hue": "#f0e8da", "mist": 1.3, "cloud": 0.14},
        "film": {"warm": 5850, "sat": 0.99, "contrast": 1.01},
        "night": {"led": 0.5, "glow": 1.3, "lit": 0.45},
        "horizon": {"far": "dubai", "sprawl": 0.7, "low": True, "colours": ["#e3dac8", "#d6c8ac", "#cfd2d0", "#dccfb8"]},
    },
    # Downtown Dubai as it stands in 2026: glass, steel and pale stone, washed streets, LED.
    "dubai_downtown": {
        "modern": True, "towers": 40.0, "dust": "#c2ad88", "paint": [(40, "#ece9e2"), (30, "#ddd2bf"), (30, "#e6dfd0")],
        "ground": {"lane": "slabs", "side": "slabs", "earth": "#b99d74", "stone": "#b8b2a6", "sand": 0.3, "wet": 0.1},
        "air": {"hour": 16.2, "lat": 25.20, "sun": 11.2, "haze": 4.2, "tall": 0.6, "hue": "#f0eae0", "mist": 0.9, "cloud": 0.14},
        "film": {"warm": 5950, "sat": 1.02, "contrast": 1.02},
        "night": {"led": 0.9, "glow": 1.2, "lit": 0.5},
        "horizon": {"far": "dubai", "sprawl": 0.7, "low": True, "colours": ["#e6e1d6", "#d6cfc0", "#cfd5d8", "#dccfb8"]},
    },
    # Dubai Marina: white and sand towers shoulder to shoulder round salt water.
    "dubai_marina": {
        "modern": True, "towers": 40.0, "dust": "#c2ad88", "paint": [(40, "#ece9e2"), (30, "#ddd2bf"), (30, "#e6dfd0")],
        "ground": {"lane": "slabs", "side": "slabs", "earth": "#b99d74", "stone": "#b8b2a6", "sand": 0.3, "wet": 0.1},
        "air": {"hour": 16.6, "lat": 25.08, "sun": 11.2, "haze": 4.2, "tall": 0.6, "hue": "#f0eae0", "mist": 0.9, "cloud": 0.14},
        "film": {"warm": 5950, "sat": 1.02, "contrast": 1.02},
        "night": {"led": 0.9, "glow": 1.2, "lit": 0.5},
        "horizon": {"far": "dubai", "sprawl": 0.7, "low": True, "colours": ["#e6e1d6", "#d6cfc0", "#cfd5d8", "#dccfb8"]},
    },
    # Doha's West Bay: glass towers behind the corniche.
    "doha_westbay": {
        "modern": True, "towers": 40.0, "dust": "#c2ad88", "paint": [(40, "#efece4"), (30, "#ddd2bf"), (30, "#e6dfd0")],
        "ground": {"lane": "slabs", "side": "slabs", "earth": "#b99d74", "stone": "#b8b2a6", "sand": 0.3, "wet": 0.1},
        "air": {"hour": 9.4, "lat": 25.32, "sun": 11.2, "haze": 4.2, "tall": 0.6, "hue": "#f0eae0", "mist": 0.9, "cloud": 0.14},
        "film": {"warm": 5950, "sat": 1.02, "contrast": 1.02},
        "night": {"led": 0.9, "glow": 1.2, "lit": 0.5},
        "horizon": {"far": "doha", "sprawl": 0.7, "low": True, "colours": ["#e6e1d6", "#d6cfc0", "#cfd5d8", "#dccfb8"]},
    },
    # Riyadh's King Abdullah Financial District: cut-glass towers on pale stone, dry clear air.
    "riyadh_kafd": {
        "modern": True, "towers": 40.0, "dust": "#c0a07a", "paint": [(40, "#e6dccb"), (30, "#d8c8ae"), (30, "#ece6da")],
        "ground": {"lane": "slabs", "side": "slabs", "earth": "#b8946a", "stone": "#bcb2a2", "sand": 0.35, "wet": 0.05},
        "air": {"hour": 16.3, "lat": 24.76, "sun": 11.4, "haze": 4.6, "tall": 0.6, "hue": "#f1e7d8", "mist": 0.8, "cloud": 0.10},
        "film": {"warm": 5850, "sat": 1.01, "contrast": 1.02},
        "night": {"led": 0.9, "glow": 1.2, "lit": 0.55},
        "horizon": {"far": "riyadh", "sprawl": 0.8, "low": True, "colours": ["#dccbb0", "#d2bd9c", "#e2d6c2", "#c9b697"]},
    },
    # Egypt's New Capital: the business district round the Iconic Tower, in the open desert.
    "capital_cbd": {
        "modern": True, "towers": 40.0, "dust": "#c0a67e", "paint": [(40, "#e9e2d4"), (30, "#dccfb8"), (30, "#efe9de")],
        "ground": {"lane": "slabs", "side": "slabs", "earth": "#b79c72", "stone": "#bbb3a4", "sand": 0.35, "wet": 0.05},
        "air": {"hour": 9.8, "lat": 30.01, "sun": 11.0, "haze": 4.4, "tall": 0.6, "hue": "#efe9dc", "mist": 0.9, "cloud": 0.16},
        "film": {"warm": 5950, "sat": 1.01, "contrast": 1.02},
        "night": {"led": 0.9, "glow": 1.2, "lit": 0.5},
        "horizon": {"far": "cairo", "sprawl": 0.3, "low": True, "colours": ["#ddd0b8", "#d3c3a4", "#e4dac8", "#cdbb9c"]},
    },
    "deira": {
        "towers": 26.0,
        "up": {"white": 0.5, "blue": 0.05, "cement": 0.12, "dish": 0.5, "dish_small": 0.5, "washing": 0.2, "washing2": 0.25, "cooler": 0.9, "sheet": 0.10, "junk": 0.25, "vent": 0.35, "mast": 0.12}, "stairs": 0.7,
        "wood": [(30, "#6d4e35"), (30, "#aaa79f"), (20, "#6b8a93"), (20, "#8a7355")], "bays": 0.3,
        "paint": [(26, "#e2d8c3"), (22, "#d6c6a8"), (18, "#eae5d8"), (12, "#d3bd98"), (12, "#cad4d2"), (10, "#dcbfa4")],
        "old": {"paint": [(30, "#cdb084"), (24, "#d6bd94"), (18, "#c2a274"), (14, "#dcc9a6"), (8, "#c9ab88"), (6, "#b99a70")],
                "age": (0.30, 0.45, 0.55, 0.9)},
        "stone": ("#d6c49e", "#c0a578"), "course": 0.34, "share": (0.03, 0.0, 0.0, 0.08),
        "age": (0.55, 0.16, 0.50, 0.7), "dust": "#bfa67e", "cracks": 0.4,
        "foot": ("#7f9a98", "#a58a68", 1.2), "roof": ("#bcab8e", "#b8a487", "#5b5650"), "roofs": (0.10, 0.25, 0.3),
        "ground": {"lane": "interlock", "side": "slabs", "earth": "#b3966e", "stone": "#b8ab96", "sand": 0.45, "wet": 0.2},
        "air": {"hour": 9.2, "lat": 25.27, "sun": 11.0, "haze": 6.0, "tall": 0.5, "hue": "#eee9de", "mist": 1.3, "cloud": 0.14},
        "film": {"warm": 5800, "sat": 0.99, "contrast": 1.01},
        "night": {"led": 0.45, "glow": 1.4, "lit": 0.5},
        "horizon": {"far": "dubai", "sprawl": 0.7, "low": True, "colours": ["#e3dac8", "#d6c8ac", "#cfd2d0", "#dccfb8"]},
    },
    "abudhabi": {
        "towers": 26.0,
        "up": {"white": 0.35, "cement": 0.1, "dish": 0.3, "dish_small": 0.2, "cooler": 1.0, "vent": 0.45, "mast": 0.08}, "stairs": 0.9,
        "wood": [(48, "#b9b8b2"), (20, "#5c4c40"), (18, "#7a8a90"), (14, "#d8d4ca")], "bays": 0.8,
        "paint": [(28, "#e9e4d9"), (22, "#dcd2bf"), (18, "#f0ede6"), (12, "#d3c4aa"), (12, "#d9ccb8"), (8, "#c9cfd0")],
        "stone": ("#dcd2bd", "#c8b89a"), "course": 0.5, "share": (0.18, 0.0, 0.0, 0.0),
        "age": (0.22, 0.05, 0.30, 0.4), "dust": "#c2b294", "cracks": 0.15,
        "roof": ("#c0b7a6", "#bfb09a", "#63605c"), "roofs": (0.12, 0.35, 0.3),
        "ground": {"lane": "interlock", "side": "slabs", "earth": "#bba788", "stone": "#bfb6a6", "sand": 0.3, "wet": 0.05},
        "air": {"hour": 9.0, "lat": 24.48, "sun": 11.2, "haze": 5.6, "tall": 0.5, "hue": "#eeebe4", "mist": 1.2, "cloud": 0.12},
        "night": {"led": 0.85, "glow": 1.2, "lit": 0.5},
        "horizon": {"far": "abudhabi", "sprawl": 0.5, "colours": ["#e6e1d6", "#d6cfc0", "#cfd5d8", "#ddd4c4"]},
    },
    # Baghdad: yellow brick of the Tigris' own silt, shanasheel over the lane, iron and dust.
    "baghdad": {
        "up": {"steel": 0.12, "black": 0.12, "white": 0.18, "cement": 0.12, "dish": 0.55, "dish_small": 0.45, "washing": 0.2, "washing2": 0.2, "desert": 0.6, "bars": 0.2, "reeds": 0.12, "bricks": 0.12, "junk": 0.35, "junk2": 0.3, "vent": 0.2, "mast": 0.2}, "stairs": 0.6,
        "wood": [(44, "#62452d"), (22, "#5d7d86"), (18, "#4f705c"), (16, "#8a7a62")], "bays": 0.15, "set": 0.18,
        "paint": [(28, "#cfb98e"), (24, "#c2a877"), (18, "#d9c9a4"), (12, "#b89a6c"), (10, "#c9bca4"), (8, "#c6a184")],
        "stone": ("#cbb68c", "#b69a6a"), "brick": ("#c39f62", 0.24, 0.072), "mortar": "#b5a585",
        "share": (0.0, 0.46, 0.16, 0.10),
        "brick_role": {"share": (0.0, 1.0, 0.0, 0.0)},
        "age": (0.60, 0.40, 0.70, 1.1), "dust": "#b39a72", "cracks": 0.7, "pocks": 0.10,
        "foot": ("#6f8a86", "#86603f", 1.1), "roof": ("#a89a80", "#b09668", "#56514b"), "roofs": (0.45, 0.12, 0.24),
        "ground": {"lane": "interlock", "side": "earth", "earth": "#a18660", "stone": "#aa9f8a", "sand": 0.55, "wet": 0.35},
        "air": {"hour": 16.0, "lat": 33.3, "sun": 11.0, "haze": 6.0, "tall": 1.4, "hue": "#f2dcb0", "mist": 0.8, "cloud": 0.15},
        "film": {"warm": 5950, "sat": 0.98, "contrast": 1.02},
        "night": {"led": 0.3, "glow": 1.0, "lit": 0.3},
        "horizon": {"far": "baghdad", "sprawl": 1.0, "low": True, "colours": ["#c6ac7c", "#b89c6e", "#d6c7a4", "#a98f68"]},
    },
    # Tripoli's medina: lime over lime, sea-blue and green at the doors; Italian stucco outside its walls.
    "tripoli": {
        "up": {"white": 0.25, "blue": 0.12, "steel": 0.12, "dish": 0.5, "dish_small": 0.45, "washing": 0.3, "washing2": 0.3, "bars": 0.2, "cooler": 0.15, "reeds": 0.12, "bricks": 0.08, "junk": 0.25, "vent": 0.2, "mast": 0.15}, "stairs": 0.5,
        "wood": [(40, "#3f7a62"), (30, "#4d86a6"), (16, "#8fb6c4"), (14, "#6b4c34")], "bays": 0.8, "set": 0.2,
        "paint": [(30, "#ece8dd"), (22, "#e2dac8"), (16, "#c9dbe0"), (12, "#dfcfae"), (12, "#efe9da"), (8, "#d9b694")],
        "stone": ("#d6c5a2", "#bfa57a"), "course": 0.32, "share": (0.04, 0.0, 0.0, 0.16),
        "age": (0.50, 0.50, 0.35, 1.2), "dust": "#b4a184", "cracks": 0.7, "pocks": 0.07,
        "new": {"mould": 0.6, "rich": 0.6},
        "foot": ("#7fa6b4", "#7fa08c", 1.15), "roof": ("#c4bba8", "#bda98c", "#5c5954"), "roofs": (0.10, 0.10, 0.2),
        "ground": {"lane": "slabs", "side": "slabs", "earth": "#a99474", "stone": "#aea594", "sand": 0.3, "wet": 0.35},
        "air": {"hour": 15.8, "lat": 32.9, "sun": 11.6, "haze": 2.2, "tall": 0.9, "hue": "#ebe9e2", "mist": 0.6, "cloud": 0.28},
        "film": {"warm": 5700, "sat": 1.02, "contrast": 1.03},
        "night": {"led": 0.3, "glow": 0.8, "lit": 0.3},
        "horizon": {"far": "tripoli", "sprawl": 0.8, "low": True, "colours": ["#e6e0d2", "#d9cdb4", "#cfc2a8", "#dfd8cc"]},
    },
    # Algiers the white: the Casbah's steps, and the French front with its blue shutters.
    "algiers": {
        "up": {"white": 0.2, "blue": 0.2, "steel": 0.12, "dish": 0.8, "dish_small": 0.7, "washing": 0.4, "washing2": 0.4, "bars": 0.08, "cooler": 0.12, "junk": 0.2, "vent": 0.4, "mast": 0.25}, "stairs": 0.5,
        "wood": [(36, "#4682a4"), (26, "#3f7a62"), (20, "#93b9c6"), (18, "#7a5a40")], "bays": 0.8, "set": 0.22,
        "paint": [(32, "#efece4"), (22, "#e6dfd0"), (16, "#f2f0ea"), (12, "#cfdde2"), (10, "#dccfb4"), (8, "#dcc0a2")],
        "stone": ("#d8cbb0", "#c0aa84"), "course": 0.32, "share": (0.03, 0.0, 0.0, 0.10),
        "age": (0.60, 0.55, 0.18, 1.2), "dust": "#a89a84", "cracks": 0.7,
        "new": {"mould": 0.85, "rich": 1.0},
        "foot": ("#8fb0c0", "#8fa79a", 1.1), "roof": ("#c6bfb0", "#b9795a", "#5e5c58"), "roofs": (0.28, 0.12, 0.2),
        "ground": {"lane": "setts", "side": "slabs", "earth": "#938570", "stone": "#9c968a", "sand": 0.1, "wet": 0.4},
        "air": {"hour": 10.2, "lat": 36.8, "sun": 11.6, "haze": 1.7, "tall": 1.0, "hue": "#e3e8ea", "mist": 0.6, "cloud": 0.42},
        "film": {"warm": 5650, "sat": 1.03, "contrast": 1.04},
        "night": {"led": 0.3, "glow": 0.8, "lit": 0.35},
        "horizon": {"far": "algiers", "sprawl": 0.8, "colours": ["#ebe7dd", "#ded5c4", "#d3cbbd", "#e3d6c2"]},
    },
}


# A window's width, height, and its sill's over the floor, by the style's name (metres; city_map.gd, WINDOWS).
WINDOWS = {"najdi": (0.7, 0.8, 1.5), "gulf": (0.9, 1.3, 0.9), "cairene": (1.0, 1.7, 0.8), "damascene": (0.9, 1.5, 0.9), "gulf_modern": (2.6, 2.0, 0.6),
           "hijazi": (0.9, 1.6, 0.8), "baghdadi": (0.9, 1.5, 0.9), "maghrebi": (0.8, 1.2, 1.2)}
LAID = {"setts": 0.0, "slabs": 1.0, "interlock": 2.0, "earth": 3.0}


def linear(c):
    """'#rrggbb' as the light it sends back, 0 to 1 each."""
    v = [int(c[i:i + 2], 16) / 255.0 for i in (1, 3, 5)]
    return [x / 12.92 if x <= 0.04045 else ((x + 0.055) / 1.055) ** 2.4 for x in v]


# The sea: a town's own water (its deep and its bank, as the map's files write a colour) and the sea past it, each pair
# one and the same from the air. Who is not here keeps what the map says, and import_look.py's river colour.
GULF, MIDDLE_SEA = ((0.07, 0.50, 0.54), (0.36, 0.70, 0.68), "#122530"), ((0.05, 0.42, 0.58), (0.30, 0.66, 0.70), "#0e2538")
WATER = {"beirut": MIDDLE_SEA, "algiers": MIDDLE_SEA, "tripoli": MIDDLE_SEA, "jeddah": (None, None, "#0b4a5a"), "jeddah_hamra": GULF, "dubai": GULF,
         "deira": GULF, "abudhabi": GULF, "dubai_downtown": GULF, "dubai_marina": GULF, "doha_westbay": GULF}


def role(spec):
    """What kind of wall one of the export's `building` materials is."""
    p, name = spec["params"], str(spec["textures"].get("albedo_tex", ""))
    tint = p.get("tint", [1, 1, 1, 1])
    if "mud" in name or "clay_plaster" in name:
        return "mud"
    if "sandstone" in name or "ashlar" in name:
        return "stone"
    if "brick" in name:
        return "brick_role"
    if p.get("worn", 0) > 0:
        return "old"
    if min(tint[:3]) > 0.995 and p.get("whitewash", 0) < 0.05:
        return "trim"            # (a style's own pieces, each already its colour)
    if "concrete_wall" in name:
        return "concrete"
    return "new"


def row(name, kind=None):
    """The district's row over PLAIN's, with its own row for `kind` over that."""
    out, own = dict(PLAIN), CITIES.get(name, {})
    # (`stone` and `brick` are also what they are built of: only a row of its own counts here.)
    for part in (own, own[kind] if kind and isinstance(own.get(kind), dict) else {}):
        for k, v in part.items():
            out[k] = {**out[k], **v} if isinstance(v, dict) and isinstance(out.get(k), dict) else v
    if kind == "stone":
        out["share"] = (1.0, 0.0, 0.0, 0.0)
    return out


def shares(colours, n):
    """`n` colours of [(of a hundred, "#rrggbb")], each with the share of all that is before its end."""
    out, total, upto = [], float(sum(w for w, _ in colours)), 0.0
    for i in range(n):
        w, c = colours[min(i, len(colours) - 1)]
        upto = 1.0 if i >= len(colours) - 1 else upto + w / total
        out.append(linear(c) + [upto])
    return out


def walls(name, kind, style):
    """The wall master's numbers for the district (city_materials.py): {parameter: four numbers}."""
    r = row(name, kind)
    out = {"paint%d" % i: c for i, c in enumerate(shares(r["paint"], 6))}
    out.update({
        "stone_a": linear(r["stone"][0]) + [r["course"]],
        "stone_b": linear(r["stone"][1]) + [r["towers"]],
        "stripe": linear(r["stripe"][0]) + [r["stripe"][1]],
        "clay": linear(r["brick"][0]) + [r["brick"][2]],
        "mortar": linear(r["mortar"]) + [r["brick"][1]],
        "share": list(r["share"]),
        "age": list(r["age"]),
        "dust": linear(r["dust"]) + [r["cracks"]],
        "foot_a": linear(r["foot"][0]) + [r["foot"][2]],
        "foot_b": linear(r["foot"][1]) + [r["rich"]],
        "roof_a": linear(r["roof"][0]) + [r["roofs"][0]],
        "roof_b": linear(r["roof"][1]) + [r["roofs"][1]],
        "roof_c": linear(r["roof"][2]) + [r["roofs"][2]],
        "win": list(WINDOWS.get(style, WINDOWS["gulf"])) + [r["mould"]],
        "more": [1.0 if r["posts"] == "timber" else 0.0, 0.0 if kind == "trim" else 1.0, r["pocks"], 1.0 if kind == "mud" or name == "town" else 0.0],
    })
    return out


def woods(name):
    """The openings master's: what the woodwork is painted, and `craft` (bays painted, weathered, how deep the glass)."""
    r = row(name)
    return {**{"wood%d" % i: c for i, c in enumerate(shares(r["wood"], 4))}, "craft": [r["bays"], 0.4 + 0.6 * r["age"][0], r["set"], 0.0]}


def street(name, spec, index):
    """The ground master's for one of the export's `ground` materials; None: a lawn, a sea wall, left as it is."""
    g, p, name_of = row(name)["ground"], spec["params"], str(spec["textures"].get("albedo_tex", ""))
    if "asphalt" in name_of:
        kind, laid = 3.0, 0.0
    elif index == 0:
        kind, laid = 0.0, LAID[g["lane"]] if g["lane"] != "slabs" else 0.0
    elif "dirt" in name_of or "sandstone" in name_of or "mud" in name_of:
        return None
    else:
        side = p.get("metres", 2.0) < (0.7 if "PavingStones" in name_of else 1.6)
        kind, laid = (2.0, LAID[g["side"]]) if side else (1.0, LAID[g["lane"]])
    return {"earth_c": linear(g["earth"]) + [g["sand"]], "stone_c": linear(g["stone"]) + [g["wet"]], "kind": [kind, laid, 0.0, 0.0]}


def house(name, kind, poly):
    """What one house of the plan is painted and built of, as the walls' shader has it (WowWalls.ush, WowHouse
    and WowWalls): (its paint as light, "stone" | "brick" | "topped": bare brick over the finished floors |
    "plaster"). For whoever sets something of the house's own colour on its wall. `poly`: its outline in
    data/maps, in metres; `kind`: role() of its walls. (Of a long block's houses: the first.)"""
    def four(x, y):
        k = [v % 1.0 for v in (x * 0.1031, y * 0.1030, x * 0.0973, y * 0.1099)]
        d = k[0] * (k[3] + 33.33) + k[1] * (k[2] + 33.33) + k[2] * (k[0] + 33.33) + k[3] * (k[1] + 33.33)
        x, y, z, w = (v + d for v in k)
        return [v % 1.0 for v in ((x + y) * z, (x + z) * y, (y + z) * w, (z + w) * x)]
    # (The house's number: WowFacades.cpp, FWowPlan::Load.)
    a, b = (int(math.floor(sum(p[i] for p in poly) / len(poly) * 3.0 + 0.5)) & 0xFFFFFFFF for i in (0, 1))
    seed = (a ^ ((b * 2654435761 + 0x9E3779B9 + (a << 6) + (a >> 2)) & 0xFFFFFFFF)) % 1024
    r, own, more = row(name, kind), four(seed + 1.0, 7.0), four(seed + 212.7, 218.7)
    paint = next(c for c in shares(r["paint"], 6) if own[0] <= c[3])[:3]
    paint = [v * (0.90 + 0.20 * own[1]) for v in paint]
    grey = 0.3 * paint[0] + 0.59 * paint[1] + 0.11 * paint[2]
    paint = [v + (grey * k - v) * 0.35 * own[2] for v, k in zip(paint, (1.03, 1.0, 0.95))]
    stone, brick, topped, _ = r["share"]
    of = "stone" if more[0] < stone else "brick" if more[0] < stone + brick else "topped" if more[0] < stone + brick + topped else "plaster"
    return paint, of
