shader_type spatial;
// Rivers, creeks and pools (the Nile, Dubai's creek, Damascus's Barada). It was one flat teal
// colour, "not real" (the owner 2026-10-30). Now: two sets of small waves drifting different ways
// (two noise normal maps, made in code by MapKit.water), the sky reflected strongly at grazing
// angles and little straight down (Fresnel), a deep colour looking down and a lighter, greener
// one where the water is seen across, and a sun glint. Works under gl_compatibility (no screen or
// depth texture).
render_mode cull_disabled;

uniform sampler2D wave_a : hint_normal, filter_linear_mipmap, repeat_enable;
uniform sampler2D wave_b : hint_normal, filter_linear_mipmap, repeat_enable;
uniform vec3 deep : source_color = vec3(0.05, 0.13, 0.15);
uniform vec3 shallow : source_color = vec3(0.17, 0.3, 0.27);
// Metres per repeat of each wave set, their drift (m/s) and how strongly they bend the surface.
uniform float scale_a = 9.0;
uniform float scale_b = 3.5;
uniform vec2 drift_a = vec2(0.06, 0.025);
uniform vec2 drift_b = vec2(-0.035, 0.05);
uniform float wave_strength = 0.55;

varying vec3 world_pos;

void vertex() {
	world_pos = (MODEL_MATRIX * vec4(VERTEX, 1.0)).xyz;
}

void fragment() {
	vec2 p = world_pos.xz;
	vec3 na = texture(wave_a, p / scale_a + TIME * drift_a / scale_a).rgb;
	vec3 nb = texture(wave_b, p / scale_b + TIME * drift_b / scale_b).rgb;
	NORMAL_MAP = normalize(mix(na, nb, 0.5));
	NORMAL_MAP_DEPTH = wave_strength;
	// Looking straight down: the deep colour; across the water: lighter, and the sky.
	float facing = clamp(dot(NORMAL, VIEW), 0.0, 1.0);
	float fresnel = pow(1.0 - facing, 4.0);
	ALBEDO = mix(deep, shallow, 1.0 - facing);
	METALLIC = 0.0;
	SPECULAR = mix(0.35, 1.0, fresnel);
	ROUGHNESS = 0.035;
}
