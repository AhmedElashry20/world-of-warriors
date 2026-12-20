shader_type spatial;
#include "res://scenes/maps/collapse.gdshaderinc"

uniform sampler2D artwork : source_color, filter_linear_mipmap_anisotropic, repeat_disable;
uniform bool lit = false;

void vertex() {
	VERTEX += collapse_shift((MODEL_MATRIX * vec4(VERTEX, 1.0)).xyz, CUSTOM0.r) * mat3(MODEL_MATRIX);
}

void fragment() {
	// Inset the crop by three texels, keeping ~4 cm of the painted rim.
	vec2 cell = vec2(682.0, 170.0) * UV2 + vec2(4.0, 7.0);
	vec3 print_rgb = texture(artwork, (cell + UV * vec2(676.0, 164.0)) / 2048.0).rgb;
	float face = step(0.5, COLOR.r);
	vec3 housing = mix(vec3(0.105, 0.119, 0.136), vec3(0.27, 0.28, 0.28), 1.0 - UV.y);
	ALBEDO = mix(housing, print_rgb, face);
	ROUGHNESS = mix(0.45, 0.78, face);
	METALLIC = (1.0 - face) * 0.55;
	if (lit) {
		vec2 edge = min(UV, 1.0 - UV) * vec2(4.0, 1.0);
		float trim = smoothstep(0.034, 0.060, min(edge.x, edge.y));
		float ink = smoothstep(0.38, 0.93, max(max(print_rgb.r, print_rgb.g), print_rgb.b));
		float tube = smoothstep(0.04, 0.18, abs(UV.x - 0.62));
		float power = mix(1.0, 0.12 + 0.88 * tube, COLOR.g);
		EMISSION = face * print_rgb * (0.16 + trim * power * (0.49 + 0.64 * ink));
	}
}
