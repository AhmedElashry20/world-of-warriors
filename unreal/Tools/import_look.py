"""A district's air, light and picture, what stands on its horizon and on its roofs, from the one table of
Tools/city_looks.py. Called by import_city.py; or by itself on a level already made (safe to run again: it
takes away what it placed before):
    UnrealEditor-Cmd WorldOfWarriors.uproject -run=pythonscript -script="Tools/import_look.py cairo" -AllowCommandletRendering
`air` after the name: only the light and the air (no shapes made again)."""

import math
import os
import sys

import unreal

HERE = os.path.dirname(os.path.abspath(__file__))
REPO = os.path.dirname(os.path.dirname(HERE))
sys.path.insert(0, HERE)
import city_looks  # noqa: E402
import city_materials as cm  # noqa: E402
import import_roofs  # noqa: E402

EAL = unreal.EditorAssetLibrary
MEL = unreal.MaterialEditingLibrary
FOLDER = "Look"
LOOK = os.path.join(REPO, "unreal", "Import", "Look")
CLOUDS = "/Engine/EngineSky/VolumetricClouds/m_SimpleVolumetricCloud_Inst"


def say(text):
    unreal.log_warning("[look] " + text)


def put(thing, **values):
    """Sets what this engine version has, and says what it has not."""
    for k, v in values.items():
        try:
            thing.set_editor_property(k, v)
        except Exception as e:  # noqa: BLE001 (the binding raises a bare Exception)
            say("not set: %s.%s (%s)" % (type(thing).__name__, k, str(e)[:90]))


def sun_at(hour, lat, declination=4.0):
    """The sun's height, and its bearing past south (degrees), at a place and hour in spring or autumn."""
    h, f, d = math.radians((hour - 12.0) * 15.0), math.radians(lat), math.radians(declination)
    up = math.asin(math.sin(f) * math.sin(d) + math.cos(f) * math.cos(d) * math.cos(h))
    past = math.atan2(math.sin(h), math.cos(h) * math.sin(f) - math.tan(d) * math.cos(f))
    return math.degrees(up), math.degrees(past)


def sun_heat(up, haze):
    """Its colour through that much air (kelvin): the lower and the dustier, the warmer."""
    return max(3600.0, 5900.0 - 1500.0 * math.exp(-up / 14.0) - 70.0 * haze)


