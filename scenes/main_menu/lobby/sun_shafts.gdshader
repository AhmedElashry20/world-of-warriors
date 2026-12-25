shader_type spatial;
render_mode unshaded, blend_add, depth_draw_never, cull_disabled, shadows_disabled, fog_disabled;
// The low sun coming over the wall through the yard's dust: a few long cards, brightest where they leave the
// wall, dust drifting through them.
uniform sampler2D noise_tex : filter_linear_mipmap, repeat_enable;
uniform vec3 light : source_color = vec3(1.0, 0.6, 0.3);
uniform float power = 0.2;
uniform float seed = 0.0;

void fragment() {
	float edge = smoothstep(0.0, 0.45, UV.x) * smoothstep(1.0, 0.55, UV.x);
	float along = smoothstep(0.0, 0.45, UV.y) * smoothstep(1.0, 0.5, UV.y);
	float dust = 0.55 + 0.9 * texture(noise_tex, vec2(UV.x * 0.5 + TIME * 0.012 + seed, UV.y * 0.8 - TIME * 0.006)).r;
	ALBEDO = light * edge * along * dust * power;
}
