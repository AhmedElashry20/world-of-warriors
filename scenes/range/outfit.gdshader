shader_type spatial;
#include "res://scenes/maps/night_light.gdshaderinc"
// The soldier's own clothes (the lobby's wardrobe): the uniform's grey cloth recoloured region by
// region (shirt, vest, trousers, boots; the helmet in its own material) through a gradient map on
// its brightness, so the weave, the folds and the print stay; skin, straps and metal keep their
// colour. The same recolouring as tools/team_camo.py bakes for the teams, done here so every
// choice costs no texture.

uniform sampler2D albedo_tex : filter_linear_mipmap_anisotropic, repeat_disable;
uniform sampler2D normal_tex : hint_normal, filter_linear_mipmap_anisotropic, repeat_disable;
uniform sampler2D rough_tex : hint_default_white, filter_linear_mipmap_anisotropic, repeat_disable;
uniform float roughness = 1.0;
uniform sampler2D ao_tex : hint_default_white, filter_linear_mipmap, repeat_disable;
// How the cloth takes the light, as NimrModel.LOOK gives its plain material: the normal map's
// depth, how much it shines, its sheen at the edges and how much shade its folds keep in the sun.
uniform float normal_depth = 1.0;
uniform float specular = 0.5;
uniform float rim = 0.0;
uniform float rim_tint = 0.5;
uniform float ao_light = 0.0;
// The shade side: how much of the baked AO darkens the sky's fill (all of it, with the dark cloth,
// left a soldier out of the sun near black against the walls in the same shade, Dec 13; the
// walls keep part of theirs too, building.gdshader ao_strength), and a little of the cloth's own
// colour as the light bounced up off the sunlit street and walls.
uniform float ao_strength = 0.55;
uniform float shade_lift = 0.12;
// 0: the gradient map above (the Rocketbox uniform's grey print); 1: a print laid over a plain
// cloth (NIMR's olive garments, one material each): our own blobs (print_blobs.png) pick one of
// the four stops, the cloth's own brightness shades it (folds, seams, pockets). `print_amount`
// 1 a camo, 0 a plain colour (the middle of the stops).
uniform int mode = 0;
uniform sampler2D print_tex : filter_linear_mipmap, repeat_enable;
uniform float print_scale = 2.0;
uniform float print_amount = 1.0;
uniform float lum_mid = 0.2;
// The city collection's prints (CityLooks: a layer a city), laid instead of the blobs from 0 up.
uniform sampler2DArray city_tex : filter_linear_mipmap, repeat_enable;
uniform float city_layer = -1.0;
// 2: a woven pattern (the shemagh's check, city_tex's last layer: black the coloured thread, white
// the base) in the stops' darkest (the thread) over their lightest (the base), shaded as mode 1.
const float WOVEN_LAYER = 12.0;
// The face mask's map holds the skin round the eyes: kept as it is.
uniform bool keep_skin = false;
// R: 1 the shirt, 0.5 the vest; G: the trousers; B: the boots (body_regions.png). Without a
// mask (the helmet) the whole texture is one region, the first.
uniform sampler2D region_tex : filter_nearest_mipmap, repeat_disable;
uniform bool use_regions = true;
// Four stops each, dark to light, in sRGB; a region whose `on` is 0 keeps the texture's colour.
uniform vec3 shirt[4];
uniform vec3 vest[4];
uniform vec3 pants[4];
uniform vec3 shoes[4];
uniform vec4 on = vec4(0.0);
// The cloth's brightness from dark to light (2nd and 98th percentile), the boots' whole range.
uniform vec2 cloth_range = vec2(0.173, 0.698);
uniform vec2 boot_range = vec2(0.08, 0.75);

vec3 to_linear(vec3 c) {
	return mix(c / 12.92, pow((c + 0.055) / 1.055, vec3(2.4)), step(vec3(0.04045), c));
}

// The cloth's colour (sRGB) as ALBEDO: the Compatibility renderer (the phones) lights in sRGB, the
// others in linear. Turned linear there too it came out darker and far too saturated: the
// desert camo gold and brown, the grey ones near black.
vec3 albedo_of(vec3 c) {
#if CURRENT_RENDERER == RENDERER_COMPATIBILITY
	return c;
#else
	return to_linear(c);
#endif
}

