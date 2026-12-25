shader_type spatial;
// The doors, balcony railings, washing and plants on the houses' fronts (OwnFronts): one sheet, cut out by its
// alpha, painted by the vertex colour. Brought down with their building (CUSTOM0.r).
render_mode blend_mix, depth_draw_opaque, cull_disabled, diffuse_burley, specular_schlick_ggx;
#include "res://scenes/maps/collapse.gdshaderinc"
#include "res://scenes/maps/vcol.gdshaderinc"
#include "res://scenes/maps/night_light.gdshaderinc"

uniform sampler2D sheet : source_color, filter_linear_mipmap_anisotropic, repeat_disable;
varying vec3 wpos;
varying vec3 lit;

void vertex() {
	wpos = (MODEL_MATRIX * vec4(VERTEX, 1.0)).xyz;
	lit = night_light(wpos, normalize((MODEL_MATRIX * vec4(NORMAL, 0.0)).xyz));
	VERTEX += collapse_shift(wpos, CUSTOM0.r) * mat3(MODEL_MATRIX);
}

void fragment() {
	vec4 c = texture(sheet, UV);
	// (Thin iron does not melt away in the smaller copies far off.)
	float lod = max(0.0, log2(max(length(dFdx(UV)), length(dFdy(UV))) * float(textureSize(sheet, 0).x)));
	ALPHA = c.a * (1.0 + lod * 0.35);
	ALPHA_SCISSOR_THRESHOLD = 0.45;
	ALBEDO = c.rgb * vcol(COLOR.rgb);
	NORMAL = FRONT_FACING ? NORMAL : -NORMAL;
	ROUGHNESS = 0.7;
	SPECULAR = 0.3;
	EMISSION = ALBEDO * lit;
}
