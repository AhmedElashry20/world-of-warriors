shader_type spatial;
render_mode cull_disabled;
#include "res://scenes/maps/vcol.gdshaderinc"
// Dry grass tufts, swaying a little in the wind. Alpha scissor, so no sorting cost.

uniform sampler2D tuft : source_color, filter_linear_mipmap, repeat_disable;
uniform float sway = 0.06;
// Multiplies the texture's colour (a city darkens its tufts to read against pale sand).
uniform vec3 tint : source_color = vec3(1.0);

// The tuft's own colour (each one a little different: a MultiMesh's instance colour).
varying vec3 own;

void vertex() {
	own = vcol(COLOR.rgb);
	vec3 wp = (MODEL_MATRIX * vec4(VERTEX, 1.0)).xyz;
	float bend = (1.0 - UV.y) * (1.0 - UV.y);
	VERTEX.x += sin(TIME * 1.7 + wp.x * 0.35 + wp.z * 0.2) * sway * bend;
	VERTEX.z += cos(TIME * 1.3 + wp.z * 0.3) * sway * 0.6 * bend;
}

void fragment() {
	vec4 c = texture(tuft, UV);
	// Darker down at the roots, in the clump's own shade.
	float root = 1.0 - 0.45 * smoothstep(0.55, 1.0, UV.y);
	ALBEDO = c.rgb * tint * own * root;
	ALPHA = c.a;
	ALPHA_SCISSOR_THRESHOLD = 0.5;
	ROUGHNESS = 0.95;
	// Light from both sides: thin blades let sunlight through.
	BACKLIGHT = vec3(0.25, 0.22, 0.15);
}
