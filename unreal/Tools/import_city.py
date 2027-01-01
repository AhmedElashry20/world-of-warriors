"""Makes a playable level of a real district: its styled streets, light, sky, starts and navigation.
Run in the editor, after `sh unreal/Tools/export_city.sh riyadh`:
    UnrealEditor WorldOfWarriors.uproject -ExecutePythonScript="Tools/import_city.py riyadh"
or, from import_district.py: --full riyadh.
Options: x= z= radius= (the part of the district brought in, the map's metres), materials (only
remake those), scene (only the light, the starts and the navigation)."""

import json
import math
import os
import random
import sys

import unreal

HERE = os.path.dirname(os.path.abspath(__file__))
REPO = os.path.dirname(os.path.dirname(HERE))
sys.path.insert(0, HERE)
import city_materials  # noqa: E402
import dry_land  # noqa: E402
import import_desert  # noqa: E402
import import_doors  # noqa: E402
import import_fronts  # noqa: E402
import import_look  # noqa: E402
import import_night  # noqa: E402
import city_map  # noqa: E402
import import_palms  # noqa: E402
import import_town_desert  # noqa: E402
import relief  # noqa: E402
import relief_materials  # noqa: E402

EAL = unreal.EditorAssetLibrary
# How far round Al-Dirah's middle its scanned desert keeps clear of boulders (metres).
DESERT_CLEAR = 150.0
# A side starts this far from the landmark (metres, straight; nearer on a small ground), and has this many starts.
START_NEAR = 65.0
STARTS = 8


def say(text):
    unreal.log_warning("[city] " + text)   # (a warning shows on a commandlet's output)


def at(x, y, z):
    """The rules' metres to Unreal (WowConvert.h)."""
    return unreal.Vector(-z * 100.0, x * 100.0, y * 100.0)


def spawn(cls, where=None, turn=None, label="", folder="Light"):
    a = unreal.get_editor_subsystem(unreal.EditorActorSubsystem).spawn_actor_from_class(cls, where or unreal.Vector(), turn or unreal.Rotator())
    a.set_actor_label(label or cls.__name__)
    a.set_folder_path(folder)
    return a


def desert(ground, low=0.0):
    """The plain past the map's edge, out to the horizon: a little lower than the streets' own ground."""
    a = spawn(unreal.StaticMeshActor, unreal.Vector(0, 0, low * 100.0 - 60), label="Plain")
    c = a.static_mesh_component
    c.set_static_mesh(unreal.load_asset("/Engine/BasicShapes/Plane"))
    c.set_material(0, ground)
    c.set_collision_enabled(unreal.CollisionEnabled.NO_COLLISION)
    c.set_editor_property("cast_shadow", False)
    a.set_actor_scale3d(unreal.Vector(20000, 20000, 1))


def put(thing, **values):
    """Sets what this engine version has, and says what it has not."""
    for k, v in values.items():
        try:
            thing.set_editor_property(k, v)
        except Exception as e:  # noqa: BLE001 (the binding raises a bare Exception)
            say("not set: %s.%s (%s)" % (type(thing).__name__, k, str(e)[:90]))


