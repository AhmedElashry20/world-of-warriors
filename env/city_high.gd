extends RefCounted
## Keep the base environment intact across repeated tier switches.
static func apply(env: Environment, sun: DirectionalLight3D, preset: String, high: bool) -> void:
	if not high and not env.has_meta("city_base"):
		return
	var mat := env.sky.sky_material as ShaderMaterial if env.sky else null
	if not env.has_meta("city_base"):
		var base_haze: Variant = mat.get_shader_parameter("haze_amount") if mat else null
		env.set_meta("city_base",[env.fog_density,sun.light_energy,env.fog_sun_scatter,base_haze,sun.shadow_blur,env.ambient_light_energy])
	var base: Array = env.get_meta("city_base")
	sun.shadow_blur = float(base[4]) * (1.35 if high else 1.0)
	env.ambient_light_energy = float(base[5]) * (1.06 if high else 1.0)
	var daylight := high and preset in ["morning","noon","noon_city","sunset"]
	env.fog_density = float(base[0]) * (0.90 if daylight else 1.0)
	sun.light_energy = float(base[1]) * (1.045 if daylight else 1.0)
	env.fog_sun_scatter = minf(1.0,float(base[2])+0.07) if daylight else float(base[2])
	if mat and base[3] != null:
		mat.set_shader_parameter("haze_amount",float(base[3]) * (0.86 if daylight else 1.0))
	if not high:
		env.remove_meta("city_base")

static func road_wet(preset: String, original: float, high: bool) -> float:
	return maxf(0.36,original) if high and preset == "night" else original
