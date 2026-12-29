"""THE KIT: fronts of streets, made by script. One page; read it, copy cairene.py, write your style.

WHAT IT DOES
  Godot's city keeps its layout (footprints, heights, floors, real doors and shops, collision). What is SEEN on
  a wall above the ground is taken out and made anew here, of pieces modelled in Python and placed as
  instances: the wall is really cut at each opening, and the piece brings its own reveal, frame, leaves, glass.
    Tools/godot/export_city_raw.gd   writes Import/Cities/<city>/fronts.json: every building's outline,
                                     height, floors, colour, its doors, shops and the windows one shoots through
    Tools/kit/<style>.py             YOUR FILE: the pieces, the courses, the characters of a style. Data and drawing
    Tools/kit/build.py <city>        plain Python, no editor: models the pieces, lays them out on the city,
                                     writes Import/Cities/<city>/kit/ (pieces, cuts, courses, places)
    Tools/import_city.py <city>      cuts the walls by it and calls Tools/import_fronts.py, which makes the
                                     Nanite meshes and the instances
  Style modules never touch each other nor the files above. mesh.py: the mason's and smith's tools (bevelled
  box, plate, sweep, lathe, tube, lattice, louvres, arches). parts.py: joinery all styles share (louvred leaf,
  casement, railing, shutters, awning, air conditioner ...).

AXES   x along the wall to the right (seen from the street), y up, z out to the street; metres; z = 0: the wall.

A PIECE
    kit = Style("cairene")
    @kit.piece("tall", role="window", w=1.1, h=2.0, weight=3, states={"shut": 2, "open": 1}, variants=2)
    def tall(m, p):                 # p.w, p.h: the hole; p.deep: how far in the wall its back is; p.state; p.rng
        m.recess(opening(p.w, p.h), p.deep)                 # the hole made good, the house's own plaster
        parts.casement(m, p.w, p.h, -p.deep, PAINT)
  Origin: the middle of the hole's foot, on the wall's face. A `w` x `h` rectangle is cut out of the wall there
  (cut=False: nothing is cut); give the back of the hole something to see, or one looks into the hollow house.
  Each state and variant is a mesh of its own; a house picks its pieces once, each bay picks its state.
  `thin=True` (as given) also makes it 14 cm deep, for houses one can go into, whose rooms begin behind the
  wall: it then needs a back to its box (m.recess's `back`, or parts.casement's own).
  Roles (what a character's columns ask for):
    window  hole (a REAL window, cut by Godot 1.0 x 1.7 m: a frame round it, nothing across it)  bay  balcony
    low (a ground floor's window)  door (a shut one)  real_door (1.2 x 2.3 m, open: a surround, nothing across)
    shop (a blank wall's)  shopfront (before a real shop: Godot's glass is gone, nothing across below 2.6 m
    if one can walk in)  arch, portal (a house of prayer's)  loose (no hole: air conditioners, dishes, merlons ...)
  Rules: under 2.6 m nothing sticks out more than 12 cm; above it at most 1.2 m; nothing hangs in the air.
  SURFACES: WOOD PAINT IRON STONE PLASTER CONCRETE BRICK CLOTH METAL BRASS CABLE STONE2 TILE STEEL TIMBER LEAF,
  WALL (the house's own), (GLASS,) and (SHOP,). PAINT and CLOTH take the house's paint, STONE its trim colour,
  STONE2 the second stone of ablaq. Put bevels on all that catches light; m.settle() bends the piece a little.
  Weathering comes by itself: baked occlusion (build.py) becomes dust and soot, edges lose their paint.

  For a house of prayer's window: of=(1.0, 3.035), down=0.62 say what opening the piece is drawn round, where it is larger
  than that (cairene.mamluk_bay: a recess the height of the wall); where it has not the room the next `arch` piece stands.
  fill=True, cut=False: a panel of a tower's skin, drawn w x h and stretched over its whole column and floor (the character
  then has margin=0; its ground floor takes the piece as role "low" with lows=1). It lies on the wall: z from 0 out.
  m.pane(..., dim=True): no glass, the unlit room behind a lattice, with a lamp in it at night.
  What every city has need not be made again: kit.borrow("cairene", "ac", "dish", "pipe", "roller", courses=("string",)).

A COURSE  runs round the house, mitred at its corners: kit.course("cornice", [(out, up), ...], STONE,
  every=0.44, piece=[("modillions", 5), ("modillion", 1)]). The profile's points go from its lower inner end out and up and back in to the
  wall; `piece`s (role "loose") are set along it `every` metres: the one that is five in a row, then single ones. `cap=True`: a coping, its profile measured from the parapet's
  outer face at the parapet's top, right over to its inner face (-0.25).

A CHARACTER  is one kind of house: kit.character("khedivial", weight=3, when=lambda b: b.levels >= 3, ...)
    bay=(2.6, 3.4)    how wide its columns are            columns=[("BW", 2), ("W", 1)]: from the middle
    outwards, over and over: W window, B balcony, M bay, - blank (by floor: floors={1: "MW"}, top="W")
    window=, balcony=, bay_=, low=, door=, shop=, hole=, real_door= ...: {piece: weight} (none: all of the role)
    mix=0.08          how often a bay has another piece than its house's own
    sill=0.85         a window's foot above the floor (a piece's own `sill` comes first)
    shops=0.4         the share of ground bays on open streets that are shops;  lows=0.5: with a low window
    courses=[("plinth", 0), ("string", 1), ("cornice", "top"), ("coping", "cap")]   floor line, "top", "cap"
    finish=[("ashlar", 0, 1)]  the wall from one floor line to another: ashlar, ablaq, brick; how this city's look:
                      kit.finishes = {"ashlar": {"numbers": {"course": 0.4}, "colours": {"body": (0.5, 0.45, 0.36, 1)}}}
                      (numbers: brick 0/1, course (m), striped 0..1; colours: body, second (times body)); any new name is one more
    frame=0.3         a concrete frame shown at each column and floor (brick infill)
    paints=[...], trims=[...]   linear colours 0..1: 0.25-0.35 is light stone under dust, 0.4 newly painted, more glares;  extras=[("ac", 0.3, "under"), ("dish", 0.4, "roof")]
  kit.wall = (0.30, 0.216, 0.128): the mean colour of the city's own plaster (the pieces' WALL and PLASTER are laid on it).
  kit.pick = function(b, city): a character's name, to choose by hand (by district, by kind).

SEE IT  (seconds, no Unreal)
    python3 Tools/kit/see.py cairene                 a sheet of all pieces      -> Saved/kit/cairene.bmp
    python3 Tools/kit/see.py cairene tall,iron_a     those only, close
    python3 Tools/kit/see.py cairene --street 3      a street of made-up houses of each character (3: a seed)
    python3 Tools/kit/see.py cairene --city cairo 82 40 104 24   the real city from (x, z) towards (x, z)
THEN  in the engine: Tools/import_city.py cairo (4 minutes; it lays out by itself), Tools/look.sh for pictures.
      Tools/import_city.py cairo x=100 z=30 radius=110     only what stands there (quicker; the whole city again at the end)
      Tools/import_fronts.py cairo             the pieces again, the walls' holes as they are (a piece's look has changed)
      Tools/import_fronts.py cairo materials   Shaders/WowFronts.ush has changed
"""

