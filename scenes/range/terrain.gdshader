shader_type spatial;
// Desert ground: the Poly Haven gravelly sand set, sampled at two scales and rotations so the
// 2.5 m tile does not repeat visibly, with a large-scale tint so the ground is not uniform.

uniform sampler2D albedo_tex : source_color, filter_linear_mipmap_anisotropic, repeat_enable;
uniform sampler2D normal_tex : hint_normal, filter_linear_mipmap_anisotropic, repeat_enable;
uniform sampler2D rough_tex : hint_default_white, filter_linear_mipmap_anisotropic, repeat_enable;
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
	ALBEDO = mix(a, b, 0.35) * mix(tint_low, tint_high, smoothstep(0.3, 0.7, macro));
	NORMAL_MAP = texture(normal_tex, uv).rgb;
	ROUGHNESS = mix(texture(rough_tex, uv).r, 1.0, 0.15);
}
