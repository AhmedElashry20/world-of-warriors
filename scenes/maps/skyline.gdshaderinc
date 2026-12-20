// The city round the district (CityMap._skyline: its blocks and tall buildings) and the district's
// own buildings drawn simply past the view's detail distance (CityMap._proxies). Included by
// skyline.gdshader (in the scene's fog, as the district's own buildings are) and skyline_tall.gdshader
// (the tall buildings, in a haze that thins with height).
//
// Walls: rows of windows, UV.x one bay and UV.y one floor (counted from the ground); roofs (their
// normal up) plain. A window takes win.x to win.y of a bay across and win.z to win.w of a floor up.
// At night a share (lit_share) of them is lit, each window its own (by the wall's colour and its
// place), as bright as a room's lamp.
#include "res://scenes/maps/collapse.gdshaderinc"
uniform vec4 win = vec4(0.25, 0.75, 0.3, 0.75);
// (Linear colours: the glass dark, the sky's reflection on it is the renderer's.)
uniform vec3 glass = vec3(0.05, 0.06, 0.075);
uniform float night = 0.0;
uniform vec3 lamp = vec3(1.0, 0.5, 0.2);
uniform float lamp_energy = 1.1;
uniform float lit_share = 0.25;
// Rain: the walls darker and the roofs shinier when wet (TimeOfDay.apply_weather).
global uniform float wet;
// Proxies (`proxy`): each of the district's buildings drawn only further than `detail` metres from
// the view to UV2's point and COLOR.a * 128 m up (the middle of the bounds of its chunk's mesh, where
// Godot measures that mesh's visibility range to): the chunk's own mesh ends at `detail`, its proxy
// begins 2 m before (inset, so inside the real walls while both are drawn). With `detail` 0 none is.
uniform bool proxy = false;
uniform float detail = 0.0;
#ifdef SKY_FAR
// Far towers (skyline_far.gdshader): further than the view reaches, each is drawn nearer on the
// line from the view, as much smaller (where it stands and how big it looks are the same), between
// pull_near and pull_far for pull_from to pull_to metres off, the nearer in front. UV2: its
// footprint's middle.
uniform float pull_from = 2600.0;
uniform float pull_near = 3350.0;
uniform float pull_far = 3550.0;
uniform float pull_to = 12000.0;
#endif

// Where the point really is (before a far tower is pulled in), and how much its face looks up.
varying vec3 sky_world;
varying float sky_up;

float sky_hash(vec2 p) {
	vec3 p3 = fract(vec3(p.xyx) * 0.1031);
	p3 += dot(p3, p3.yzx + 33.33);
	return fract((p3.x + p3.y) * p3.z);
}

void vertex() {
	vec3 eye = INV_VIEW_MATRIX[3].xyz;
	vec3 w = (MODEL_MATRIX * vec4(VERTEX, 1.0)).xyz;
	sky_world = w;
	sky_up = normalize((MODEL_MATRIX * vec4(NORMAL, 0.0)).xyz).y;
	if (proxy) {
		vec3 c = (MODEL_MATRIX * vec4(UV2.x, COLOR.a * 128.0, UV2.y, 1.0)).xyz;
		if (detail <= 0.0 || distance(eye, c) < detail - 2.0) {
			// (Every corner at one point: nothing to draw.)
			VERTEX = vec3(0.0);
		} else {
			// (A building the shelling brought down: its proxy down with it, collapse.gdshaderinc.)
			VERTEX += collapse_shift(w, CUSTOM0.r) * mat3(MODEL_MATRIX);
		}
	}
#ifdef SKY_FAR
	vec3 c = (MODEL_MATRIX * vec4(UV2.x, 0.0, UV2.y, 1.0)).xyz;
	float d = length(c.xz - eye.xz);
	float r = mix(pull_near, pull_far, clamp((d - pull_from) / (pull_to - pull_from), 0.0, 1.0));
	if (d > r) {
		VERTEX = (inverse(MODEL_MATRIX) * vec4(eye + (w - eye) * (r / d), 1.0)).xyz;
	}
#endif
}

float sky_noise(vec2 p) {
	vec2 i = floor(p);
	vec2 f = fract(p);
	f = f * f * (3.0 - 2.0 * f);
	return mix(mix(sky_hash(i), sky_hash(i + vec2(1.0, 0.0)), f.x), mix(sky_hash(i + vec2(0.0, 1.0)), sky_hash(i + vec2(1.0, 1.0)), f.x), f.y);
}

