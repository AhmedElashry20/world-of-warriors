shader_type spatial;
render_mode cull_disabled;
// Dry grass tufts, swaying a little in the wind. Alpha scissor, so no sorting cost.

uniform sampler2D tuft : source_color, filter_linear_mipmap, repeat_disable;
uniform float sway = 0.06;
// Multiplies the texture's colour (a city darkens its tufts to read against pale sand).
uniform vec3 tint : source_color = vec3(1.0);

void vertex() {
	vec3 wp = (MODEL_MATRIX * vec4(VERTEX, 1.0)).xyz;
	float bend = (1.0 - UV.y) * (1.0 - UV.y);
	VERTEX.x += sin(TIME * 1.7 + wp.x * 0.35 + wp.z * 0.2) * sway * bend;
	VERTEX.z += cos(TIME * 1.3 + wp.z * 0.3) * sway * 0.6 * bend;
}

void fragment() {
	vec4 c = texture(tuft, UV);
	ALBEDO = c.rgb * tint;
	ALPHA = c.a;
	ALPHA_SCISSOR_THRESHOLD = 0.5;
	ROUGHNESS = 0.95;
	// Light from both sides: thin blades let sunlight through.
	BACKLIGHT = vec3(0.25, 0.22, 0.15);
}