from .mesh import *            # noqa: F401,F403
from . import mesh             # noqa: F401
import types


class Piece:
    def __init__(self, name, role, make, w=1.0, h=1.0, weight=1.0, states=None, variants=1, deep=0.32, thin=None, cut=True,
                 stretch=(0.9, 1.12), sill=None, floors=(0, 99), settle=0.0025, room=0.0, **more):
        self.name, self.role, self.make = name, role, make
        self.w, self.h, self.weight, self.deep, self.cut = w, h, weight, deep, cut and role != "loose"
        self.states = states or {"": 1.0}
        self.variants, self.stretch, self.sill, self.floors, self.settle = variants, stretch, sill, floors, settle
        self.thin = thin if thin is not None else role in ("window", "low", "door", "bay", "balcony", "shop")
        self.room = room                      # more free wall it wants on each side than its own size
        self.more = more
        self.box = None                       # what it takes up (x0, y0, z0, x1, y1, z1), once it is made

    def meshes(self):
        """Every mesh of it: (its key, state, variant, thin)."""
        for s in self.states:
            for v in range(self.variants):
                for t in ((False, True) if self.thin else (False,)):
                    yield self.key(s, v, t), s, v, t

    def key(self, state, variant, thin):
        return self.name + ("-" + state if state else "") + ("-%d" % variant if self.variants > 1 else "") + ("-thin" if thin else "")

    def model(self, state="", variant=0, thin=False):
        import random
        import zlib
        seed = zlib.crc32(self.key(state, variant, thin).encode())
        m = mesh.Mesh(seed)
        p = types.SimpleNamespace(w=self.w, h=self.h, deep=0.14 if thin else self.deep, thin=thin, state=state, variant=variant, rng=random.Random(seed + 1))
        self.make(m, p)
        if self.settle:
            m.settle(self.settle, seed=seed % 1000)
        m.wind()
        return m


