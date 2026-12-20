shader_type spatial;
render_mode blend_mix, depth_draw_opaque, cull_back, diffuse_burley, specular_schlick_ggx;
#include "res://scenes/maps/collapse.gdshaderinc"
// The shops' signs drawn from one atlas (CityMap._atlas_signs, HijaziStyle._shopfronts): the
// picture as it is (roughness 0.85), lit by itself where `glow` is on (Bur Dubai's and Deira's lit
// boxes: the picture plus `emission`, as a StandardMaterial3D's emission adds), as the
// StandardMaterial3D they were; brought down with the building they
// hang on when the shelling drops it (collapse.gdshaderinc; CUSTOM0.r its number + 1).

uniform sampler2D texture_albedo : source_color, filter_linear_mipmap, repeat_enable;
uniform float roughness : hint_range(0.0, 1.0) = 0.85;
uniform vec3 emission : source_color = vec3(0.0);
uniform float glow = 0.0;

void vertex() {
	VERTEX += collapse_shift((MODEL_MATRIX * vec4(VERTEX, 1.0)).xyz, CUSTOM0.r) * mat3(MODEL_MATRIX);
}

void fragment() {
	vec3 tex = texture(texture_albedo, UV).rgb;
	ALBEDO = tex;
	METALLIC = 0.0;
	SPECULAR = 0.5;
	ROUGHNESS = roughness;
	EMISSION = glow * (emission + tex);
}