def air(name, actors):
    """The level's own sun, air, haze, clouds and eye (import_city.py light()), as the district's are."""
    looks = city_looks.row(name)
    a, film, night = looks["air"], looks["film"], looks["night"]
    of = {}
    for one in actors.get_all_level_actors():
        of.setdefault(type(one).__name__, one)
    hue = city_looks.linear(a["hue"])

    sun = of.get("DirectionalLight")
    if sun:
        up, past = sun_at(a["hour"], a["lat"])
        # (It shines the way it is pitched, north at noon. The tag: its bearing is the real one, so the
        # game's clock counts from the south, not from this hour's: UWowFxSubsystem::StepSun.)
        sun.set_actor_rotation(unreal.Rotator(0.0, -up, past), False)
        sun.set_editor_property("tags", ["TrueSun"])
        put(sun.get_component_by_class(unreal.DirectionalLightComponent), intensity=a["sun"], use_temperature=True, temperature=sun_heat(up, a["haze"]),
            atmosphere_sun_light=True, light_source_angle=0.55 + 0.05 * a["haze"])
        say("%s: the sun %.0f degrees up, %.0f past south" % (name, up, past))
    sky = of.get("SkyAtmosphere")
    if sky:
        # The haze is in the air itself, so that far walls, hills and the sky's foot are one with it. Dust
        # scatters nearly white and takes the blue out of what passes; it throws light back as well as on
        # (a sky away from the sun is not dark).
        pale = [1.0 - 0.2 * (1.0 - v / max(hue)) for v in hue]
        put(sky.get_component_by_class(unreal.SkyAtmosphereComponent), mie_scattering_scale=0.0185 * a["haze"], mie_scattering=unreal.LinearColor(*pale, 1.0),
            mie_absorption_scale=0.0006 * a["haze"], mie_absorption=unreal.LinearColor(1.05 - hue[0], 1.05 - hue[1], 1.05 - hue[2], 1.0), mie_anisotropy=0.65,
            mie_exponential_distribution=1.3 * a["tall"], multi_scattering_factor=1.0, aerial_pespective_view_distance_scale=1.0, height_fog_contribution=1.0, aerial_perspective_start_depth=0.05)
    light = of.get("SkyLight")
    if light:
        put(light.get_component_by_class(unreal.SkyLightComponent), intensity=a["sky"], real_time_capture=True, lower_hemisphere_is_black=False)
    fog = of.get("ExponentialHeightFog")
    if fog:
        # What is left to the fog: the dust and damp of the street itself, for the sun to stand in. Thin,
        # thinning slowly with height, and never hiding what is far: it lies on the plain and not on the sky,
        # and a thick one ends in a grey line between the two.
        put(fog.get_component_by_class(unreal.ExponentialHeightFogComponent), fog_density=0.0008 * a["mist"], fog_height_falloff=0.025, fog_max_opacity=0.2, start_distance=0.0,
            fog_cutoff_distance=1500000.0, enable_volumetric_fog=True, volumetric_fog_scattering_distribution=0.62, volumetric_fog_distance=9000.0, volumetric_fog_extinction_scale=3.0,
            volumetric_fog_albedo=unreal.Color(r=int(255 * min(1.0, hue[0] ** 0.45)), g=int(255 * min(1.0, hue[1] ** 0.45)), b=int(255 * min(1.0, hue[2] ** 0.45)), a=255),
            sky_atmosphere_ambient_contribution_color_scale=unreal.LinearColor(1.0, 1.0, 1.0, 1.0), directional_inscattering_exponent=6.0)
    cloud = of.get("VolumetricCloud")
    if cloud:
        base = unreal.load_asset(CLOUDS)
        if base:
            folder = "/Game/Cities/%s/Look" % name
            path = folder + "/MI_clouds"
            m = EAL.load_asset(path) if EAL.does_asset_exist(path) else cm.TOOLS.create_asset("MI_clouds", folder, unreal.MaterialInstanceConstant, unreal.MaterialInstanceConstantFactoryNew())
            MEL.set_material_instance_parent(m, base)
            has = [str(n) for n in MEL.get_scalar_parameter_names(base)]
            for n in has:
                if n == "Cloud_GlobalCoverage":
                    MEL.set_material_instance_scalar_parameter_value(m, n, MEL.get_material_instance_scalar_parameter_value(base, n) + 0.5 * (a["cloud"] - 0.35))
            EAL.save_loaded_asset(m)
            cloud.get_component_by_class(unreal.VolumetricCloudComponent).set_editor_property("material", m)
    view = of.get("PostProcessVolume")
    if view:
        s = view.get_editor_property("settings")
        four = lambda v: unreal.Vector4(1.0, 1.0, 1.0, v)       # noqa: E731
        for k, v in dict(white_temp=film["warm"], color_saturation=four(film["sat"]), color_contrast=four(film["contrast"]), auto_exposure_bias=0.7 + film["bright"],
                         # (As an eye does it: a sunlit street and the shade beside it both seen at once.)
                         local_exposure_highlight_contrast_scale=0.7, local_exposure_shadow_contrast_scale=0.72,
                         bloom_intensity=0.4, vignette_intensity=0.22, film_toe=0.55, film_slope=0.9, film_shoulder=0.26).items():
            put(s, **{"override_" + k: True, k: v})
        view.set_editor_property("settings", s)
    lamps = of.get("WowStreetLights")
    if lamps:
        put(lamps, cold=night["led"])


