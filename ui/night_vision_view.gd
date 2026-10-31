class_name NightVisionView
extends CanvasLayer
## The goggles' picture over the 3D view (ui/night_vision.gdshader), under the HUD (layer 4; the
## HUD is 5). `apply(look)` takes NightVision.look's numbers.

var _rect: ColorRect
var _mat: ShaderMaterial


func _ready() -> void:
	layer = 4
	_rect = ColorRect.new()
	_rect.set_anchors_preset(Control.PRESET_FULL_RECT)
	_rect.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_mat = ShaderMaterial.new()
	_mat.shader = load("res://ui/night_vision.gdshader")
	_rect.material = _mat
	add_child(_rect)
	visible = false


func apply(look: Dictionary) -> void:
	_mat.set_shader_parameter("gain", pow(2.0, float(look.get("stops", 0.0))))
	_mat.set_shader_parameter("grain", float(look.get("grain", 0.0)))
	_mat.set_shader_parameter("wash", float(look.get("wash", 0.0)))
