// Our own shops (tools/assets/blender/own/make_shops.py): sixteen rooms full of real goods, each
// modelled and pictured once through its open front by an eye SHOP_EYE of a room's depth out from the
// glass, two across and eight down on one sheet, with a second small sheet of how far in everything
// stands. The eye's way into the room is followed in a few looks until it is behind something: the
// sacks, counters and shelves stand up and turn with the player's step.
uniform sampler2D shop_rooms : source_color, filter_linear_mipmap, repeat_disable;
uniform sampler2D shop_depth : hint_default_white, filter_nearest, repeat_disable;
uniform int shop_steps = 7;
// How much of the front a pixel may cover (m) for that to be worth doing; coarser, the picture alone.
uniform float shop_near = 0.03;
const float SHOP_EYE = 1.5;

// Where on its picture the eye that took it saw place `k` of the room (0..1 each way).
vec2 shop_at(vec3 k) {
	vec2 at = 0.5 + (k.xy - 0.5) * SHOP_EYE / (SHOP_EYE + k.z);
	// (Across runs to the left as one looks in: cross(normal, up).)
	return 1.0 - at;
}

float shop_far(vec2 at, vec2 tile) {
	return textureLod(shop_depth, (tile + clamp(at, vec2(0.004, 0.008), vec2(0.996, 0.992))) / vec2(2.0, 8.0), 0.0).r;
}

// Room `id` seen from `p` on its front to `q` where the ray meets its walls (the room from `lo` to
// `hi`, metres, z into the wall); `foot` how much of the front one pixel covers (m).
vec3 own_shop(float id, vec3 p, vec3 q, vec3 lo, vec3 hi, float foot) {
	float n = mod(id, 16.0);
	vec2 tile = vec2(mod(n, 2.0), floor(n * 0.5));
	vec3 a = clamp((p - lo) / (hi - lo), 0.0, 1.0);
	vec3 b = clamp((q - lo) / (hi - lo), 0.0, 1.0);
	float s0 = 0.0;
	float s1 = 1.0;
	vec3 k = b;
	// (What stands there is taken to be as thick as a look is long: a lamp hung before a wall is a
	// lamp, not a bar from it to the wall.)
	float thick = 1.3 * (b.z - a.z) / float(shop_steps) + 0.1;
	bool met = false;
	// (Far off the picture alone will do.)
	if (foot < shop_near) {
		for (int i = 1; i <= shop_steps; i++) {
			float s = float(i) / float(shop_steps);
			k = mix(a, b, s);
			float in_by = k.z - shop_far(shop_at(k), tile) - 0.012;
			if (in_by > 0.0 && in_by < thick) {
				s1 = s;
				met = true;
				break;
			}
			s0 = s;
		}
		for (int i = 0; met && i < (shop_steps > 7 ? 4 : 2); i++) {
			float s = 0.5 * (s0 + s1);
			k = mix(a, b, s);
			if (k.z > shop_far(shop_at(k), tile) + 0.012) {
				s1 = s;
			} else {
				s0 = s;
			}
		}
		k = mix(a, b, s1);
	}
	vec2 at = shop_at(k);
	vec2 ts = vec2(textureSize(shop_rooms, 0));
	// (The mipmap by hand: the sheet's rooms lie side by side, their edges kept off each other's.)
	float lod = clamp(log2(max(foot * ts.x * 0.5 / (hi.x - lo.x), 1.0)), 0.0, 5.0);
	// (What the taking eye never saw, behind a thing that hangs there: the soft colour around it.)
	if (!met && foot < shop_near) {
		lod = max(lod, 4.5 * smoothstep(0.06, 0.16, k.z - shop_far(at, tile)));
	}
	vec2 edge = exp2(lod) * vec2(2.0, 8.0) / ts;
	return textureLod(shop_rooms, (tile + clamp(at, edge, 1.0 - edge)) / vec2(2.0, 8.0), lod).rgb;
}

// The same through an open front `w` x `h` metres with nothing else worked out: the point on it (`u`
// across, `v` up, 0..1), the ray `d` (world), the front's across `t` and its outward normal `n`.
vec3 own_shop_front(float id, float u, float v, float w, float h, vec3 d, vec3 t, vec3 n, float foot) {
	vec3 p = vec3(u * w, v * h, 0.0);
	vec3 r = vec3(dot(d, t), d.y, max(dot(d, -n), 0.001));
	float rw = max(w + 0.9, 3.0);
	vec3 lo = vec3(0.5 * (w - rw), 0.0, 0.0);
	vec3 hi = vec3(0.5 * (w + rw), h + 0.35, 3.2);
	float tx = ((r.x > 0.0 ? hi.x : lo.x) - p.x) / (abs(r.x) > 0.0001 ? r.x : 0.0001);
	float ty = ((r.y > 0.0 ? hi.y : lo.y) - p.y) / (abs(r.y) > 0.0001 ? r.y : 0.0001);
	float tz = (hi.z - p.z) / r.z;
	return own_shop(id, p, p + r * min(min(tx, ty), tz), lo, hi, foot);
}
