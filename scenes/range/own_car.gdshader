shader_type spatial;
// Our own cars (tools/assets/blender/own/make_cars.py): the whole car but its glass in one surface and
// one draw call, from one picture sheet. The sheet's alpha says where the skin is painted, in the
// instance's colour (a MultiMesh's, `by_instance`) or `paint`; UV2.x is the shade baked round each
// corner; a film of dust lies on what looks up and along the sills, more on some cars than others.
render_mode blend_mix, depth_draw_opaque, cull_back, diffuse_burley, specular_schlick_ggx;
#include "res://scenes/maps/vcol.gdshaderinc"
#include "res://scenes/maps/night_light.gdshaderinc"

uniform sampler2D diff : source_color, filter_linear_mipmap_anisotropic, repeat_disable;
uniform sampler2D mre : hint_default_black, filter_linear_mipmap, repeat_disable;
uniform sampler2D nor : hint_normal, filter_linear_mipmap, repeat_disable;
uniform vec3 paint : source_color = vec3(0.8);
uniform bool by_instance = false;
// How much its lamps glow (parked: the glass only catches the light).
uniform float lamps = 0.12;
uniform vec3 dust_colour : source_color = vec3(0.56, 0.48, 0.38);
uniform float dust = 0.5;
varying flat vec3 skin;
varying flat float dusty;
varying vec2 lie;
// The street's lamps on it by night.
varying vec3 lit;

void vertex() {
	skin = by_instance ? vcol(COLOR.rgb) : paint;
	vec3 at = MODEL_MATRIX[3].xyz;
	dusty = dust * (by_instance ? 0.35 + 1.1 * fract(sin(dot(floor(at.xz * 2.0), vec2(12.99, 78.23))) * 437.58) : 0.5);
	lit = night_light((MODEL_MATRIX * vec4(VERTEX, 1.0)).xyz, mat3(MODEL_MATRIX) * NORMAL * 0.3);
	// Up-facing, and low on the sides.
	lie = vec2(max(NORMAL.y, 0.0), 1.0 - smoothstep(0.18, 0.62, VERTEX.y));
}

void fragment() {
	vec4 d = texture(diff, UV);
	vec3 m = texture(mre, UV).rgb;
	float open = UV2.x;
	vec3 c = d.rgb * mix(vec3(1.0), skin, d.a);
	float film = clamp((lie.x * lie.x * 0.30 + lie.y * 0.55) * dusty, 0.0, 0.8) * open;
	ALBEDO = mix(c, dust_colour, film) * mix(0.35, 1.0, open);
	ROUGHNESS = mix(m.g, 0.9, film);
	METALLIC = m.b * (1.0 - film);
	SPECULAR = 0.5;
	AO = open;
	AO_LIGHT_AFFECT = 0.25;
	NORMAL_MAP = texture(nor, UV).rgb;
	EMISSION = d.rgb * m.r * lamps + ALBEDO * lit;
}