def far_materials(name):
    """The horizon's four: houses, hills, sea, the fountain; each the district's own instance."""
    looks = city_looks.row(name)
    clouds = cm.weather()

    class Far(cm.Graph):
        INCLUDE = "/Project/WowFar.ush"

    def master(called, make, **props):
        path = "%s/%s" % (cm.MASTERS, called)
        done = EAL.load_asset(path) if EAL.does_asset_exist(path) and name != "riyadh" else None
        if done:
            return done
        g = Far(called, **props)
        return make(g)

    def hill(g):
        g.world()
        g.vertex_colour()
        g.picture("weather_tex", clouds, "plain")
        g.colour("house", (0.6, 0.5, 0.36, 1))
        g.scalar("lit_share", 0.3)
        g.night()
        return g.finish("FWowSurface S = WowFarHill(Pw, Pdx, Pdy, Nw, float4(VRgb, VA), weather_tex, house, lit_share, Night);")

    def sea(g):
        g.world(normal=False, eye=True)
        g.picture("weather_tex", clouds, "plain")
        g.colour("deep", (0.010, 0.050, 0.066, 1))
        g.add("T", g.node(unreal.MaterialExpressionTime))
        return g.finish("FWowSurface S = WowFarSea(Pw, Pdx, Pdy, Eye, weather_tex, deep, T);")

    def plume(g):
        g.uv()
        g.picture("weather_tex", clouds, "plain")
        g.add("T", g.node(unreal.MaterialExpressionTime))
        g.add("Nw", g.node(unreal.MaterialExpressionVertexNormalWS))
        # Thrown up narrow, broken at the top, falling back as mist to one side.
        return g.finish("""FWowSurface S = (FWowSurface)0;
float Up = 1.0 - Uv.y, X = Uv.x - 0.5;
float4 A = weather_tex.SampleLevel(WOW_WRAP, float2(Uv.x * 0.9, Uv.y * 1.4 + T * 0.11), 1);
float4 B = weather_tex.SampleLevel(WOW_WRAP, float2(Uv.x * 2.7 + 0.3, Uv.y * 3.1 + T * 0.23), 1);
float Stem = 1.0 - smoothstep(0.018 + 0.05 * Up, 0.045 + 0.12 * Up * Up, abs(X - 0.03 * Up * Up));
float Fall = (1.0 - smoothstep(0.0, 0.30 * smoothstep(0.1, 0.9, Up) + 0.03, abs(X - 0.10 * (0.4 + Up)))) * 0.55;
float Body = max(Stem, Fall) * (0.45 + 0.8 * A.x) * smoothstep(1.0, 0.90, Up + 0.12 * (B.x - 0.5));
S.Color = 0.86; S.Normal = Nw; S.Rough = 0.95; S.Spec = 0.2; S.AO = 1.0;
OutMask = saturate(Body * 1.25) * (0.55 + 0.9 * B.w);""", mask=True)

    made = [cm.made_before()["skyline"] if cm.made_before() else None, master("M_FarHill", hill), master("M_FarSea", sea),
            master("M_FarPlume", plume, blend_mode=unreal.BlendMode.BLEND_MASKED, two_sided=True, opacity_mask_clip_value=0.45, shading_model=unreal.MaterialShadingModel.MSM_TWO_SIDED_FOLIAGE)]
    folder = "/Game/Cities/%s/Look" % name
    shore = {"beirut": "#0d3a52", "algiers": "#0d3a52", "tripoli": "#0f4658", "jeddah": "#0b4a5a", "jeddah_hamra": "#0b4a5a", "dubai": "#175860", "deira": "#175860", "dubai_downtown": "#122530", "dubai_marina": "#122530", "doha_westbay": "#122530", "abudhabi": "#17606a"}
    river = "#2c3f35"
    house = city_looks.linear(looks["horizon"].get("colours", ["#c9b99c"])[0])
    return [cm.dressed(90, "far_house", folder, made[0], *cm.skyline_look(name, None), {}, REPO, ""),
            cm.dressed(91, "far_hill", folder, made[1], {"lit_share": looks["night"]["lit"]}, {"house": (house[:3] + [1.0],)}, {}, REPO, ""),
            cm.dressed(92, "far_sea", folder, made[2], {}, {"deep": (city_looks.linear(shore.get(name, river)) + [1.0],)}, {}, REPO, ""),
            cm.dressed(93, "far_jet", folder, made[3], {}, {}, {}, REPO, "")]


def horizon(name, actors):
    path = os.path.join(LOOK, name + "_horizon")
    import make_horizon
    make_horizon.make(name)
    package = "/Game/Cities/%s/Look" % name
    shapes = unreal.WowLookLibrary.make_meshes(path, package, far_materials(name), False)
    for m in shapes:
        if not m:
            continue
        a = actors.spawn_actor_from_class(unreal.StaticMeshActor, unreal.Vector())
        a.set_actor_label(str(m.get_name()))
        a.set_folder_path(FOLDER)
        c = a.static_mesh_component
        c.set_static_mesh(m)
        c.set_collision_enabled(unreal.CollisionEnabled.NO_COLLISION)
        put(c, cast_shadow=False, affect_distance_field_lighting=False, affect_dynamic_indirect_lighting=False, can_ever_affect_navigation=False)
    # The plain goes on under them, past where a parachute can see.
    ground = unreal.load_asset("/Game/Cities/%s/Materials/MI_00_ground" % name)
    if ground:
        a = actors.spawn_actor_from_class(unreal.StaticMeshActor, unreal.Vector(0, 0, -160))
        a.set_actor_label("FarPlain")
        a.set_folder_path(FOLDER)
        c = a.static_mesh_component
        c.set_static_mesh(unreal.load_asset("/Engine/BasicShapes/Plane"))
        c.set_material(0, ground)
        c.set_collision_enabled(unreal.CollisionEnabled.NO_COLLISION)
        put(c, cast_shadow=False, affect_distance_field_lighting=False, affect_dynamic_indirect_lighting=False, can_ever_affect_navigation=False)
        a.set_actor_scale3d(unreal.Vector(120000, 120000, 1))
    say("%s: %d shapes on the horizon" % (name, len([m for m in shapes if m])))


def main(name, only_air=False):
    """In the open level."""
    actors = unreal.get_editor_subsystem(unreal.EditorActorSubsystem)
    if not only_air:
        actors.destroy_actors([a for a in actors.get_all_level_actors() if str(a.get_folder_path()).split("/")[0] == FOLDER])
        horizon(name, actors)
        if not city_looks.row(name).get("modern"):       # (those have their own: Tools/modern/towers.py)
            import_roofs.main(name)
    air(name, actors)


if __name__ == "__main__":
    which = sys.argv[1] if len(sys.argv) > 1 else "riyadh"
    levels = unreal.get_editor_subsystem(unreal.LevelEditorSubsystem)
    levels.load_level("/Game/Maps/" + "".join(w.capitalize() for w in which.split("_")))
    main(which, "air" in sys.argv[2:])
    levels.save_current_level()
    say("saved")
