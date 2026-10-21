shader_type spatial;
// Desert ground: the Poly Haven gravelly sand set, sampled at two scales and rotations so the
// 2.5 m tile does not repeat visibly, with a large-scale tint so the ground is not uniform.
// Inside town_radius (when set) it blends to a packed-earth street set.

uniform sampler2D albedo_tex : source_color, filter_linear_mipmap_anisotropic, repeat_enable;
uniform sampler2D normal_tex : hint_normal, filter_linear_mipmap_anisotropic, repeat_enable;
uniform sampler2D rough_tex : hint_default_white, filter_linear_mipmap_anisotropic, repeat_enable;
uniform sampler2D town_albedo : source_color, filter_linear_mipmap_anisotropic, repeat_enable;
uniform sampler2D town_normal : hint_normal, filter_linear_mipmap_anisotropic, repeat_enable;
uniform float town_radius = 0.0;
uniform float tile = 2.5;
uniform vec3 tint_low : source_color = vec3(0.86, 0.8, 0.72);
uniform vec3 tint_high : source_color = vec3(1.06, 1.03, 0.98);

varying vec3 world_pos;

void vertex() {
	world_pos = (MODEL_MATRIX * vec4(VERTEX, 1.0)).xyz;
}

void fragment() {
	vec2 uv = UV;
	vec2 uv2 = mat2(vec2(0.8, 0.6), vec2(-0.6, 0.8)) * world_pos.xz / (tile * 3.7) + vec2(0.37, 0.11);
	vec3 a = texture(albedo_tex, uv).rgb;
	vec3 b = texture(albedo_tex, uv2).rgb;
	float macro = texture(albedo_tex, world_pos.xz / 61.0).g * 0.6 + texture(albedo_tex, world_pos.xz / 17.0).g * 0.4;
	vec3 col = mix(a, b, 0.35) * mix(tint_low, tint_high, smoothstep(0.3, 0.7, macro));
	vec3 nrm = texture(normal_tex, uv).rgb;
	float rough = mix(texture(rough_tex, uv).r, 1.0, 0.15);
	if (town_radius > 0.0) {
		// Square-ish town footprint with a ragged, noisy edge into the sand.
		float d = max(abs(world_pos.x), abs(world_pos.z));
		float edge = town_radius + (macro - 0.5) * 14.0;
		float t = 1.0 - smoothstep(edge - 6.0, edge + 2.0, d);
		vec2 tuv = world_pos.xz / 3.0;
		vec3 town = texture(town_albedo, tuv).rgb * 1.05;
		col = mix(col, mix(town, col, 0.25), t);
		nrm = mix(nrm, texture(town_normal, tuv).rgb, t);
		rough = mix(rough, 0.95, t);
	}
	ALBEDO = col;
	NORMAL_MAP = nrm;
	ROUGHNESS = rough;
}