vec3 ramp(vec3 s[4], float t) {
	float x = clamp(t, 0.0, 1.0) * 3.0;
	if (x < 1.0) {
		return mix(s[0], s[1], x);
	} else if (x < 2.0) {
		return mix(s[1], s[2], x - 1.0);
	}
	return mix(s[2], s[3], x - 2.0);
}

vec3 band(vec3 s[4], float p) {
	float x = clamp(p, 0.0, 0.9999) * 4.0;
	float i = floor(x);
	float f = smoothstep(0.88, 1.0, fract(x));
	if (i < 1.0) {
		return mix(s[0], s[1], f);
	} else if (i < 2.0) {
		return mix(s[1], s[2], f);
	} else if (i < 3.0) {
		return mix(s[2], s[3], f);
	}
	return s[3];
}

// The street lamps' light where he stands (NightLight), worked out at the corners: it changes slowly.
varying vec3 lamps;

void vertex() {
	lamps = night_light((MODEL_MATRIX * vec4(VERTEX, 1.0)).xyz, mat3(MODEL_MATRIX) * NORMAL * 0.3);
}

void fragment() {
	vec3 rgb = texture(albedo_tex, UV).rgb;
	AO = mix(1.0, texture(ao_tex, UV).r, ao_strength);
	if (mode >= 1) {
		vec3 outp = rgb;
		bool skin = keep_skin && rgb.r > rgb.g + 0.08 && rgb.r > rgb.b + 0.12;
		if (on.x > 0.5 && !skin) {
			float lum1 = dot(rgb, vec3(0.299, 0.587, 0.114));
			vec3 c;
			if (mode == 2) {
				float thread = 1.0 - texture(city_tex, vec3(UV * print_scale, WOVEN_LAYER)).r;
				c = mix(shirt[3], shirt[0], thread);
			} else {
				float p = city_layer < -0.5 ? texture(print_tex, UV * print_scale).r
						: texture(city_tex, vec3(UV * print_scale, city_layer)).r;
				vec3 plain = mix(shirt[1], shirt[2], 0.5);
				c = mix(plain, band(shirt, p), print_amount);
			}
			outp = c * clamp(1.0 + (lum1 / lum_mid - 1.0) * 0.85, 0.45, 1.35);
		}
		ALBEDO = albedo_of(clamp(outp, 0.0, 1.0));
	} else {
		float lum = dot(rgb, vec3(0.299, 0.587, 0.114));
		float hi = max(rgb.r, max(rgb.g, rgb.b));
		float sat = (hi - min(rgb.r, min(rgb.g, rgb.b))) / max(hi, 1e-4);
		float cloth = clamp((0.32 - sat) / 0.12, 0.0, 1.0) * clamp((lum - 0.06) / 0.06, 0.0, 1.0);
		float t = (lum - cloth_range.x) / (cloth_range.y - cloth_range.x);
		vec3 outc = rgb;
		if (use_regions) {
			vec3 r = texture(region_tex, UV).rgb;
			if (r.b > 0.5 && on.w > 0.5) {
				// The boots, all of them (soles, laces): their leather is not grey enough to find.
				outc = ramp(shoes, (lum - boot_range.x) / (boot_range.y - boot_range.x));
			} else if (r.g > 0.5 && on.z > 0.5) {
				outc = mix(rgb, ramp(pants, t), cloth);
			} else if (r.r > 0.75 && on.x > 0.5) {
				outc = mix(rgb, ramp(shirt, t), cloth);
			} else if (r.r > 0.25 && r.r <= 0.75 && on.y > 0.5) {
				outc = mix(rgb, ramp(vest, t), cloth);
			}
		} else if (on.x > 0.5) {
			outc = mix(rgb, ramp(shirt, t), cloth);
		}
		ALBEDO = albedo_of(outc);
	}
	NORMAL_MAP = texture(normal_tex, UV).rgb;
	NORMAL_MAP_DEPTH = normal_depth;
	SPECULAR = specular;
	RIM = rim;
	RIM_TINT = rim_tint;
	AO_LIGHT_AFFECT = ao_light;
	ROUGHNESS = texture(rough_tex, UV).r * roughness;
	EMISSION = ALBEDO * (vec3(shade_lift) + lamps);
}
