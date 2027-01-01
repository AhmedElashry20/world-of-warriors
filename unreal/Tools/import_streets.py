"""The life of the streets: brings in the things Tools/make_streets.py made (once, "kit"), and sets them out in a
district's level by rules, the same for everyone. Run in the editor, after import_city.py has made the level:

    import_streets.py kit                 the assets (/Game/Streets): only when the shapes or pictures changed
    import_streets.py kit held            ... with the large pictures (grains, carpets, cars) left as they are
    import_streets.py kit harm            only the loose fruit, the fire, and what a hit car or stall is made of
    import_streets.py kit sold            only what the shops set out before their doors (streets/sold.py; import_sold.py sets it out)
    import_streets.py kit mosques         only the mosques' windows, portals and cresting (streets/mosque.py; import_mosques.py sets them out)
    import_streets.py kit cars            only the cars' paint
    import_streets.py kit rugs            only the sheet of carpets
    import_streets.py kit walls           only what nearly everything solid is drawn with
    import_streets.py cairo [damascus...]  the districts' levels; safe to run again
    import_streets.py cairo only           the things alone, not the navigation and the starts (for a look)
"""

import json
import math
import os
import sys

import unreal

HERE = os.path.dirname(os.path.abspath(__file__))
REPO = os.path.dirname(os.path.dirname(HERE))
FROM = os.path.join(REPO, "unreal", "Import", "Streets")
for p in (HERE, os.path.join(HERE, "streets")):
    if p not in sys.path:
        sys.path.insert(0, p)

EAL = unreal.EditorAssetLibrary
LIB = unreal.WowStreetLibrary
MESHES = "/Game/Streets/Meshes"
SURFACES = "/Game/Streets/Surfaces"
# What a bullet finds under it (Config/DefaultEngine.ini, PhysicalSurfaces): the number each name has there.
NUMBERS = {"rock": 3, "gravel": 4, "sand": 2, "metal": 7, "wood": 8, "cloth": 9, "plaster": 10, "glass": 11, "clay": 12, "concrete": 13}


def say(text):
    unreal.log_warning("[streets] " + text)   # (a warning shows on a commandlet's output)


def surfaces():
    """A physical material for each stuff the shapes name."""
    tools, out = unreal.AssetToolsHelpers.get_asset_tools(), {}
    for name, number in NUMBERS.items():
        path = "%s/PM_%s" % (SURFACES, name)
        m = EAL.load_asset(path) if EAL.does_asset_exist(path) else tools.create_asset("PM_" + name, SURFACES, unreal.PhysicalMaterial, unreal.PhysicalMaterialFactoryNew())
        m.set_editor_property("surface_type", getattr(unreal.PhysicalSurface, "SURFACE_TYPE%d" % number))
        EAL.save_loaded_asset(m)
        out[name] = m
    return out


def materials():
    """The materials as they are, by the names the shapes use."""
    home = "/Game/Streets/Materials/"
    names = dict(street="M_Street", cloth="M_StreetCloth", print="M_StreetPrint", mural="M_StreetMural", rug="M_StreetRug", banner="MI_StreetBanner", glow="M_StreetGlow",
                 water="M_StreetWater", fall="M_StreetFall", steam="M_StreetSteam", fire="M_StreetFire", **{"car_" + n: "MI_StreetCar_" + n for n in ("sedan", "classic", "minibus", "pickup")})
    return {k: EAL.load_asset(home + v) for k, v in names.items()}


