shader_type spatial;
render_mode cull_disabled, specular_disabled, diffuse_lambert;
// A flock of pigeons (FlockView): where each bird is and how it holds itself, from the seconds since the flock
// went up. On the ground they walk a little, stop and peck; put up, they climb with a clatter, wheel over
// the roofs and glide down again.

uniform float since = 1000.0;
uniform float up_secs = 24.0;
uniform float spread = 2.3;
uniform float wheel = 11.0;
uniform float high = 12.0;

varying vec3 tint;
varying float part;
varying float shine;

vec2 ground_at(vec4 r, float t) {
	float a = r.x * 6.2832;
	vec2 home = vec2(cos(a), sin(a)) * sqrt(r.y) * spread;
	// A walk of a few steps round its own place: standing most of the time, then on.
	float q = t * 0.16 + r.z * 40.0;
	float leg = floor(q) + smoothstep(0.62, 1.0, fract(q));
	return home + vec2(sin(leg * 2.4 + r.w * 9.0), cos(leg * 1.9 + r.x * 7.0)) * 0.42;
}

// The bird at `s` seconds since the flock went up, `t` the clock.
vec3 place_at(vec4 r, float s, float t) {
	float mine = s - r.w * 0.55;
	float late = (r.z - 0.5) * 1.6;
	float up = smoothstep(0.0, 2.8, mine) * (1.0 - smoothstep(up_secs - 5.0 + late, up_secs - 0.9 + late * 0.4, s));
	float out_ = smoothstep(0.7, 4.0, mine) * (1.0 - smoothstep(up_secs - 7.0 + late, up_secs - 2.0 + late * 0.4, s));
	vec2 g = ground_at(r, t);
	// The wheel: all the same way, spread along it like a cloth pulled round.
	float turn = r.x * 1.5 + s * 0.62 + 2.0 * sin(s * 0.21);
	float far = wheel * (0.72 + 0.4 * r.y) * (0.86 + 0.14 * sin(s * 0.5 + r.x));
	vec2 sky = vec2(cos(turn), sin(turn)) * far;
	float h = high + (r.z - 0.4) * 2.6 + sin(turn * 2.0 + r.y * 3.0) * 0.7;
	return vec3(mix(g.x, sky.x, out_), h * up, mix(g.y, sky.y, out_)).xyz;
}

void vertex() {
	vec4 r = INSTANCE_CUSTOM;
	float s = since;
	vec3 at = place_at(r, s, TIME);
	vec3 next = place_at(r, s + 0.08, TIME + 0.08);
	vec3 go = next - at;
	float flying = smoothstep(0.03, 0.5, at.y);
	float climbs = clamp(go.y / 0.08 / 5.0, -1.0, 1.0);

	vec3 v = VERTEX;
	vec3 n = NORMAL;
	part = UV.x;
	if (part > 0.7) {
		// The wing: folded along the back on the ground, beating in the air, held still now and then.
		float beat = 34.0 + r.y * 8.0;
		float glide = smoothstep(0.55, 0.8, sin(s * 0.9 + r.z * 6.0)) * step(5.0, s) * (1.0 - max(climbs, 0.0));
		glide = max(glide, smoothstep(up_secs - 6.0, up_secs - 4.5, s) * 0.8 * step(1.0, at.y));
		float lift = mix(sin(TIME * beat + r.x * 6.28) * 0.95 + 0.15, 0.22, glide);
		float side = UV2.y * 2.0 - 1.0;
		vec3 open = v;
		open.y += lift * UV.y * 0.26;
		open.x = side * mix(0.035, abs(v.x), 1.0 - 0.28 * abs(lift) * UV.y);
		vec3 shut = vec3(side * (0.052 - 0.030 * UV.y), 0.148 - 0.045 * UV.y, -0.045 + (v.z + 0.05) * 0.55 + UV.y * 0.16);
		v = mix(shut, open, flying);
		n = normalize(vec3(side * (0.8 - 0.7 * flying), 1.0, 0.0));
	} else if (part > 0.4) {
		// The feet: drawn up in flight.
		v.y = mix(v.y, 0.075, flying);
	} else if (part > 0.1) {
		// The neck: pecking on the ground, a nod with each step.
		float q = TIME * (0.55 + r.y * 0.3) + r.w * 20.0;
		float peck = smoothstep(0.35, 0.5, fract(q)) * (1.0 - smoothstep(0.8, 0.95, fract(q)));
		peck *= 0.75 + 0.25 * sin(TIME * 13.0 + r.x * 20.0);
		peck *= step(0.35, fract(sin(floor(q) * 12.9 + r.z * 78.2) * 43758.5)) * (1.0 - flying);
		v.y -= peck * UV.y * 0.165;
		v.z -= peck * UV.y * 0.012;
		// (Stretched out ahead in the air.)
		v.y -= flying * UV.y * 0.055;
		v.z -= flying * UV.y * 0.015;
	}
	// Facing the way it goes; standing, a way of its own.
	vec2 flat_go = go.xz;
	float own = r.w * 6.2832 + floor(TIME * 0.16 + r.z * 40.0) * 1.7;
	vec2 look = length(flat_go) > 0.012 ? normalize(flat_go) : vec2(sin(own), cos(own));
	float pitch = flying * clamp(climbs, -0.5, 0.8) * 0.8;
	v.yz = mat2(vec2(cos(pitch), -sin(pitch)), vec2(sin(pitch), cos(pitch))) * v.yz;
	// Into the wheel's turn.
	float bank = -flying * 0.45 * smoothstep(3.0, 6.0, s);
	v.y -= 0.12 * flying;
	v.xy = mat2(vec2(cos(bank), sin(bank)), vec2(-sin(bank), cos(bank))) * v.xy;
	mat3 turnto = mat3(vec3(-look.y, 0.0, look.x), vec3(0.0, 1.0, 0.0), vec3(-look.x, 0.0, -look.y));
	float size = 0.95 + r.z * 0.2;
	VERTEX = turnto * v * size + at;
	NORMAL = turnto * n;

	// Blue-grey, a few white and a few brown; dark wing tips, bars and tail.
	vec3 grey = vec3(0.31, 0.34, 0.40);
	vec3 coat = r.y < 0.16 ? vec3(0.66, 0.64, 0.60) : (r.y < 0.3 ? vec3(0.30, 0.20, 0.14) : (r.y < 0.45 ? vec3(0.13, 0.13, 0.15) : grey));
	tint = coat * (0.5 + UV2.x * 0.95);
	if (part > 0.4 && part < 0.6) {
		tint = vec3(0.55, 0.20, 0.17);
	}
	shine = (part > 0.1 && part < 0.4) ? (1.0 - abs(UV.y - 0.4) * 2.2) * 0.8 : 0.0;
}

void fragment() {
	// (A wing's top is lit whichever way its feathers happen to be wound.)
	if (part > 0.7 && !FRONT_FACING) {
		NORMAL = -NORMAL;
	}
	// The neck's green and violet.
	float edge = 1.0 - clamp(dot(NORMAL, VIEW), 0.0, 1.0);
	ALBEDO = mix(tint, mix(vec3(0.05, 0.17, 0.12), vec3(0.15, 0.07, 0.17), edge), max(shine, 0.0));
	ROUGHNESS = 0.8;
}
