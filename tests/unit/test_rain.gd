extends TestCase
## Rain (the owner, Nov 23, after GTA 6): the rain time presets, the drops round the view, the wet
## shaders, the lamps' light on a wet night's streets.


class FakeAmbience extends Node:
	var place := "open"


func test_rain_presets() -> void:
	for t: String in ["rain", "night_rain"]:
		check(t in TimeOfDay.NAMES and TimeOfDay.rain_of(t) == 1.0 and TimeOfDay.wet_of(t) == 1.0, "%s: a time to choose, raining, the ground wet" % t)
	check(TimeOfDay.is_night("night_rain") and TimeOfDay.is_night("night") and not TimeOfDay.is_night("rain") and not TimeOfDay.is_night("noon"),
		"a rainy night is a night (its lamps lit), a rainy day is not")
	check(TimeOfDay.rain_of("noon") == 0.0 and TimeOfDay.wet_of("sunset") == 0.0, "the other times are dry")
	var sun := DirectionalLight3D.new()
	var env := TimeOfDay.environment("rain", sun)
	check(sun.shadow_opacity < 0.5 and sun.light_energy < TimeOfDay.PRESETS["noon"]["sun"] * 0.6, "under cloud: a weaker sun, faint shadows (%.2f)" % sun.shadow_opacity)
	check(env.fog_density > TimeOfDay.PRESETS["noon_city"]["fog_density"] * 2.0 and env.adjustment_saturation < 0.9, "a thicker grey haze, the grey grade")
	sun.free()
	var globals := ProjectSettings.get_setting("shader_globals/wet") != null and ProjectSettings.get_setting("shader_globals/rain") != null
	check(globals, "the shaders' wet and rain are project-wide")
	var names := {}
	for path: String in ["res://scenes/maps/ground.gdshader", "res://scenes/maps/building.gdshader", "res://scenes/range/rain.gdshader", "res://scenes/maps/wet_glow.gdshader"]:
		names[path.get_file()] = (load(path) as Shader).get_shader_uniform_list().size()
	check(names.values().all(func(n: int) -> bool: return n > 0), "the wet ground's, walls', rain's and lamps' shaders compile (%s)" % [names])


func test_drops_round_the_view() -> void:
	var r := RainFx.new()
	var amb := FakeAmbience.new()
	r.ambience = amb
	r.amount = 1.0
	r._ready()
	var mi: MultiMeshInstance3D = r.get_node("Drops")
	check(r.drops in RainFx.DROPS and mi.multimesh.instance_count == r.drops, "the tier's drops (%d)" % r.drops)
	check(mi.custom_aabb.has_point(Vector3(9000.0, 50.0, -9000.0)) and mi.cast_shadow == GeometryInstance3D.SHADOW_CASTING_SETTING_OFF,
		"drawn round the eye wherever it is, casting nothing")
	var sound: AudioStreamPlayer = r.get_node("Sound")
	check((sound.stream as AudioStreamWAV).loop_mode == AudioStreamWAV.LOOP_FORWARD and sound.bus == AudioSetup.AMBIENCE, "its sound loops, on the ambience (muffled indoors)")
	for i in 10:
		r._process(0.1)
	check(is_equal_approx(r.shown, 1.0), "in the open: all of it")
	amb.place = "inside"
	for i in 10:
		r._process(0.1)
	var loud_inside := sound.volume_db
	check(is_equal_approx(r.shown, 0.0), "inside: none falls in the room (%.2f)" % r.shown)
	amb.place = "covered"
	for i in 10:
		r._process(0.1)
	check(r.shown > 0.2 and r.shown < 0.5 and loud_inside < -3.0, "under a covered street: some (%.2f)" % r.shown)
	r.free()
	amb.free()


func test_lamplight_on_wet_streets() -> void:
	var c := CityMap.new()
	c.build("riyadh", false)
	var lamps := int(c.props["lamps"])
	c.set_wet(1.0, false)
	check(c.wet_glows == 0 and c.find_children("WetGlow_*", "", false, false).is_empty(), "a wet day: no lamplight on the street")
	c.set_wet(1.0, true)
	var glows := c.find_children("WetGlow_*", "", false, false)
	var count := 0
	for g: Node in glows:
		count += (g as MultiMeshInstance3D).multimesh.instance_count
	check(lamps > 10 and c.wet_glows == lamps and count == lamps, "a wet night: a streak under each of Riyadh's %d lamps (%d)" % [lamps, count])
	check(is_equal_approx(float(c._wet_glow.get_shader_parameter("strength")), 1.0), "as strong as it is wet")
	c.set_wet(1.0, false)
	check(float(c._wet_glow.get_shader_parameter("strength")) == 0.0, "and gone by day")
	if c._facade_task >= 0:
		WorkerThreadPool.wait_for_group_task_completion(c._facade_task)
		c._facade_task = -1
	c.free()
