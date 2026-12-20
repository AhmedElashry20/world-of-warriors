shader_type spatial;
render_mode blend_mix, depth_draw_opaque, cull_disabled, diffuse_burley, specular_schlick_ggx;
#include "res://scenes/maps/collapse.gdshaderinc"
// The things on Jeddah's roofs (HijaziStyle.roofs): the tanks, rooms, coolers, dishes and screens,
// drawn as the plain vertex-coloured StandardMaterial3D they were (sRGB vertex colours, roughness
// 0.85, both sides), and brought down with the building they stand on when the shelling drops it
// (collapse.gdshaderinc; CUSTOM0.r is that building's number + 1).

uniform float roughness : hint_range(0.0, 1.0) = 0.85;

void vertex() {
	VERTEX += collapse_shift((MODEL_MATRIX * vec4(VERTEX, 1.0)).xyz, CUSTOM0.r) * mat3(MODEL_MATRIX);
	if (!OUTPUT_IS_SRGB) {
		COLOR.rgb = mix(pow((COLOR.rgb + vec3(0.055)) * (1.0 / (1.0 + 0.055)), vec3(2.4)), COLOR.rgb * (1.0 / 12.92), lessThan(COLOR.rgb, vec3(0.04045)));
	}
}

void fragment() {
	ALBEDO = COLOR.rgb;
	METALLIC = 0.0;
	SPECULAR = 0.5;
	ROUGHNESS = roughness;
}
