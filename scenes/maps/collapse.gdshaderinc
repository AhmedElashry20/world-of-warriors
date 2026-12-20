// A building brought down by the shelling (CityMap.collapse): every vertex of it carries its
// building's number + 1 in CUSTOM0.r, and the map keeps one texel a building in the global
// collapse_tex: r the collapse's progress (0 standing, 1 down), g the building's foot (y), b its
// height, a the side it leans to (radians). Its vertices are pressed down to the foot as it goes,
// faster as it falls (as under its own weight), leaning a little and broken up on the way; at the
// end it lies flat under its rubble. Nothing is read while nothing has fallen (collapse_on).
global uniform sampler2D collapse_tex : filter_nearest;
global uniform float collapse_on;
// Round all the buildings down or coming down (min x, min z, max x, max z): a vertex outside it
// reads nothing (the whole district's walls would otherwise each read collapse_tex).
global uniform vec4 collapse_box;

vec3 collapse_shift(vec3 w, float id) {
	if (collapse_on < 0.5 || id < 0.5 || w.x < collapse_box.x || w.z < collapse_box.y || w.x > collapse_box.z || w.z > collapse_box.w) {
		return vec3(0.0);
	}
	ivec2 ts = textureSize(collapse_tex, 0);
	int i = int(id + 0.5) - 1;
	vec4 c = texelFetch(collapse_tex, ivec2(i % ts.x, i / ts.x), 0);
	if (c.r <= 0.0) {
		return vec3(0.0);
	}
	float p = clamp(c.r, 0.0, 1.0);
	float h = max(c.b, 1.0);
	float up = max(w.y - c.g, 0.0);
	float rel = clamp(up / h, 0.0, 1.0);
	// The upper floors go first and fastest: each height's own fall starts as the one under it gives.
	float k = clamp(p * 1.35 - (1.0 - rel) * 0.35, 0.0, 1.0);
	k = k * k;
	vec3 s = vec3(0.0, -up * k - 0.6 * p, 0.0);
	s.xz += vec2(cos(c.a), sin(c.a)) * rel * h * 0.14 * sin(min(p, 1.0) * 3.14159);
	// Broken up: each piece of wall (by the metre) thrown its own way as it goes.
	vec3 cell = floor(w * 0.8);
	float n = fract(sin(dot(cell, vec3(12.9898, 78.233, 37.719))) * 43758.5453);
	s += (vec3(n, fract(n * 7.13), fract(n * 3.71)) - 0.5) * vec3(1.4, 0.6, 1.4) * sin(min(p, 1.0) * 3.14159);
	return s;
}
