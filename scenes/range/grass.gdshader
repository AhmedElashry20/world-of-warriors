shader_type spatial;
render_mode cull_disabled;
#include "res://scenes/maps/vcol.gdshaderinc"
#include "res://scenes/maps/night_light.gdshaderinc"
// The open ground's plants, swaying a little in the wind. Alpha scissor, so no sorting cost.

// Four plants (MapKit.Plant), 2 x 2; which one is told by the instance colour's alpha.
uniform sampler2D plants : source_color, filter_linear_mipmap, repeat_disable;
uniform float sway = 0.06;
// Multiplies the picture's colour (a city's own).
uniform vec3 tint : source_color = vec3(1.0);

// The plant's own colour (each one a little different: a MultiMesh's instance colour).
varying vec3 own;
varying float up;
varying flat vec3 lamps;

void vertex() {
	own = vcol(COLOR.rgb);
	float kind = floor((1.0 - COLOR.a) * 4.0 + 0.5);
	bool woody = kind == 1.0 || kind == 2.0;
	// A desert bush is wider than it is tall.
	if (woody) {
		VERTEX *= vec3(1.45, 1.05, 1.45);
	}
	vec3 wp = (MODEL_MATRIX * vec4(VERTEX, 1.0)).xyz;
	up = 1.0 - UV.y;
	lamps = night_light(MODEL_MATRIX[3].xyz, vec3(0.0));
	// (Woody ones stand stiffer than grass.)
	float bend = up * up * (woody ? 0.45 : 1.0);
	VERTEX.x += sin(TIME * 1.7 + wp.x * 0.35 + wp.z * 0.2) * sway * bend;
	VERTEX.z += cos(TIME * 1.3 + wp.z * 0.3) * sway * 0.6 * bend;
	UV = (UV + vec2(mod(kind, 2.0), floor(kind * 0.5))) * 0.5;
}

void fragment() {
	vec4 c = texture(plants, UV);
	// Thin blades average away in the smaller copies of the picture: the cut is made up for by how
	// small a copy it is, so that a plant far off keeps its fullness and does not melt to a stub.
	vec2 texel = UV * 1024.0;
	vec2 dx = dFdx(texel);
	vec2 dy = dFdy(texel);
	float level = max(0.0, 0.5 * log2(max(dot(dx, dx), dot(dy, dy))));
	// Darker down at the roots, in the clump's own shade.
	float root = 0.62 + 0.38 * smoothstep(0.0, 0.4, up);
	ALBEDO = c.rgb * tint * own * root;
	EMISSION = ALBEDO * lamps;
	ALPHA = c.a * (1.0 + level * 0.16);
	ALPHA_SCISSOR_THRESHOLD = 0.45;
	ROUGHNESS = 0.95;
	SPECULAR = 0.2;
	// Light from both sides: thin blades let sunlight through.
	BACKLIGHT = vec3(0.22, 0.21, 0.15);
}
