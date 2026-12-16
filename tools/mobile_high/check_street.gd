extends SceneTree
func _initialize() -> void:
	var shader := load("res://scenes/maps/wet_glow_high.gdshader") as Shader
	var mat := ShaderMaterial.new()
	mat.shader = shader
	mat.set_shader_parameter("strength",0.36)
	var ok := shader != null and is_equal_approx(mat.get_shader_parameter("strength"),0.36)
	print("Street material resource: ",ok)
	quit(0 if ok else 1)