def kit(opts):
    """The things as assets. `shapes`: only these (after a comma each), with the materials left as they are."""
    if not os.path.exists(os.path.join(FROM, "streets.json")):
        return unreal.log_error("[streets] nothing in %s: run python3 Tools/make_streets.py first" % FROM)
    import street_materials
    if "harm" in opts:
        # (Only what a stall and a car turn into when they are hit: the rest stays as it is.)
        street_materials.harm(*[EAL.load_asset("%s/%s" % (street_materials.TEXTURES, n)) for n in ("T_StreetGrain", "T_StreetRelief")])
        with open(os.path.join(FROM, "streets.json"), encoding="utf-8") as f:
            opts = dict(opts, shapes=",".join(m["name"] for m in json.load(f)["meshes"] if m["name"].startswith("loose_") or m["name"] == "flames"))
    elif "sold" in opts:
        with open(os.path.join(FROM, "streets.json"), encoding="utf-8") as f:
            opts = dict(opts, shapes=",".join(m["name"] for m in json.load(f)["meshes"] if m["name"].startswith("sold_")))
    elif "mosques" in opts:
        with open(os.path.join(FROM, "streets.json"), encoding="utf-8") as f:
            opts = dict(opts, shapes=",".join(m["name"] for m in json.load(f)["meshes"] if m["name"].startswith("mosq_")))
    elif "canopies" in opts:
        with open(os.path.join(FROM, "streets.json"), encoding="utf-8") as f:
            opts = dict(opts, shapes=",".join(m["name"] for m in json.load(f)["meshes"] if m["name"].startswith("canopy_")))
    elif "walls" in opts:
        held = lambda n: EAL.load_asset("%s/%s" % (street_materials.TEXTURES, n))  # noqa: E731
        street_materials.solid(held("T_StreetGrain"), held("T_StreetRelief"))
        street_materials.harm(held("T_StreetGrain"), held("T_StreetRelief"))
        return
    elif "rugs" in opts:
        return street_materials.picture("T_StreetCarpets", os.path.join(FROM, "carpet.png"), "colour")
    elif "cars" in opts:
        # (Their paint's master alone, with the pictures already in: the four cars' instances follow it.)
        held = lambda n: EAL.load_asset("%s/%s" % (street_materials.TEXTURES, n))  # noqa: E731
        street_materials.car_paint({k: held("T_Street_sedan_" + k) for k in ("diff", "mre", "nor")}, held("T_StreetGrain"))
        return
    elif "shapes" not in opts:
        import import_fx
        import_fx.weather()      # (what the weather tells the materials: made there, read here)
        street_materials.make(FROM, REPO, "held" in opts)
    if "materials" not in opts:
        only = [n for n in opts.get("shapes", "").split(",") if n and n != "1"]
        said = LIB.make_meshes(os.path.join(FROM, "streets"), MESHES, materials(), surfaces(), only)
        say(said or "NO shapes were made")


# How far each kind of thing is drawn (metres; 0: always), by how its name begins; the first that fits.
SEEN = (("litter", 45), ("number", 40), ("cartons_1", 90), ("posters", 90), ("drip", 60), ("plate", 80), ("mark", 0), ("meters", 90), ("wall_lamp", 110), ("steam", 45), ("smoke", 90), ("advert", 0), ("wires", 170), ("wall_goods", 130),
        ("shop", 0), ("up_", 0), ("yard", 0), ("kiosk", 0), ("shelter", 0), ("sedan", 0), ("classic", 0), ("minibus", 0), ("microbus", 0), ("pickup", 0), ("taxi", 0), ("strip", 0), ("mats", 0), ("pole", 0), ("", 260))
# Too small to matter to the bounced light.
FINE = ("litter", "name_board", "number", "posters", "drip", "plate", "meters", "wall_lamp", "steam", "smoke", "wires", "washing", "flags", "bulbs", "lanterns", "cartons", "chairs", "bicycle", "scooter", "gas", "cafe", "wall_goods", "vine", "dish", "pots", "umbrella", "crates", "banner")
FOLDER = "Streets"


def level_actors():
    return unreal.get_editor_subsystem(unreal.EditorActorSubsystem)


def place_at(x, y, z):
    """The rules' metres to Unreal's centimetres (Core/WowConvert.h)."""
    return unreal.Vector(-z * 100.0, x * 100.0, y * 100.0)


def landmark_of(name, city):
    """The district's true landmark (Tools/streets/landmarks.json) in the place of the map's own guess."""
    with open(os.path.join(HERE, "streets", "landmarks.json"), encoding="utf-8") as f:
        mine = json.load(f)["districts"].get(name)
    if mine:
        first = mine["landmarks"][0]
        city["landmark"] = dict(city["landmark"], at=first["at"], ar=first["ar"], en=first["en"])
    return mine


