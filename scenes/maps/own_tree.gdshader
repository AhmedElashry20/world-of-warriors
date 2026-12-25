shader_type spatial;
// Our own street trees (tools/assets/blender/own/make_trees.py): bark and sprays of leaves on one
// picture, cut out by its alpha; the crown lit as one round thing (its normals say so), the sun coming
// through it a little; UV2.x how open to the sky a corner is, UV2.y how much the wind moves it.
render_mode blend_mix, depth_draw_opaque, cull_disabled, diffuse_burley, specular_schlick_ggx;
#include "res://scenes/maps/night_light.gdshaderinc"

uniform sampler2D picture : source_color, filter_linear_mipmap, repeat_disable;
uniform float wind = 0.09;
varying vec3 lit;
varying flat float shade;

void vertex() {
	vec3 at = MODEL_MATRIX[3].xyz;
	vec3 w = (MODEL_MATRIX * vec4(VERTEX, 1.0)).xyz;
	shade = 0.86 + 0.26 * fract(sin(dot(floor(at.xz * 2.0), vec2(12.99, 78.23))) * 437.58);
	float gust = 0.6 + 0.4 * sin(TIME * 0.45 + at.x * 0.05);
	vec3 off = vec3(sin(TIME * 1.3 + w.x * 0.6 + w.y * 0.8), 0.4 * sin(TIME * 2.1 + w.z * 1.1), cos(TIME * 1.1 + w.z * 0.7)) * wind * UV2.y * UV2.y * gust;
	VERTEX += off * mat3(MODEL_MATRIX) / max(dot(MODEL_MATRIX[1].xyz, MODEL_MATRIX[1].xyz), 0.01);
	lit = night_light(w, vec3(0.0));
}

void fragment() {
	vec4 c = texture(picture, UV);
	// (The leaves do not thin out in the smaller copies far off.)
	float lod = max(0.0, log2(max(length(dFdx(UV)), length(dFdy(UV))) * float(textureSize(picture, 0).x)));
	ALPHA = c.a * (1.0 + lod * 0.28);
	ALPHA_SCISSOR_THRESHOLD = 0.45;
	bool leaf = UV.x < 0.5 || UV.y < 0.5;
	ALBEDO = c.rgb * shade * mix(0.42, 1.0, UV2.x) * (leaf ? vec3(0.72, 0.74, 0.8) : vec3(0.58, 0.55, 0.52));
	// (Both sides of a leaf lit as the crown faces, not as its card does.)
	NORMAL = FRONT_FACING ? NORMAL : -NORMAL;
	if (leaf) {
		BACKLIGHT = vec3(0.10, 0.14, 0.03) * UV2.x;
	}
	ROUGHNESS = leaf ? 0.6 : 0.92;
	SPECULAR = 0.25;
	AO = UV2.x;
	AO_LIGHT_AFFECT = 0.25;
	EMISSION = ALBEDO * lit;
}
