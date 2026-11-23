// The tall buildings round the district (30 m and more, near and far: skyline_tall.gdshader and
// skyline_far.gdshader): their own haze in place of the scene's fog. The fog is as thick 300 m up as
// at the ground, so a tower's top 2 km off was as hidden as its foot (4% of it left); dust and haze
// lie low, so here the haze thins with height, half gone by `haze_height` * ln 2 up (sky_thinning: its
// mean over the line of sight from the ground to the point, 1 at the ground, as the scene's fog).
// The scene fog's colour and density (CityMap.set_haze), with the sun's glow through it; no aerial
// perspective (the sky's own colour behind). See skyline.gdshaderinc.

#include "res://scenes/maps/skyline.gdshaderinc"

// (Linear: the fog's colour times its light energy.)
uniform vec3 haze = vec3(0.69, 0.6, 0.47);
uniform float density = 0.0016;
uniform float haze_height = 150.0;
// Towards the sun, and its light times the fog's sun scatter (linear).
uniform vec3 sun_to = vec3(0.0, 1.0, 0.0);
uniform vec3 sun_glow = vec3(0.0);

float sky_thinning(float h) {
	return h < 1.0 ? 1.0 : haze_height * (1.0 - exp(-h / haze_height)) / h;
}

void fragment() {
	vec3 a;
	vec3 e;
	float r;
	float s;
	sky_wall(COLOR.rgb, UV, fwidth(UV), sky_up, a, e, r, s);
	vec3 eye = INV_VIEW_MATRIX[3].xyz;
	vec3 to = sky_world - eye;
	float dist = max(length(to), 0.001);
	// What of the wall reaches the eye; the rest is haze.
	float tr = exp(-density * dist * sky_thinning(max(sky_world.y, 0.0)));
	vec3 fog = haze + sun_glow * pow(max(dot(to / dist, sun_to), 0.0), 8.0);
	ALBEDO = a * tr;
	SPECULAR = s * tr;
	ROUGHNESS = r;
	EMISSION = e * tr + fog * (1.0 - tr);
#ifdef SKY_FAR
	// (Drawn with the transparent things, after the sky, in the mesh's order, farthest first, and
	// tested against the depth of all else but writing none: pulled in, the towers stand metres
	// apart in depth, under what the depth buffer tells apart 3 km off, so their order is the mesh's.)
	ALPHA = 1.0;
#endif
}
