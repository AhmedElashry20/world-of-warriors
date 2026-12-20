shader_type spatial;
render_mode blend_mix, depth_draw_opaque, cull_back, diffuse_burley, specular_schlick_ggx;
#include "res://scenes/maps/collapse.gdshaderinc"
// Beirut's tiled roofs (DamasceneStyle.tiled_roofs): the clay tiles' picture, normal map and
// roughness (its green channel) under each roof's shade (sRGB vertex colours), as the
// StandardMaterial3D they were; brought down with the house under them when the shelling drops it
// (collapse.gdshaderinc; CUSTOM0.r its number + 1).

uniform sampler2D texture_albedo : source_color, filter_linear_mipmap_anisotropic, repeat_enable;
uniform sampler2D texture_normal : hint_roughness_normal, filter_linear_mipmap_anisotropic, repeat_enable;
uniform sampler2D texture_roughness : hint_roughness_g, filter_linear_mipmap_anisotropic, repeat_enable;

void vertex() {
	VERTEX += collapse_shift((MODEL_MATRIX * vec4(VERTEX, 1.0)).xyz, CUSTOM0.r) * mat3(MODEL_MATRIX);
	if (!OUTPUT_IS_SRGB) {
		COLOR.rgb = mix(pow((COLOR.rgb + vec3(0.055)) * (1.0 / (1.0 + 0.055)), vec3(2.4)), COLOR.rgb * (1.0 / 12.92), lessThan(COLOR.rgb, vec3(0.04045)));
	}
}

void fragment() {
	vec4 albedo_tex = texture(texture_albedo, UV);
	albedo_tex *= COLOR;
	ALBEDO = albedo_tex.rgb;
	METALLIC = 0.0;
	SPECULAR = 0.5;
	ROUGHNESS = dot(texture(texture_roughness, UV), vec4(0.0, 1.0, 0.0, 0.0));
	NORMAL_MAP = texture(texture_normal, UV).rgb;
	NORMAL_MAP_DEPTH = 1.0;
}
