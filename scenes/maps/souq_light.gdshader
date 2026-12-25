shader_type spatial;
render_mode unshaded, blend_add, depth_draw_never, cull_disabled, shadows_disabled, fog_disabled;
// The sun through the holes in a covered souq's roof (SouqLight): thin beams in the dust, the spot each throws
// on the ground, and the holes themselves, points of sky in the dark iron. One mesh for a stretch of souq.
// COLOR: what it is (0 a beam, 0.5 a hole, 1 a spot), its own number, how bright, how wide (m).
uniform sampler2D noise_tex : filter_linear_mipmap, repeat_enable;
uniform vec3 light : source_color = vec3(1.0, 0.94, 0.84);
uniform vec3 down = vec3(0.0, -1.0, 0.0);
uniform float beam_power = 0.26;
uniform float spot_power = 1.1;
uniform float hole_power = 2.2;
varying flat vec3 what;
varying float near;
varying vec3 at;

void vertex() {
	what = COLOR.rgb;
	vec3 p = (MODEL_MATRIX * vec4(VERTEX, 1.0)).xyz;
	vec3 to_eye = CAMERA_POSITION_WORLD - p;
	near = 1.0;
	if (what.x < 0.25) {
		// A beam: a strip along the light, turned about it to the eye, opening a little on its way.
		vec3 side = cross(down, to_eye);
		// (How far the eye is from the beam's own line: one it stands in is not drawn over all it sees.)
		near = smoothstep(0.15, 1.3, length(side));
		p += normalize(side + vec3(0.0001, 0.0, 0.0)) * (UV.x - 0.5) * COLOR.a * (1.7 + UV.y * 1.9);
	} else if (what.x < 0.75) {
		// A hole, never under a pixel or so of the view (it would flicker).
		float wide = max(COLOR.a, length(to_eye) * 0.0035);
		vec3 right = normalize(cross(vec3(0.0, 1.0, 0.0), to_eye));
		vec3 up = normalize(cross(to_eye, right));
		p += (right * (UV.x - 0.5) + up * (UV.y - 0.5)) * wide;
		near = COLOR.a / wide;
	}
	at = p;
	VERTEX = (inverse(MODEL_MATRIX) * vec4(p, 1.0)).xyz;
}

void fragment() {
	float v;
	if (what.x < 0.25) {
		float across = 1.0 - abs(UV.x - 0.5) * 2.0;
		float along = smoothstep(0.0, 0.03, UV.y) * mix(1.0, 0.55, UV.y);
		float dust = texture(noise_tex, vec2(at.x + at.z, at.y) * 0.16 + vec2(TIME * 0.013 + what.y * 7.0, TIME * 0.007)).r;
		v = across * across * (3.0 - 2.0 * across) * along * (0.35 + 1.3 * dust) * near * beam_power;
	} else {
		float r = length(UV - 0.5) * 2.0;
		v = what.x < 0.75 ? smoothstep(1.0, 0.35, r) * hole_power * near : smoothstep(1.0, 0.25, r) * spot_power;
	}
	ALBEDO = light * v * what.z;
}
