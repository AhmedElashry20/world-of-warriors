// The city round the district (CityMap._skyline: its blocks and tall buildings) and the district's
// own buildings drawn simply past the view's detail distance (CityMap._proxies). Included by
// skyline.gdshader (in the scene's fog, as the district's own buildings are) and skyline_tall.gdshader
// (the tall buildings, in a haze that thins with height).
//
// Walls: rows of windows, UV.x one bay and UV.y one floor (counted from the ground); roofs (their
// normal up) plain. A window takes win.x to win.y of a bay across and win.z to win.w of a floor up.
// At night a share (lit_share) of them is lit, each window its own (by the wall's colour and its
// place), as bright as a room's lamp.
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
	albedo = mix(col * mix(1.0, 0.75, wet), glass, m);
	rough = mix(mix(0.92, 0.45, wet * step(0.5, up)), 0.3, m);
	spec = mix(0.3, 0.6, m);
	emit = lamp * lamp_energy * night * lit * m;
}
