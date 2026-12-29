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
import import_desert  # noqa: E402
import import_night  # noqa: E402

EAL = unreal.EditorAssetLibrary
# Where in each district the match is: Riyadh's between Al-Masmak's walls and the Grand Mosque's square.
# The match keeps to the inner PLAY metres of it; the rest is there to be seen.
PLACES = {"riyadh": (0.0, -50.0, 320.0)}
PLAY = 150.0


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


def desert(ground):
    """The plain past the map's edge, out to the horizon: a little lower than the streets' own ground."""
    a = spawn(unreal.StaticMeshActor, unreal.Vector(0, 0, -60), label="Plain")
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


def starts(world, streets, cx, cz):
    """Eight starts a team at the two ends of the longest walk between streets in reach of each other."""
    random.seed(7)
    spots = []
    for s in streets:
        pts = s["pts"]
        for a, b in zip(pts, pts[1:]):
            n = max(1, int(math.dist(a, b) / 3.0))
            for i in range(n):
                x, z = a[0] + (b[0] - a[0]) * i / n, a[1] + (b[1] - a[1]) * i / n
                if math.hypot(x - cx, z - cz) < PLAY * 0.83:
                    p = clear(world, at(x, 0.2, z))
                    if p:
                        spots.append(p)
    say("%d places to stand on the streets" % len(spots))
    nav = unreal.NavigationSystemV1
    best = None
    ends = random.sample(spots, min(26, len(spots)))
    for i, a in enumerate(ends):
        for b in ends[i + 1:]:
            if not 9000 < (a - b).length() < 20000:
                continue
            path = nav.find_path_to_location_synchronously(world, a, b)
            if path and path.is_valid() and not path.is_partial():
                near = [[p for p in spots if (p - e).length() < 2500] for e in (a, b)]
                score = min(len(near[0]), len(near[1]), 8) * 1000 + min(path.get_path_length() / 100.0, 170)
                if best is None or score > best[0]:
                    best = (score, a, b, near, path.get_path_length() / 100.0)
    if best is None:
        unreal.log_error("[city] no two ends of the streets joined by a walk: no starts placed")
        return
    _, a, b, near, length = best
    for team, (here, there) in enumerate(((a, b), (b, a))):
        kept = []
        for p in sorted(near[team], key=lambda q: (q - here).length()):
            if all((p - q).length() > 220 for q in kept) and nav.find_path_to_location_synchronously(world, p, there):
                kept.append(p)
            if len(kept) == 8:
                break
        for i, p in enumerate(kept):
            s = spawn(unreal.PlayerStart, p, unreal.MathLibrary.find_look_at_rotation(p, there), "Start_%d_%d" % (team, i), "Starts")
            r = s.get_actor_rotation()
            s.set_actor_rotation(unreal.Rotator(0, 0, r.yaw), False)
            s.set_editor_property("player_start_tag", "Team%d" % team)
        say("team %d: %d starts" % (team, len(kept)))
    say("the two ends are %.0f m apart on foot" % length)


def main(name, opts):
    export = os.path.join(REPO, "unreal", "Import", "Cities", name)
    with open(os.path.join(export, "city.json"), encoding="utf-8") as f:
        city = json.load(f)
    cx, cz, radius = PLACES.get(name, (city["play"]["centre"][0], city["play"]["centre"][1], 200.0))
    cx, cz, radius = float(opts.get("x", cx)), float(opts.get("z", cz)), float(opts.get("radius", radius))

    def pick(kind, slot):
        for m in city["materials"]:
            path = m["textures"].get(slot) if m["kind"] == kind else None
            if path and "made_0" not in path or path and slot in ("wear_tex", "noise_tex"):
                return city_materials.texture(path, REPO, export)
        return None

    folder = "/Game/Cities/%s" % name
    only_scene = "scene" in opts     # the light, the starts and the navigation again; the streets as they are
    made = {} if only_scene else city_materials.masters(pick)
    looks = [] if only_scene else [city_materials.instance(i, m, made, REPO, export, folder + "/Materials") for i, m in enumerate(city["materials"])]
    say("%d materials, %d not drawn" % (sum(1 for m in looks if m), sum(1 for m in looks if not m)))
    if "materials" in opts:
        return
    levels = unreal.get_editor_subsystem(unreal.LevelEditorSubsystem)
    level = "/Game/Maps/%s" % name.capitalize()
    if EAL.does_asset_exist(level):
        levels.load_level(level)
        actors = unreal.get_editor_subsystem(unreal.EditorActorSubsystem)
        actors.destroy_actors([a for a in actors.get_all_level_actors() if str(a.get_folder_path()).split("/")[0] in (("Light", "Starts", "Play") if only_scene else ("Cities", "Light", "Starts", "Play"))])
    else:
        levels.new_level(level)
    proxy = [i for i, m in enumerate(city["materials"]) if m["params"].get("proxy", 0) > 0.5]
    far = [i for i, m in enumerate(city["materials"]) if (m["kind"].startswith("skyline") or m["kind"] == "ground") and i not in proxy]
    said = "the streets left as they are" if only_scene else unreal.WowCityLibrary.import_city(export, folder + "/Meshes", looks, far, proxy, cx, cz, radius)
    if not said:
        return
    say(said)
    light()
    import_night.main(name)
    desert(unreal.load_asset(folder + "/Materials/MI_00_ground"))
    world = unreal.get_editor_subsystem(unreal.UnrealEditorSubsystem).get_editor_world()
    side = PLAY
    bounds = spawn(unreal.NavMeshBoundsVolume, at(cx, 4.0, cz), label="Walkable", folder="Play")
    bounds.set_actor_scale3d(unreal.Vector(side, side, 10))
    nav = unreal.NavigationSystemV1.get_navigation_system(world)
    nav.on_navigation_bounds_updated(bounds)
    say("%d tiles of ground to walk on" % unreal.WowCityLibrary.settle())
    with open(os.path.join(REPO, "data", "maps", name + ".json"), encoding="utf-8") as f:
        starts(world, json.load(f)["streets"], cx, cz)
    levels.save_current_level()
    say("saved %s" % level)
    if name == "riyadh" and not only_scene:
        import_desert.main(name, cx, cz, PLAY)


if __name__ == "__main__":
    args = sys.argv[1:]
    main(args[0] if args else "riyadh", dict((a.split("=") + ["1"])[:2] for a in args[1:]))
