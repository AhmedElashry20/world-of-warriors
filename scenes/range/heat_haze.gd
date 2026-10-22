class_name HeatHaze
extends MeshInstance3D
## Heat shimmer over the far desert: a full-screen pass that ripples what is already drawn, more
## the further away it is (nothing near, so the rifle and people close by stay sharp). It reads
## the screen, which costs a full-screen copy, so the range turns it on for the High tier only.
## Presentation only.

const SHADER := """
shader_type spatial;
render_mode unshaded, cull_disabled, depth_test_disabled, depth_draw_never, shadows_disabled, fog_disabled;

uniform sampler2D screen : hint_screen_texture, filter_linear;
uniform sampler2D depth : hint_depth_texture, filter_nearest;
uniform float strength = 0.0012;

void vertex() {
	// Cover the screen whatever the camera does.
	POSITION = vec4(VERTEX.xy * 2.0, 0.0, 1.0);
}

void fragment() {
	float d = texture(depth, SCREEN_UV).r;
	vec4 view = INV_PROJECTION_MATRIX * vec4(SCREEN_UV * 2.0 - 1.0, d * 2.0 - 1.0, 1.0);
	view.xyz /= view.w;
	vec3 world = (INV_VIEW_MATRIX * vec4(view.xyz, 1.0)).xyz;
	// Hot air hangs over the ground far away: not up on the hills or in the sky, not nearby.
	float far = smoothstep(35.0, 120.0, -view.z);
	float low = 1.0 - smoothstep(1.0, 6.0, world.y);
	vec2 wave = vec2(
		sin(SCREEN_UV.y * 90.0 + TIME * 2.4) + 0.5 * sin(SCREEN_UV.x * 40.0 + TIME * 1.7),
		0.5 * cos(SCREEN_UV.y * 70.0 - TIME * 2.0));
	ALBEDO = texture(screen, SCREEN_UV + wave * strength * far * low).rgb;
}
"""


func _ready() -> void:
	var q := QuadMesh.new()
	q.size = Vector2.ONE
	mesh = q
	var sh := Shader.new()
	sh.code = SHADER
	var m := ShaderMaterial.new()
	m.shader = sh
	m.render_priority = 127
	material_override = m
	cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	# Never culled: it is drawn over the whole screen from wherever it is.
	extra_cull_margin = 16384.0
	ignore_occlusion_culling = true


func _process(_dt: float) -> void:
	var cam := get_viewport().get_camera_3d()
	if cam:
		global_transform = cam.global_transform * Transform3D(Basis(), Vector3(0, 0, -1))