def set_out(name, city):
    """Everything in its place. Returns the layout."""
    import layout
    plan = layout.make(name, REPO)
    # The old props this kit does better go, with the boxes that stopped bodies there.
    gone = [p for at in plan.g.gone.values() for p in at]
    taken = LIB.take_boxes([place_at(*p) for p in gone], 110.0, 300.0)
    left = 0
    for a in level_actors().get_all_level_actors():
        if a.get_actor_label() == "CityProps":
            for c in a.get_components_by_class(unreal.InstancedStaticMeshComponent):
                mesh = c.get_editor_property("static_mesh")
                if mesh and mesh.get_name() in plan.g.gone:
                    left += c.get_instance_count()
                    c.clear_instances()
    if plan.cleared:
        round_ = []
        for x, z, reach in plan.cleared:
            p = place_at(x, 0.0, z)
            p.z = reach * 100.0
            round_.append(p)
        left += LIB.take_props(round_)
        taken += sum(LIB.take_boxes([place_at(x, 0.0, z)], reach * 100.0, 400.0) for x, z, reach in plan.cleared)
    say("%d old props and %d of their boxes taken away" % (left, taken))
    # On the ground as it really lies there.
    every = [(n, p) for n, all_ in sorted(plan.out.items()) for p in all_]
    floors = LIB.floors_at([place_at(p[0], 0.0, p[2]) for _, p in every], 60.0, 200.0)
    roofs = LIB.roofs_over([place_at(p[0], 0.0, p[2]) for _, p in every], 4000.0)
    things, under = {}, 0
    for (n, p), floor, roof in zip(every, floors, roofs):
        if p[1] < 0.5 and roof > 230.0 and not n.startswith(("mark", "shop", "yard", "vine", "wall_goods", "fountain")):
            under += 1        # (inside a house the map does not tell of)
            continue
        up = floor / 100.0 if -150.0 < floor < 60.0 else 0.0
        x, y, z, yaw, (sx, sy, sz), paint = p
        # (A shape's own +z looks along Unreal's -x: turned the other way round. Its x is Unreal's y.)
        t = unreal.Transform(place_at(x, y + up, z), unreal.Rotator(0.0, 0.0, -yaw), unreal.Vector(sz, sx, sy))
        things.setdefault(n, ([], []))
        things[n][0].append(t)
        things[n][1].append(unreal.LinearColor(*paint, 1.0))
    count = 0
    for n, (at, paints) in things.items():
        mesh = EAL.load_asset("%s/%s" % (MESHES, n))
        if not mesh:
            unreal.log_error("[streets] no shape %s: run import_streets.py kit" % n)
            continue
        far = next(d for k, d in SEEN if n.startswith(k))
        LIB.place(mesh, at, paints, {}, "Streets", FOLDER, float(far), bool(plan.kit[n]["solid"]), n.startswith(FINE))
        count += len(at)
    say("%d things of %d shapes (%d left out, under roofs): %s" % (count, len(things), under, ", ".join("%d %s" % (v, k) for k, v in plan.count.items())))
    return plan


def alive(plan):
    """What glows, plays and drives (AWowStreetLife), and the steam."""
    life = plan.life()
    a = level_actors().spawn_actor_from_class(unreal.WowStreetLife, unreal.Vector())
    a.set_actor_label("StreetLife")
    a.set_folder_path(FOLDER)
    kinds = []
    for name, _, paints in plan.p["cars"][:4]:
        c = unreal.WowStreetCar()
        c.set_editor_property("parts", [EAL.load_asset("%s/%s" % (MESHES, name))])
        c.set_editor_property("paints", [unreal.LinearColor(*p, 1.0) for p in paints])
        kinds.append(c)
    roads = []
    for line in life["roads"]:
        r = unreal.WowStreetRoad()
        r.set_editor_property("line", [place_at(x, 0.05, z) for x, z in line])
        roads.append(r)
    for k, v in dict(bulbs=[place_at(*b[:3]) for b in life["bulbs"]], bulb_looks=[unreal.LinearColor(*b[3:7]) for b in life["bulbs"]], radios=[place_at(*p) for p in life["radios"]],
                     fires=[place_at(*v[:3]) for v in life["vapour"]], fountains=[place_at(*p) for p in life["fountains"]], roads=roads, cars=kinds).items():
        a.set_editor_property(k, v)
    for kind in ("steam", "smoke"):
        at = [unreal.Transform(place_at(*v[:3]), unreal.Rotator(), unreal.Vector(1, 1, 1)) for v in life["vapour"] if v[3] == kind]
        mesh = EAL.load_asset("%s/%s" % (MESHES, kind))
        if at and mesh:
            LIB.place(mesh, at, [], {}, "Streets", FOLDER, 45.0 if kind == "steam" else 90.0, False, True)
    say("%d bulbs, %d pots and fires, %d radios, %d roads outside the ground" % (len(life["bulbs"]), len(life["vapour"]), len(life["radios"]), len(roads)))