def light():
    """A clear late afternoon: low warm sun, a sky that lights the shade, thin haze, a few clouds.
    The game's clock turns the sun (UWowFxSubsystem::StepSun)."""
    sun = spawn(unreal.DirectionalLight, turn=unreal.Rotator(0, -32, 205), label="Sun")
    c = sun.get_component_by_class(unreal.DirectionalLightComponent)
    c.set_mobility(unreal.ComponentMobility.MOVABLE)
    put(c, **dict(intensity=9.0, use_temperature=True, temperature=5200.0, atmosphere_sun_light=True, light_source_angle=0.6,
                     cast_cloud_shadows=False, volumetric_scattering_intensity=1.0))
    spawn(unreal.SkyAtmosphere, label="Air")
    sky = spawn(unreal.SkyLight, label="SkyLight").get_component_by_class(unreal.SkyLightComponent)
    sky.set_mobility(unreal.ComponentMobility.MOVABLE)
    put(sky, real_time_capture=True, intensity=2.2, lower_hemisphere_is_black=False)
    fog = spawn(unreal.ExponentialHeightFog, label="Haze").get_component_by_class(unreal.ExponentialHeightFogComponent)
    put(fog, fog_density=0.014, fog_height_falloff=0.12, enable_volumetric_fog=True, volumetric_fog_scattering_distribution=0.6, volumetric_fog_distance=12000.0,
        sky_atmosphere_ambient_contribution_color_scale=unreal.LinearColor(1.9, 1.35, 0.95), directional_inscattering_exponent=6.0)
    cloud = spawn(unreal.VolumetricCloud, label="Clouds").get_component_by_class(unreal.VolumetricCloudComponent)
    look = unreal.load_asset("/Engine/EngineSky/VolumetricClouds/m_SimpleVolumetricCloud_Inst")
    if look:
        cloud.set_editor_property("material", look)
    view = spawn(unreal.PostProcessVolume, label="View")
    view.set_editor_property("unbound", True)
    s = view.get_editor_property("settings")
    for k, v in dict(auto_exposure_min_brightness=0.0, auto_exposure_max_brightness=3.0, auto_exposure_bias=0.3, auto_exposure_speed_up=2.0, auto_exposure_speed_down=1.5,
                     bloom_intensity=0.35, vignette_intensity=0.25, ambient_occlusion_intensity=0.5, film_toe=0.5, lumen_scene_lighting_quality=1.0,
                     lumen_final_gather_quality=1.0, lumen_max_trace_distance=15000.0).items():
        put(s, **{"override_" + k: True, k: v})
    view.set_editor_property("settings", s)


def clear(world, p):
    """Somewhere a soldier can stand: ground close under it, nothing in the body's way, open sky."""
    hit = unreal.SystemLibrary.line_trace_single(world, p + unreal.Vector(0, 0, 3000), p - unreal.Vector(0, 0, 300), unreal.TraceTypeQuery.TRACE_TYPE_QUERY1,
                                                 False, [], unreal.DrawDebugTrace.NONE, True)
    if hit is None:
        return None
    ground = hit.to_tuple()[4]
    if abs(ground.z - p.z) > 60:
        return None
    stand = unreal.Vector(ground.x, ground.y, ground.z + 100)
    block = unreal.SystemLibrary.capsule_trace_single(world, stand, stand + unreal.Vector(0, 0, 5), 60, 90, unreal.TraceTypeQuery.TRACE_TYPE_QUERY1,
                                                      False, [], unreal.DrawDebugTrace.NONE, True)
    return stand if block is None else None


def ground_of(city):
    """The part of the district the match may use: (x, z, half x, half z), the rules' metres. What Godot
    built doors and rooms in (play), as far as the district itself goes."""
    (cx, cz), (hx, hz) = city["play"]["centre"], city["play"]["half"]
    sx, sz = city["size"][0] / 2.0, city["size"][1] / 2.0
    x0, x1, z0, z1 = max(cx - hx, -sx), min(cx + hx, sx), max(cz - hz, -sz), min(cz + hz, sz)
    return (x0 + x1) / 2, (z0 + z1) / 2, (x1 - x0) / 2, (z1 - z0) / 2


def inside(box, x, z, margin=4.0):
    return abs(x - box[0]) < box[2] - margin and abs(z - box[1]) < box[3] - margin


def fair(world, mark, spots, close):
    """The two sides' places to start from: across the landmark from each other, about as long a walk to it.
    `close`: the nearest one may be (metres)."""
    nav = unreal.NavigationSystemV1
    walks = []
    for p in spots:
        d = math.hypot(p.x - mark.x, p.y - mark.y) / 100.0
        if close < d < close * 2.1:
            path = nav.find_path_to_location_synchronously(world, p, mark)
            if path and path.is_valid() and not path.is_partial():
                walks.append((p, path.get_path_length() / 100.0))
    best = None
    for k in range(24):
        a = k * math.pi / 24
        dx, dy = math.cos(a), math.sin(a)
        sides = [[], []]
        for p, walk in walks:
            along = ((p.x - mark.x) * dx + (p.y - mark.y) * dy) / 100.0
            if abs(along) > close * 0.8:
                sides[along > 0].append((abs(math.hypot(p.x - mark.x, p.y - mark.y) / 100.0 - close * 1.55) + walk * 0.25, walk, p))
        if min(len(sides[0]), len(sides[1])) < 3:
            continue
        kept = []
        for side in sides:
            here = []
            for _, walk, p in sorted(side, key=lambda e: e[0]):
                if all((p - q).length() > 220 for _, q in here):
                    here.append((walk, p))
                if len(here) == STARTS:
                    break
            kept.append(here)
        mean = [sum(w for w, _ in h) / len(h) for h in kept]
        score = abs(mean[0] - mean[1]) + max(mean) * 0.3 + (STARTS - min(len(h) for h in kept)) * 15
        if best is None or score < best[0]:
            best = (score, kept, mean)
    return best


