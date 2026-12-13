shader_type spatial;
// The white water behind an abra crossing the creek (gulf_abra_crossing.gd): the wake's shape in
// UV.x (the two arms of the V brightest, the churn behind the stern, fading back; not in the
// vertex colour, which a multimesh's own colour stands in for on the phone's renderer), broken
// up by a little moving noise; INSTANCE_CUSTOM.r is how fast the boat is going (0 at the station,
// 1 at full pace), so a waiting abra leaves none. Unshaded, one draw for all.
render_mode unshaded, blend_mix, cull_disabled, depth_draw_never, shadows_disabled, fog_disabled;

uniform vec3 foam_colour : source_color = vec3(0.93, 0.95, 0.94);
// Lifted with the distance as the open water under it is (CityMap._water's `lift`, 0.0015 m a
// metre): without it the water rises over the foam a few tens of metres off.
uniform float lift = 0.0015;
// The creek's deep water is a few large triangles, each vertex lifted by its own distance, so
// between them the surface can stand a little over the foam; for the depth test only, the foam
// is brought this far towards the eye (m, and a share of the distance), never moved on screen.
uniform float depth_pull = 0.9;
uniform float depth_pull_far = 0.006;

varying float pace;
varying vec2 world;

float hash(vec2 p) {
	return fract(sin(dot(p, vec2(127.1, 311.7))) * 43758.5453);
}

float noise(vec2 p) {
	vec2 i = floor(p);
	vec2 f = fract(p);
	f = f * f * (3.0 - 2.0 * f);
	return mix(mix(hash(i), hash(i + vec2(1.0, 0.0)), f.x), mix(hash(i + vec2(0.0, 1.0)), hash(i + vec2(1.0, 1.0)), f.x), f.y);
}

void vertex() {
	pace = INSTANCE_CUSTOM.r;
	vec4 at = MODEL_MATRIX * vec4(VERTEX, 1.0);
	world = at.xz;
	VERTEX.y += length((VIEW_MATRIX * at).xyz) * lift / max(length(MODEL_MATRIX[1].xyz), 0.001);
}

void fragment() {
	float n = noise(world * 1.7 + vec2(TIME * 0.6, TIME * -0.4)) * 0.6 + noise(world * 4.3 - vec2(TIME * 0.9, 0.0)) * 0.4;
	float a = UV.x * pace * smoothstep(0.3, 0.8, n * 0.8 + UV.x * 0.55);
	ALBEDO = foam_colour;
	float d = length(VERTEX);
	vec3 nearer = VERTEX * max(1.0 - (depth_pull + d * depth_pull_far) / max(d, 0.001), 0.05);
	vec4 clip = PROJECTION_MATRIX * vec4(nearer, 1.0);
#if CURRENT_RENDERER == RENDERER_COMPATIBILITY
	DEPTH = clip.z / clip.w * 0.5 + 0.5;
#else
	DEPTH = clip.z / clip.w;
#endif
	ALPHA = clamp(a, 0.0, 0.85);
}
