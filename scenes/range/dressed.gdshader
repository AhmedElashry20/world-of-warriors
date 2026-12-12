shader_type spatial;
// A dressed townsperson drawn as one surface (one skinning pass per person, which is what costs
// most on this GPU driver): skin, face, hair, robe and head cloth, told apart by UV2.x.
//   0 body skin, 1 face, 2 hair (cut out by alpha), 3 robe and bisht, 4 head cloth,
//   5 patterned head cloth (shemagh).
// Cloth colours are in the vertex colour; the other parts' vertex colour is white.
// Every texture is sampled and the results weighted, so no texture is read inside a branch.
render_mode cull_disabled;
#include "res://scenes/maps/vcol.gdshaderinc"

uniform sampler2D body_albedo : source_color, filter_linear_mipmap_anisotropic;
uniform sampler2D body_normal : hint_normal, filter_linear_mipmap_anisotropic;
uniform sampler2D body_rough : hint_roughness_r, filter_linear_mipmap_anisotropic;
uniform sampler2D head_albedo : source_color, filter_linear_mipmap_anisotropic;
uniform sampler2D head_normal : hint_normal, filter_linear_mipmap_anisotropic;
uniform sampler2D head_rough : hint_roughness_r, filter_linear_mipmap_anisotropic;
uniform sampler2D hair : source_color, filter_linear_mipmap;
uniform sampler2D cloth_normal : hint_normal, filter_linear_mipmap_anisotropic;
uniform sampler2D cloth_rough : hint_roughness_r, filter_linear_mipmap_anisotropic;
uniform sampler2D pattern : source_color, filter_linear_mipmap;

varying float part;

void vertex() {
	part = UV2.x;
}

void fragment() {
	float p = floor(part + 0.5);
	float w_body = step(abs(p - 0.0), 0.1);
	float w_head = step(abs(p - 1.0), 0.1);
	float w_hair = step(abs(p - 2.0), 0.1);
	float w_cloth = step(2.5, p);
	float w_pattern = step(abs(p - 5.0), 0.1);

	vec4 hair_c = texture(hair, UV);
	vec3 skin = texture(body_albedo, UV).rgb * w_body + texture(head_albedo, UV).rgb * w_head + hair_c.rgb * w_hair;
	vec3 cloth = mix(vec3(1.0), texture(pattern, UV).rgb, w_pattern) * w_cloth;
	ALBEDO = (skin + cloth) * vcol(COLOR.rgb);
	if (w_hair > 0.5 && hair_c.a < 0.4) {
		discard;
	}

	vec3 flat_normal = vec3(0.5, 0.5, 1.0);
	NORMAL_MAP = texture(body_normal, UV).rgb * w_body + texture(head_normal, UV).rgb * w_head
		+ texture(cloth_normal, UV).rgb * w_cloth + flat_normal * w_hair;
	NORMAL_MAP_DEPTH = mix(1.0, 0.7, w_cloth);
	ROUGHNESS = texture(body_rough, UV).r * w_body + texture(head_rough, UV).r * w_head
		+ texture(cloth_rough, UV).r * w_cloth + 0.8 * w_hair;
}
