shader_type spatial;
render_mode blend_mix, depth_draw_opaque, cull_disabled, diffuse_burley, specular_schlick_ggx;
#include "res://scenes/maps/collapse.gdshaderinc"
// Damascus's and Amman's souq bays and their signs (DamasceneStyle.souq_shops): the signs' atlas
// with a white patch the painted parts sample, their vertex colour over it (as it is), both sides,
// roughness 0.85, as the StandardMaterial3D they were; brought down with their building
// (collapse.gdshaderinc; CUSTOM0.r its number + 1).

uniform sampler2D texture_albedo : source_color, filter_linear_mipmap, repeat_enable;
uniform float roughness : hint_range(0.0, 1.0) = 0.85;
uniform float metallic : hint_range(0.0, 1.0) = 0.0;

void vertex() {
	VERTEX += collapse_shift((MODEL_MATRIX * vec4(VERTEX, 1.0)).xyz, CUSTOM0.r) * mat3(MODEL_MATRIX);
}

void fragment() {
	vec4 albedo_tex = texture(texture_albedo, UV);
	albedo_tex *= COLOR;
	ALBEDO = albedo_tex.rgb;
	METALLIC = metallic;
	SPECULAR = 0.5;
	ROUGHNESS = roughness;
}
