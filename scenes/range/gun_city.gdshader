shader_type spatial;
render_mode cull_disabled;
// A weapon in a city's pattern (GunPaint, CityLooks.GUN): the pattern laid as enamel over the gun's
// own maps, so its wear, screws and shade still read. The pattern is measured in metres on the
// whole gun (`to_gun`: this part's place on it), so it runs on from part to part and is the same
// size on every gun; each face takes it from the side it looks to, one read of it a pixel (a phone's
// triplanar costs six).

uniform sampler2D pattern : source_color, filter_linear_mipmap_anisotropic, repeat_enable;
uniform float tile = 0.085;
uniform mat4 to_gun = mat4(1.0);
uniform mat3 turn_to_gun = mat3(1.0);

// The gun's own material (BaseMaterial3D), as GunPaint reads it off.
uniform sampler2D albedo_tex : source_color, hint_default_white, filter_linear_mipmap_anisotropic, repeat_enable;
uniform sampler2D normal_tex : hint_normal, filter_linear_mipmap_anisotropic, repeat_enable;
uniform sampler2D rough_tex : hint_default_white, filter_linear_mipmap, repeat_enable;
uniform sampler2D metal_tex : hint_default_white, filter_linear_mipmap, repeat_enable;
uniform sampler2D ao_tex : hint_default_white, filter_linear_mipmap, repeat_enable;
uniform vec4 rough_pick = vec4(1.0, 0.0, 0.0, 0.0);
uniform vec4 metal_pick = vec4(1.0, 0.0, 0.0, 0.0);
uniform vec4 ao_pick = vec4(1.0, 0.0, 0.0, 0.0);
uniform vec3 own : source_color = vec3(1.0);
uniform float roughness = 1.0;
uniform float metallic = 0.0;
uniform float normal_depth = 1.0;
uniform bool vertex_colour = false;

varying vec3 at;
varying vec3 face;

void vertex() {
	at = (to_gun * vec4(VERTEX, 1.0)).xyz / tile;
	face = turn_to_gun * NORMAL;
}

void fragment() {
	vec3 n = abs(face);
	// (Along the barrel first: the rows of a pattern run down the gun.)
	vec2 uv = n.x >= n.y && n.x >= n.z ? vec2(at.z, -at.y) : (n.y >= n.z ? vec2(at.z, at.x) : vec2(at.x, -at.y));
	vec3 p = texture(pattern, uv).rgb;
	vec3 base = texture(albedo_tex, UV).rgb * own;
	if (vertex_colour) {
		base *= COLOR.rgb;
	}
	float l = dot(base, vec3(0.2126, 0.7152, 0.0722));
#if CURRENT_RENDERER != RENDERER_COMPATIBILITY
	l = pow(l, 0.4545);
#endif
	// The gun's own light and dark kept over the enamel; its darkest parts stay near black.
	ALBEDO = p * mix(0.30, 0.98, smoothstep(0.04, 0.42, l));
	NORMAL_MAP = texture(normal_tex, UV).rgb;
	NORMAL_MAP_DEPTH = normal_depth;
	ROUGHNESS = clamp(dot(texture(rough_tex, UV), rough_pick) * roughness, 0.32, 0.85);
	METALLIC = dot(texture(metal_tex, UV), metal_pick) * metallic * 0.3;
	AO = dot(texture(ao_tex, UV), ao_pick);
}