def main(name, opts=None):
    """A district's level: the streets' things in it, the navigation made again round them, and the starts,
    street points and loot chosen anew (import_city.play) so that none of them lies in a cart."""
    import import_city as ic
    opts = opts or {}
    level = ic.level_of(name)
    levels = unreal.get_editor_subsystem(unreal.LevelEditorSubsystem)
    if not EAL.does_asset_exist(level):
        return unreal.log_error("[streets] no level %s: run import_city.py %s first" % (level, name))
    levels.load_level(level)
    with open(os.path.join(REPO, "unreal", "Import", "Cities", name, "city.json"), encoding="utf-8") as f:
        city = json.load(f)
    city["name"] = name
    if name == "town" and os.path.exists(os.path.join(HERE, "import_town_desert.py")):
        # (The walled town's match has the dunes round it for its ground.)
        import import_town_desert
        import_town_desert.widen(city)
    landmark_of(name, city)
    folders = (FOLDER,) if "only" in opts else (FOLDER, "Starts")
    level_actors().destroy_actors([a for a in level_actors().get_all_level_actors() if str(a.get_folder_path()).split("/")[0] in folders])
    plan = set_out(name, city)
    alive(plan)
    if "only" not in opts:
        editor = unreal.get_editor_subsystem(unreal.UnrealEditorSubsystem)
        for a in level_actors().get_all_level_actors():
            if isinstance(a, unreal.WowPlayArea):
                level_actors().destroy_actor(a)

        def again():
            """The level left and come back to: only then does the navigation know what was put in or built."""
            levels.save_current_level()
            levels.load_level("/Engine/Maps/Entry")
            levels.load_level(level)
        again()
        nav = unreal.NavigationSystemV1.get_navigation_system(editor.get_editor_world())
        for a in level_actors().get_all_level_actors():
            if isinstance(a, unreal.NavMeshBoundsVolume):
                nav.on_navigation_bounds_updated(a)
        unreal.WowCityLibrary.settle()
        again()
        unreal.WowCityLibrary.settle()
        world = editor.get_editor_world()
        ic.play(world, city, ic.ground_of(city))
    levels.save_current_level()
    say("saved %s" % level)


def banners(name):
    """The cloth banners that hang across a shop's board, taken down in a level that is already set out; nothing else is
    touched. (layout.py puts no new ones there.)"""
    import import_city as ic
    import ground
    import city_map
    levels = unreal.get_editor_subsystem(unreal.LevelEditorSubsystem)
    levels.load_level(ic.level_of(name))
    g = ground.Ground(name, os.path.join(REPO, "unreal", "Import", "Cities"), city_map.path_of(REPO, name))
    g.bands()
    gone = left = 0
    for a in level_actors().get_all_level_actors():
        if str(a.get_folder_path()).split("/")[0] != FOLDER:
            continue
        for c in a.get_components_by_class(unreal.InstancedStaticMeshComponent):
            mesh = c.get_editor_property("static_mesh")
            if not mesh or not mesh.get_name().startswith("banner_"):
                continue
            for i in reversed(range(c.get_instance_count())):
                at = c.get_instance_transform(i, True).translation
                x, z = at.y / 100.0, -at.x / 100.0
                # (All hang from 3.8 m of the flat district; a hill lifted the board as far as the banner.)
                if any(abs(3.4 - b[1]) < 0.4 + b[4] / 2 and math.hypot(x - b[0], z - b[2]) < 2.2 + b[3] / 2 for b in g.boards):
                    c.remove_instance(i)
                    gone += 1
                else:
                    left += 1
    if gone:
        levels.save_current_level()
    say("%s: %d banners taken down, %d stay" % (name, gone, left))


if __name__ == "__main__":
    args = sys.argv[1:]
    options = dict((a.split("=") + ["1"])[:2] for a in args[1:])
    if args and args[0] == "kit":
        kit(options)
    elif args and args[0] == "banners":
        for district in args[1:]:
            banners(district)
    else:
        for district in [a for a in args if a != "only"]:
            main(district, options if "only" in args else {})
