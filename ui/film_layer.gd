class_name FilmLayer
extends CanvasLayer
## A film's last touch over the 3D view, under the HUD: a faint grain that moves each frame and the
## corners a little darker. Drawn as a translucent overlay (no screen read): cheap on phones.

func _ready() -> void:
	layer = 3
	var rect := ColorRect.new()
	rect.set_anchors_preset(Control.PRESET_FULL_RECT)
	rect.mouse_filter = Control.MOUSE_FILTER_IGNORE
	var mat := ShaderMaterial.new()
	var sh := Shader.new()
	sh.code = """
shader_type canvas_item;
uniform float grain = 0.022;
uniform float vignette = 0.28;
float hash(vec2 p) { return fract(sin(dot(p, vec2(12.9898, 78.233))) * 43758.5453); }
void fragment() {
	vec2 p = SCREEN_UV - 0.5;
	p.x *= SCREEN_PIXEL_SIZE.y / SCREEN_PIXEL_SIZE.x;
	float v = smoothstep(0.45, 1.0, length(p)) * vignette;
	float n = hash(floor(SCREEN_UV / SCREEN_PIXEL_SIZE * 0.5) + floor(TIME * 24.0) * vec2(13.0, 29.0));
	// Both darken (an overlay cannot read what is under it to lighten it): the corners, and the
	// grain as specks of shade.
	COLOR = vec4(0.0, 0.0, 0.0, clamp(v + n * grain, 0.0, 1.0));
}
"""
	mat.shader = sh
	rect.material = mat
	add_child(rect)