class Style:
    def __init__(self, name):
        self.name = name
        self.pieces, self.courses, self.characters = {}, {}, {}
        self.pick = None
        self.borrowed = set()
        self.wall = (0.30, 0.216, 0.128)      # the mean colour (linear) of the city's own plaster, which a house's tint is laid on
        self.finishes = {}                    # {"ashlar": {"numbers": {"course": 0.4}, "colours": {"body": (r, g, b, 1)}}}: this city's stone

    def piece(self, name, role, **more):
        def keep(make):
            self.pieces[name] = Piece(name, role, make, **more)
            return make
        return keep

    def course(self, name, profile, s, every=0.0, piece=(), out=0.0, down=0.0, cap=False, inset=0.0):
        self.courses[name] = types.SimpleNamespace(name=name, profile=profile, s=s, every=every, piece=piece, out=out, down=down, cap=cap, inset=inset)

    def borrow(self, other, *pieces, courses=()):
        """Another style's pieces and courses as this one's own (what every city has: air conditioners, dishes, pipes, a roller
        shutter). A row (`dentils`) comes with its single one (`dentil`) only when both are named."""
        its = style(other)
        self.borrowed.add(other)
        for n in pieces:
            self.pieces[n] = its.pieces[n]
        for n in courses:
            self.courses[n] = its.courses[n]
            for q, _ in its.courses[n].piece:
                self.pieces[q] = its.pieces[q]

    def character(self, name, **values):
        self.characters[name] = Character(name, **values)

    def of_role(self, role):
        return [p for p in self.pieces.values() if p.role == role]


class Character:
    def __init__(self, name, weight=1.0, when=None, bay=(2.7, 3.4), margin=0.5, columns=(("W", 1),), floors=None, top=None, sill=0.85, shops=0.35, lows=0.6,
                 courses=(), finish=(), frame=0.0, paints=((0.16, 0.09, 0.05),), trims=((0.62, 0.54, 0.42),), extras=(), blank=0.04, mix=0.08, **roles):
        self.name, self.weight, self.when, self.bay, self.margin = name, weight, when, bay, margin
        self.columns = [(c, 1) if isinstance(c, str) else c for c in columns]
        self.floors, self.top, self.sill, self.shops, self.lows = floors or {}, top, sill, shops, lows
        self.courses, self.finish, self.frame, self.paints, self.trims, self.extras = courses, finish, frame, paints, trims, extras
        self.blank = blank                    # the share of bays left as bare wall
        self.mix = mix                        # how often a bay has another piece than its house's own
        self.roles = {k.strip("_"): v for k, v in roles.items()}


def style(name):
    """The style's module by its name."""
    import importlib
    return importlib.import_module("kit." + name).kit


# Which module dresses a city, by the style Godot gives its district.
STYLE_OF = {"cairene": "cairene", "damascene": "damascene", "hijazi": "hijazi", "baghdadi": "baghdadi", "gulf": "gulf", "gulf_modern": "gulf_modern", "maghrebi": "maghrebi", "najdi": "najdi"}


def style_of(record):
    """The city's own style, or None where nobody has written it yet."""
    import os
    name = STYLE_OF.get(record.get("style", ""), "")
    return style(name) if name and os.path.exists(os.path.join(os.path.dirname(os.path.abspath(__file__)), name + ".py")) else None
