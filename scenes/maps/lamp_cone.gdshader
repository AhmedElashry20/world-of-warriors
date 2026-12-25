shader_type spatial;
render_mode unshaded, blend_add, cull_back, depth_draw_never, shadows_disabled, fog_disabled;
// The light standing in the dust under a street lamp (NightLight.halo_mesh): brightest by the lamp, gone before
// the ground, soft at its sides, with the dust drifting through it.

uniform sampler2D noise_tex : repeat_enable, filter_linear_mipmap;
uniform vec3 light : source_color = vec3(1.0, 0.66, 0.36);
uniform float strength = 0.85;

varying vec3 at;

void vertex() {
	at = (MODEL_MATRIX * vec4(VERTEX, 1.0)).xyz;
}

void fragment() {
	float side = clamp(dot(normalize(NORMAL), VIEW), 0.0, 1.0);
	float down = 1.0 - UV.y;
	float a = pow(side, 2.6) * (0.55 * smoothstep(0.0, 0.75, down) + 0.45 * down * down);
	float dust = texture(noise_tex, vec2(at.x + at.z * 0.7, at.y * 0.8) * 0.085 + vec2(TIME * 0.011, -TIME * 0.006)).r;
	a *= 0.55 + 0.9 * dust;
	// (Nothing in the face of who walks into it, nor far off, where the glare is all there is.)
	a *= smoothstep(2.0, 15.0, -VERTEX.z) * (1.0 - smoothstep(55.0, 95.0, -VERTEX.z));
	ALBEDO = light * a * strength;
}
