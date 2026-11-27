shader_type spatial;
// The haboob's front (HaboobView): a wall of dust hundreds of metres high, its top billowing in
// heaps, darker low down and in its folds, lit warm on the side the sun is on. Unshaded: dust
// glows with the light through it more than it takes shadow.
// Its own haze (the distance it is at) instead of the scene's fog: the thin desert fog washed it
// to a pale overcast sky, no wall to be seen.
render_mode unshaded, cull_disabled, depth_draw_never, blend_mix, fog_disabled;

uniform vec3 lit_color : source_color = vec3(0.74, 0.50, 0.29);
uniform vec3 dark_color : source_color = vec3(0.30, 0.18, 0.10);
uniform vec3 haze_color : source_color = vec3(0.80, 0.72, 0.60);
uniform float width = 4000.0;
uniform float height = 350.0;
uniform float time_s = 0.0;
uniform float fade = 1.0;

float hash(vec2 p) {
	return fract(sin(dot(p, vec2(127.1, 311.7))) * 43758.5453);
}

float noise(vec2 p) {
	vec2 i = floor(p);
	vec2 f = fract(p);
	vec2 u = f * f * (3.0 - 2.0 * f);
	return mix(mix(hash(i), hash(i + vec2(1.0, 0.0)), u.x), mix(hash(i + vec2(0.0, 1.0)), hash(i + vec2(1.0, 1.0)), u.x), u.y);
}

float fbm(vec2 p) {
	float v = 0.0;
	float a = 0.5;
	for (int i = 0; i < 5; i++) {
		v += a * noise(p);
		p = p * 2.03 + vec2(1.7, 9.2);
		a *= 0.5;
	}
	return v;
}

void fragment() {
	float along = UV.x * width;
	float up = (1.0 - UV.y) * height;
	// The top: heaps of dust rolling forward, a few hundred metres wide each.
	float heaps = fbm(vec2(along * 0.004, time_s * 0.03));
	float top = height * (0.45 + 0.55 * heaps);
	float body = fbm(vec2(along * 0.012, up * 0.012 - time_s * 0.08));
	float edge = 1.0 - smoothstep(top - 40.0 - 30.0 * body, top, up);
	// Its folds dark, the heaps' tops lit; the foot darkest, where the sand is thickest.
	float shade = clamp(body * 1.5 - 0.35 + up / height * 0.55, 0.0, 1.0);
	vec3 col = mix(dark_color, lit_color, shade);
	// The air between: a little of the desert's haze over it, more the further off.
	float dist = length(VERTEX);
	ALBEDO = mix(col, haze_color, clamp(dist / 2500.0, 0.0, 0.45));
	ALPHA = clamp(edge * (0.82 + 0.18 * body), 0.0, 1.0) * fade;
}
