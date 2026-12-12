shader_type spatial;
// The city round the district's blocks and the district's own buildings' proxies: in the scene's
// fog, as the district's buildings are (a proxy takes over from its building at the same haze).
// See skyline.gdshaderinc. (Its vertex colours are written linear already, CityMap._sky_colour
// and WALL_MEANS: not through vcol(), which on Forward+ darkened every proxy and block twice.)

#include "res://scenes/maps/skyline.gdshaderinc"

// On the compatibility renderer (the phones) vertex colours come out as if sRGB, made linear once
// more: the proxies darker and more orange than the buildings they stand for (from the plane, a
// patchwork of brown boxes among the pale real ones, Dec 12). Undone there.
vec3 sky_col(vec3 c) {
#if CURRENT_RENDERER == RENDERER_COMPATIBILITY
	return mix(1.055 * pow(c, vec3(1.0 / 2.4)) - 0.055, c * 12.92, vec3(lessThan(c, vec3(0.0031308))));
#else
	return c;
#endif
}

void fragment() {
	vec3 a;
	vec3 e;
	float r;
	float s;
	sky_wall(sky_col(COLOR.rgb), UV, fwidth(UV), sky_up, a, e, r, s);
	ALBEDO = a;
	EMISSION = e;
	ROUGHNESS = r;
	SPECULAR = s;
}
