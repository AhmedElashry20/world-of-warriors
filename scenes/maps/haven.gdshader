shader_type spatial;
render_mode cull_disabled;
#include "res://scenes/maps/vcol.gdshaderinc"
#include "res://scenes/maps/night_light.gdshaderinc"
// A guest house's door and what marks it (HavenView): the carved door, the woven band beside it, the
// brass lantern. The vertex colour's alpha says which: the door's picture (1), the band's (0.75),
// lit glass (0.25), else its own colour.

uniform sampler2D door_tex : source_color, filter_linear_mipmap_anisotropic, repeat_disable;
uniform sampler2D band_tex : source_color, filter_linear_mipmap_anisotropic, repeat_disable;
uniform sampler2D noise_tex : hint_default_white, filter_linear, repeat_enable;
// 1 while the house still takes a guest.
uniform float lit = 1.0;

varying vec3 at;
varying vec3 facing;
varying vec4 part;

void vertex() {
	part = COLOR;
	if (part.a > 0.7 && part.a < 0.8) {
		// The band stirs, its foot most.
		vec3 w = (MODEL_MATRIX * vec4(VERTEX, 1.0)).xyz;
		VERTEX.z -= UV.y * UV.y * (0.03 + 0.025 * sin(TIME * 1.7 + w.x + w.z));
	}
	at = (MODEL_MATRIX * vec4(VERTEX, 1.0)).xyz;
	facing = normalize((MODEL_MATRIX * vec4(NORMAL, 0.0)).xyz);
}

void fragment() {
	vec3 col = vcol(part.rgb);
	float rough = 0.85;
	float glow = 0.0;
	if (part.a > 0.9) {
		col = texture(door_tex, UV).rgb;
		rough = 0.7;
	} else if (part.a > 0.7) {
		col = texture(band_tex, UV).rgb;
		rough = 1.0;
	} else if (part.a > 0.55) {
		// Plaster laid by hand, rain-streaked under its head, splashed at the foot.
		vec2 q = abs(facing.y) > 0.5 ? at.xz : vec2(at.x + at.z, at.y);
		float a = texture(noise_tex, q * 0.21).r;
		float b = texture(noise_tex, q * vec2(1.3, 0.5) + a * 0.3).r;
		col *= 0.74 + 0.3 * a + 0.2 * b;
		col *= mix(0.62, 1.0, smoothstep(0.0, 0.5 + a * 0.5, at.y));
	} else if (part.a < 0.3) {
		glow = lit * (0.92 + 0.08 * sin(TIME * 9.0 + at.x) * sin(TIME * 5.3));
		col = mix(vec3(0.05, 0.045, 0.04), col, lit);
	}
	ALBEDO = col;
	ROUGHNESS = rough;
	EMISSION = col * (night_light(at, FRONT_FACING ? facing : -facing) + vec3(1.0, 0.72, 0.36) * glow * 2.2);
}
