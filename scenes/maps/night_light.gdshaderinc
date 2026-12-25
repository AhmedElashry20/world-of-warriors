// The town's lamps on whatever stands in their light (NightLight): what to add to a surface's
// EMISSION, times its own colour. `p` the point and `n` the way it faces (world).
global uniform sampler2D night_map : filter_linear, repeat_disable;
global uniform vec4 night_rect;

// The four quarters' power (CityLights), each side of the picture's middle.
global uniform vec4 night_power;

float night_current(vec2 at) {
	if (night_rect.z <= 0.0) {
		return 1.0;
	}
	vec2 uv = (at - night_rect.xy) * night_rect.zw;
	vec2 row = uv.y < 0.5 ? night_power.xy : night_power.zw;
	return uv.x < 0.5 ? row.x : row.y;
}

// Whether the street lamp that stands at `at` burns: its quarter has power, and its own light is in the
// picture (a lamp shot out has left it, but for what the next one throws there). For what is drawn of a
// lamp besides that light: its corona, its streak on the wet road.
float night_lamp(vec2 at) {
	if (night_rect.z <= 0.0) {
		return 1.0;
	}
	return night_current(at) * smoothstep(0.12, 0.34, textureLod(night_map, (at - night_rect.xy) * night_rect.zw, 0.0).a);
}

const vec3 STREET_LAMP = vec3(1.0, 0.7, 0.42);

vec3 night_light(vec3 p, vec3 n) {
	if (night_rect.z <= 0.0) {
		return vec3(0.0);
	}
	// (Read a little out from a wall: the light is on the street before it, not inside it.)
	vec2 uv = (p.xz + n.xz * 1.6 - night_rect.xy) * night_rect.zw;
	vec4 l = textureLod(night_map, uv, 0.0);
	// Under the lamps' heads (5.8 m) and the lanterns and signs (2.5 to 4 m), not over them.
	float high = 1.0 - smoothstep(3.0, 8.0, p.y);
	float low = 1.0 - smoothstep(2.4, 6.0, p.y);
	vec3 all = STREET_LAMP * ((l.a * l.a * 0.8 + l.a * 0.55) * high) + l.rgb * (low * 1.9);
	// (Held back where lamps lie on each other: a pale wall behind a lamp post came out blank white.)
	return all / (1.0 + dot(all, vec3(0.3, 0.45, 0.25)) * (n == vec3(0.0) ? 0.15 : 0.95));
}

// The lamps and signs mirrored in smooth ground, long towards the eye as they are on asphalt by
// night: where the mirrored line of sight comes up to a sign's height, and to a lamp's, what light
// is painted there. No lamp is drawn again, whatever their number. `v` from the eye to the point,
// `grain` the ground's own unevenness (-1..1), which draws each light out into a broken streak.
vec3 night_mirror(vec3 p, vec3 v, vec2 grain, float fine) {
	if (night_rect.z <= 0.0 || v.y > -0.2) {
		return vec3(0.0);
	}
	vec2 on = v.xz / -v.y;
	float steep = length(on);
	on *= min(1.0, 9.0 / max(steep, 0.01));
	vec2 at = p.xz + grain * 0.7 - night_rect.xy;
	on *= 1.0 + grain.y * 1.3;
	vec4 a = textureLod(night_map, (at + on * 2.6) * night_rect.zw, 0.0);
	vec4 b = textureLod(night_map, (at + on * 5.4) * night_rect.zw, 0.0);
	vec3 low = a.rgb * a.rgb;
	float high = b.a * b.a;
	if (fine > 0.5) {
		vec4 c = textureLod(night_map, (at + on * 3.9) * night_rect.zw, 0.0);
		vec4 d = textureLod(night_map, (at + on * 7.4) * night_rect.zw, 0.0);
		low = (low + c.rgb * c.rgb) * 0.62;
		high = (high + c.a * c.a * 0.5 + d.a * d.a * 0.6) * 0.5;
	}
	// More the flatter it is looked at.
	float graze = smoothstep(0.8, 7.0, steep);
	return (low * 3.4 + STREET_LAMP * high * high * 2.2) * graze;
}
