shader_type spatial;
render_mode blend_mix, depth_draw_opaque, cull_back, diffuse_burley, specular_schlick_ggx;
#include "res://scenes/maps/collapse.gdshaderinc"
#include "res://scenes/maps/night_light.gdshaderinc"
// Jeddah's shop bays (HijaziStyle._shopfronts): the rolled steel of the shutters (its picture and
// its ridges' normal map) under each bay's paint (sRGB vertex colours), as the StandardMaterial3D
// they were (roughness 0.7, metallic 0.3); brought down with their building (collapse.gdshaderinc).

uniform sampler2D texture_albedo : source_color, filter_linear_mipmap, repeat_enable;
uniform sampler2D texture_normal : hint_roughness_normal, filter_linear_mipmap, repeat_enable;
uniform float normal_scale = 1.4;
uniform float roughness : hint_range(0.0, 1.0) = 0.7;
uniform float metallic : hint_range(0.0, 1.0) = 0.3;

// The street's lamps on it by night.
varying vec3 lit;

void vertex() {
	lit = night_light((MODEL_MATRIX * vec4(VERTEX, 1.0)).xyz, normalize(mat3(MODEL_MATRIX) * NORMAL));
	VERTEX += collapse_shift((MODEL_MATRIX * vec4(VERTEX, 1.0)).xyz, CUSTOM0.r) * mat3(MODEL_MATRIX);
	if (!OUTPUT_IS_SRGB) {
		COLOR.rgb = mix(pow((COLOR.rgb + vec3(0.055)) * (1.0 / (1.0 + 0.055)), vec3(2.4)), COLOR.rgb * (1.0 / 12.92), lessThan(COLOR.rgb, vec3(0.04045)));
	}
}

void fragment() {
	vec4 albedo_tex = texture(texture_albedo, UV);
	albedo_tex *= COLOR;
	ALBEDO = albedo_tex.rgb;
	EMISSION = albedo_tex.rgb * lit;
	METALLIC = metallic;
	SPECULAR = 0.5;
	ROUGHNESS = roughness;
	NORMAL_MAP = texture(texture_normal, UV).rgb;
	NORMAL_MAP_DEPTH = normal_scale;
}
