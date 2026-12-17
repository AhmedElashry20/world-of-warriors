shader_type spatial;
render_mode unshaded, blend_mix, depth_draw_never, cull_disabled, shadows_disabled, fog_disabled;
uniform sampler2D letters : filter_linear, repeat_disable;
uniform int layer;
varying vec3 world;

void vertex() {
	world = (MODEL_MATRIX * vec4(VERTEX,1.0)).xyz;
}

void fragment() {
	float fade = 1.0 - smoothstep(45.0, 85.0, length(VERTEX));
	vec2 p = abs(UV * 2.0 - 1.0);
	float edge = max(p.x,p.y);
	if (layer == 0) {
		if (!FRONT_FACING) discard;
		vec2 at = vec2(UV.x, UV.y * 0.25 + UV2.y);
		float ink = texture(letters,at).a;
		float halo = texture(letters,at+vec2(0.004,0.0)).a + texture(letters,at-vec2(0.004,0.0)).a;
		float stripe = 1.0 - smoothstep(0.015,0.044,abs(edge-0.91));
		ALBEDO = vec3(0.025,0.035,0.058) + COLOR.rgb*(0.08 + 0.8*stripe + 0.17*halo + 1.45*ink);
		ALPHA = fade;
	} else if (layer == 1) {
		ALBEDO = vec3(1.0,0.58,0.23);
		ALPHA = 0.41 * fade * (1.0-smoothstep(0.15,1.0,length(p)));
	} else {
		vec2 cell = floor(world.xz*vec2(15.0,27.0));
		float noise = fract(52.982 * fract(dot(cell,vec2(0.06711,0.005837))));
		float streak = 1.0-smoothstep(0.0,1.0,p.x+noise*0.18);
		ALBEDO = COLOR.rgb;
		ALPHA = fade * streak * (0.13+0.34*noise) * (1.0-smoothstep(0.25,1.0,p.y));
	}
}
