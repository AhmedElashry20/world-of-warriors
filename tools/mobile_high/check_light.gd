extends SceneTree
const Profile = preload("res://env/city_high.gd")
func _initialize() -> void:
	var env := Environment.new()
	var sun := DirectionalLight3D.new()
	env.fog_density = 0.0016
	env.fog_sun_scatter = 0.35
	sun.light_energy = 1.55
	for i in 10:
		Profile.apply(env,sun,"noon_city",true)
	var ok := is_equal_approx(env.fog_density,0.00144) and is_equal_approx(sun.light_energy,1.61975)
	Profile.apply(env,sun,"noon_city",false)
	ok = ok and is_equal_approx(env.fog_density,0.0016) and is_equal_approx(sun.light_energy,1.55)
	ok = ok and Profile.road_wet("night",0,false)==0 and Profile.road_wet("night",0,true)==0.36
	ok = ok and Profile.road_wet("night_rain",1,true)==1
	sun.free()
	print("High and restore: ",ok)
	quit(0 if ok else 1)