def play(world, city, box):
    """The match's own things: its ground, landmark, street points and loot places (AWowPlayArea), and the starts."""
    nav = unreal.NavigationSystemV1
    x, z = city["landmark"]["at"]
    name = city["name"]
    near = [at(*p) for p in relief.on_ground(name, city["streets"]) if inside(box, p[0], p[2])]
    spots = [q for q in (clear(world, p) for p in near) if q]
    say("%d of %d street points are clear to stand on" % (len(spots), len(near)))
    aim = at(x, relief.height_at(name, x, z) + 0.2, z)
    spots.sort(key=lambda q: math.hypot(q.x - aim.x, q.y - aim.y))
    if not spots:
        return unreal.log_error("[city] nowhere to stand: no starts placed")
    # The landmark's own spot: the nearest street point most of the streets walk to.
    mark, best = None, -1
    probe = random.Random(7).sample(spots, min(40, len(spots)))
    for q in spots[:6]:
        joined = 0
        for p in probe:
            path = nav.find_path_to_location_synchronously(world, p, q)
            joined += bool(path and path.is_valid() and not path.is_partial())
        if joined > best * 1.2:
            mark, best = q, joined
    say("the landmark's place is walked to from %d of %d street points" % (best, len(probe)))
    open_to = []
    for p in spots:
        path = nav.find_path_to_location_synchronously(world, p, mark)
        if path and path.is_valid() and not path.is_partial():
            open_to.append(p)
    found = fair(world, mark, open_to, city.get("starts_near") or min(START_NEAR, 0.36 * min(box[2], box[3])))
    if found is None:
        unreal.log_error("[city] no two fair sides round the landmark: no starts placed")
    else:
        _, sides, mean = found
        for team, side in enumerate(sides):
            for i, (_, p) in enumerate(side):
                turn = unreal.MathLibrary.find_look_at_rotation(p, mark)
                s = spawn(unreal.PlayerStart, p, unreal.Rotator(0, 0, turn.yaw), "Start_%d_%d" % (team, i), "Starts")
                s.set_editor_property("player_start_tag", "Team%d" % team)
            say("team %d: %d starts, %.0f m on foot from the landmark" % (team, len(side), mean[team]))
    loot = [at(p[0], p[1] + relief.floor_at(name, p[0], p[2]), p[2]) for p in city["loot"] if inside(box, p[0], p[2])]
    corners = open_to[::max(1, len(open_to) // 200)]
    a = spawn(unreal.WowPlayArea, at(box[0], 0.0, box[1]), label="PlayArea", folder="Play")
    foot = unreal.Vector(0, 0, 100)
    put(a, half=unreal.Vector2D(box[3] * 100, box[2] * 100), landmark=mark - foot, landmark_ar=city["landmark"]["ar"], landmark_en=city["landmark"]["en"],
        streets=[p - foot for p in open_to], loot=loot + [p - foot for p in corners])
    say("the ground is %.0f x %.0f m, %d street points, %d places for loot" % (box[2] * 2, box[3] * 2, len(open_to), len(loot) + len(corners)))


def level_of(name):
    """/Game/Maps/CairoDowntown from cairo_downtown."""
    return "/Game/Maps/" + "".join(w.capitalize() for w in name.split("_"))


def main(name, opts):
    export = os.path.join(REPO, "unreal", "Import", "Cities", name)
    with open(os.path.join(export, "city.json"), encoding="utf-8") as f:
        city = json.load(f)
    city["name"] = name
    city_map.path_of(REPO, name)     # (the walls' plan: the editor's code reads it beside the export)
    if name == "town":
        import_town_desert.widen(city)
    box = ground_of(city)
    cx, cz, radius = float(opts.get("x", box[0])), float(opts.get("z", box[1])), float(opts.get("radius", city.get("radius") or math.hypot(box[2], box[3]) + 60.0))

    def pick(kind, slot):
        for m in city["materials"]:
            path = m["textures"].get(slot) if m["kind"] == kind else None
            if path and "made_0" not in path or path and slot in ("wear_tex", "noise_tex"):
                return city_materials.texture(path, REPO, export)
        return None

    folder = "/Game/Cities/%s" % name
    only_scene = "scene" in opts     # the light, the starts and the navigation again; the streets as they are
    # (The masters are remade with Al-Dirah's only: every other town's materials are instances of them.)
    made = {} if only_scene else (None if name == "riyadh" else city_materials.made_before()) or city_materials.masters(pick)
    looks = [] if only_scene else [city_materials.instance(i, m, made, REPO, export, folder + "/Materials") for i, m in enumerate(city["materials"])]
    say("%d materials, %d not drawn" % (sum(1 for m in looks if m), sum(1 for m in looks if not m)))
    if "materials" in opts:
        return
    if not only_scene:
        looks = import_fronts.prepare(name, city, looks, (cx, cz, radius) if "radius" in opts else None)
    levels = unreal.get_editor_subsystem(unreal.LevelEditorSubsystem)
    level = level_of(name)
    if EAL.does_asset_exist(level):
        levels.load_level(level)
        actors = unreal.get_editor_subsystem(unreal.EditorActorSubsystem)
        actors.destroy_actors([a for a in actors.get_all_level_actors() if str(a.get_folder_path()).split("/")[0] in (("Light", "Starts", "Play") if only_scene else ("Cities", "Light", "Starts", "Play"))])
    else:
        levels.new_level(level)
    if not only_scene:
        say("%d of %d far blocks stood in water" % dry_land.main(export, city))
        hills = relief.prepare(name)
        if hills:
            say(hills)
            looks = looks + relief_materials.make(looks[0])
    proxy = [i for i, m in enumerate(city["materials"]) if m["params"].get("proxy", 0) > 0.5]
    far = [i for i, m in enumerate(city["materials"]) if m["kind"].startswith(("skyline", "ground", "modern_")) and i not in proxy]
    said = "the streets left as they are" if only_scene else unreal.WowCityLibrary.import_city(export, folder + "/Meshes", looks, far, proxy, cx, cz, radius)
    if not said:
        return
    say(said)
    light()
    if not only_scene:
        import_fronts.main(name)
        import_palms.main(name)
        say("%d boulders, bushes and tufts of dry grass on the hill" % relief_materials.scatter(name, export))
    if city.get("modern"):
        import import_modern
        import_modern.main(name)
    import_doors.hang(level.split("/")[-1])
    import_night.main(name)
    import_look.main(name, only_scene)
    if name == "town":
        if not only_scene:
            import_town_desert.main(city)
        desert(unreal.load_asset("%s/Materials/MI_%02d_terrain" % (folder, len(city["materials"]) - 1)))
    else:
        # (Under a modern district's lake, which is a true hollow.)
        desert(unreal.load_asset(folder + "/Materials/" + ("MI_00_modern_plain" if city.get("modern") else "MI_00_ground")), -2.0 if city.get("modern") else relief.span(name)[2])
    # (Saved and read again: a level just made keeps no navigation until it has been.)
    levels.save_current_level()
    if name == "riyadh" and not only_scene:
        import_desert.main(name, cx, cz, DESERT_CLEAR)
    levels.load_level(level)
    world = unreal.get_editor_subsystem(unreal.UnrealEditorSubsystem).get_editor_world()
    low, high, _ = relief.span(name)
    bounds = spawn(unreal.NavMeshBoundsVolume, at(cx, (low + high) / 2 + 4.0, cz), label="Walkable", folder="Play")
    bounds.set_actor_scale3d(unreal.Vector(box[3], box[2], 12 + (high - low) / 2))
    nav = unreal.NavigationSystemV1.get_navigation_system(world)
    nav.on_navigation_bounds_updated(bounds)
    unreal.WowCityLibrary.settle()
    # (The navigation just built is empty to ask of until the level has been left and come back to: a new
    # level's, and one's whose old navigation went with its old streets.)
    levels.save_current_level()
    levels.load_level("/Engine/Maps/Entry")
    levels.load_level(level)
    world = unreal.get_editor_subsystem(unreal.UnrealEditorSubsystem).get_editor_world()
    unreal.WowCityLibrary.settle()
    play(world, city, box)
    levels.save_current_level()
    say("saved %s" % level)


if __name__ == "__main__":
    args = sys.argv[1:]
    main(args[0] if args else "riyadh", dict((a.split("=") + ["1"])[:2] for a in args[1:]))
