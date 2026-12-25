shader_type spatial;
// The open shops of the old souqs and the goods before them (OwnWares), one material: goods wear the
// wares' sheet (vertex alpha 1; UV2.x the shade baked round each corner), an open front (vertex alpha
// 0; UV its room's number and place across, and up; UV2 its size in metres) looks into one of the
// rooms of own_shops.gdshaderinc. Brought down with their building (CUSTOM0.r, collapse.gdshaderinc).
render_mode blend_mix, depth_draw_opaque, cull_back, diffuse_burley, specular_schlick_ggx;
#include "res://scenes/maps/collapse.gdshaderinc"
#include "res://scenes/maps/own_shops.gdshaderinc"
#include "res://scenes/maps/night_light.gdshaderinc"

uniform sampler2D wares : source_color, filter_linear_mipmap_anisotropic, repeat_disable;
// How bright the rooms are, by day and by night (their own lamps lit).
uniform float room_day = 0.72;
uniform float room_night = 0.8;
uniform float night = 0.0;
varying vec3 wpos;
varying vec3 wnor;

void vertex() {
	wpos = (MODEL_MATRIX * vec4(VERTEX, 1.0)).xyz;
	wnor = normalize((MODEL_MATRIX * vec4(NORMAL, 0.0)).xyz);
	VERTEX += collapse_shift(wpos, CUSTOM0.r) * mat3(MODEL_MATRIX);
}

void fragment() {
	float foot = max(length(dFdx(wpos)), length(dFdy(wpos))) * 0.7;
	if (COLOR.a < 0.5) {
		vec3 n = normalize(vec3(wnor.x, 0.0, wnor.z));
		vec3 t = vec3(-n.z, 0.0, n.x);
		vec3 d = normalize(wpos - CAMERA_POSITION_WORLD);
		ALBEDO = vec3(0.0);
		EMISSION = own_shop_front(floor(UV.x), fract(UV.x), UV.y, UV2.x, UV2.y, d, t, n, foot) * mix(room_day, room_night * night_current(wpos.xz), night);
		ROUGHNESS = 1.0;
		SPECULAR = 0.0;
	} else {
		ALBEDO = texture(wares, UV).rgb * mix(0.5, 1.0, UV2.x);
		EMISSION = ALBEDO * night_light(wpos, wnor);
		AO = UV2.x;
		AO_LIGHT_AFFECT = 0.2;
		// (UV2.y 1: brass and copper.)
		METALLIC = UV2.y * 0.85;
		ROUGHNESS = mix(0.75, 0.34, UV2.y);
		SPECULAR = 0.35;
	}
}
