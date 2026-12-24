shader_type spatial;
render_mode unshaded, blend_add, depth_draw_never, cull_disabled, shadows_disabled, fog_disabled;
// A fire's flame on one upright card that always faces the eye: a noise climbing and tearing the
// top, white-yellow in the heart, orange, then red at the tips. Two reads of one texture.
uniform sampler2D noise_tex : filter_linear_mipmap, repeat_enable;
uniform float seed = 0.0;
uniform float power = 1.2;

void vertex() {
	vec3 across = normalize(cross(vec3(0.0, 1.0, 0.0), INV_VIEW_MATRIX[2].xyz));
	vec3 size = vec3(length(MODEL_MATRIX[0].xyz), length(MODEL_MATRIX[1].xyz), 1.0);
	vec3 at = MODEL_MATRIX[3].xyz + across * VERTEX.x * size.x + vec3(0.0, 1.0, 0.0) * VERTEX.y * size.y;
	POSITION = PROJECTION_MATRIX * VIEW_MATRIX * vec4(at, 1.0);
}

void fragment() {
	vec2 uv = vec2(UV.x, 1.0 - UV.y);  // (y 0 at the foot)
	float t = TIME + seed;
	float n = texture(noise_tex, vec2(uv.x * 0.45 + seed, uv.y * 0.34 - t * 0.62)).r;
	float n2 = texture(noise_tex, vec2(uv.x * 0.9 - seed, uv.y * 0.7 - t * 1.05)).r;
	float x = (uv.x - 0.5) * 2.0 + (n - 0.5) * 1.1 * uv.y;
	float body = 1.0 - smoothstep(0.0, mix(0.78, 0.1, pow(uv.y, 0.7)), abs(x));
	float h = body * smoothstep(0.0, 0.08, uv.y) - uv.y * 0.55 + (n * 0.6 + n2 * 0.4 - 0.5) * 1.35 * (0.25 + uv.y);
	float f = smoothstep(0.02, 0.6, h);
	vec3 c = mix(vec3(0.75, 0.1, 0.015), vec3(1.0, 0.42, 0.08), smoothstep(0.1, 0.5, f));
	c = mix(c, vec3(1.0, 0.85, 0.5), smoothstep(0.55, 1.0, f));
	ALBEDO = c * f * power * (1.0 - smoothstep(0.8, 1.0, uv.y));
}