// A roof seen from above (the plane, a high roof): the flat colour alone read as plain boxes (the
// owner, Dec 12: "the city from the plane realistic, not squares"). Painted on, nothing drawn: on a
// ROOF_CELL grid in the world, each cell by its hash holds a water tank (white, black, blue or
// cream, as CityMap.TANK_COLOURS; about 2.4 m across, a pair or a big one), an air-conditioning unit
// (about 1.8 by 1.2 m) or a dish, each with the shadow it casts
// to the sun's side; weather stains over the whole roof; each building its own shade. Finer than a
// pixel the things fade to the colour they average to (no shimmer from the air).
const float ROOF_CELL = 6.0;
vec3 sky_roof(vec3 col, vec2 p, float seed, float rim) {
	float fw = length(fwidth(p));
	vec3 c = col * (0.9 + 0.2 * sky_hash(vec2(seed, seed * 1.7)));
	// Stains and patching: a slow mottle and a finer grain.
	float stain = sky_noise(p * 0.14 + seed) * 0.65 + sky_noise(p * 0.6 - seed) * 0.35;
	c *= mix(0.86, 1.06, stain);
	vec2 g = p / ROOF_CELL;
	vec2 cell = floor(g);
	float h = sky_hash(cell + seed * 0.013);
	vec2 jit = vec2(sky_hash(cell + 3.1), sky_hash(cell + 7.7)) - 0.5;
	vec2 q = fract(g) - 0.5 - jit * 0.3;
	vec2 sh = q - vec2(0.07, 0.05);
	vec3 thing = c;
	float cover = 0.0;
	float shade = 0.0;
	float aa = clamp(fw / ROOF_CELL, 0.004, 0.2);
	if (h < 0.24) {
		// A tank on its stand.
		float k = floor(sky_hash(cell + 11.0) * 4.0);
		vec3 tc = k < 1.0 ? vec3(0.82, 0.82, 0.8) : (k < 2.0 ? vec3(0.03, 0.03, 0.035) : (k < 3.0 ? vec3(0.04, 0.13, 0.33) : vec3(0.7, 0.63, 0.47)));
		cover = 1.0 - smoothstep(0.2 - aa, 0.2 + aa, length(q));
		shade = 1.0 - smoothstep(0.21 - aa, 0.21 + aa, length(sh));
		thing = tc * (0.85 + 0.25 * smoothstep(0.18, 0.0, length(q + vec2(0.05, 0.05))));
	} else if (h < 0.38) {
		// An air-conditioning unit, grey.
		vec2 b = abs(q) - vec2(0.15, 0.1);
		float d = max(b.x, b.y);
		cover = 1.0 - smoothstep(-aa, aa, d);
		vec2 bs = abs(sh) - vec2(0.15, 0.1);
		shade = 1.0 - smoothstep(-aa, aa, max(bs.x, bs.y));
		thing = vec3(0.5, 0.5, 0.48) * (0.9 + 0.2 * step(0.0, q.y));
	} else if (h < 0.43) {
		// A satellite dish, small and pale.
		cover = 1.0 - smoothstep(0.08 - aa, 0.08 + aa, length(q));
		shade = 1.0 - smoothstep(0.08 - aa, 0.08 + aa, length(sh - vec2(0.03, 0.02)));
		thing = vec3(0.75);
	}
	// Nothing stands on the parapet or in the shade by it (UV.x: 0 at the roof's edge, 1 in).
	cover *= step(0.98, rim);
	shade *= step(0.98, rim);
	vec3 lit = mix(c * mix(1.0, 0.55, shade * (1.0 - cover)), thing, cover);
	// From high up, a pixel holds several cells: their average (a little darker, a little busier).
	float avg = 0.24 * 0.1 + 0.14 * 0.03 + 0.05 * 0.01;
	vec3 far = c * (1.0 - avg - 0.04);
	vec3 roof = mix(lit, far, smoothstep(1.5, 4.0, fw));
	// The parapet's top (the outer quarter of the rim) lighter, the shade inside it darker.
	float top = 1.0 - step(0.3, rim);
	float inner = mix(0.72, 1.0, smoothstep(0.3, 1.0, rim));
	return roof * mix(inner, 1.12, top);
}

// The wall's (or roof's) albedo, emission, roughness and specular at a point: colour `col`, `uv`
// its bays and floors, `fw` their change across a pixel, `up` how much it faces up.
void sky_wall(vec3 col, vec2 uv, vec2 fw, float up, out vec3 albedo, out vec3 emit, out float rough, out float spec) {
	vec2 f = fract(uv);
	float m = step(win.x, f.x) * step(f.x, win.y) * step(win.z, f.y) * step(f.y, win.w);
	// Finer than a pixel the rows shimmer: their share of the wall instead, as a texture's mipmaps.
	float blur = smoothstep(0.3, 0.9, max(fw.x, fw.y));
	float share = (win.y - win.x) * (win.w - win.z);
	float seed = dot(col, vec3(733.0, 397.0, 211.0));
	vec2 id = floor(uv) + vec2(seed, seed * 0.37);
	float lit = step(sky_hash(id), lit_share) * (0.55 + 0.45 * sky_hash(id + 17.0));
	m = mix(m, share, blur) * step(up, 0.5);
	lit = mix(lit, lit_share * 0.78, blur);
	// A roof painted with its tanks and units; a wall darker at its foot, where the street's shade
	// and dust are (floors counted from the ground: the lowest half floor).
	vec3 base = up > 0.5 ? sky_roof(col, sky_world.xz, seed, uv.x) : col * mix(0.78, 1.0, smoothstep(0.0, 0.7, uv.y));
	albedo = mix(base * mix(1.0, 0.75, wet), glass, m);
	rough = mix(mix(0.92, 0.45, wet * step(0.5, up)), 0.3, m);
	spec = mix(0.3, 0.6, m);
	emit = lamp * lamp_energy * night * lit * m;
}
