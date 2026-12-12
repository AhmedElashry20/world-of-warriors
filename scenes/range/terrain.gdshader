shader_type spatial;
// Desert ground: the Poly Haven gravelly sand set, sampled at two scales and rotations so the
// 2.5 m tile does not repeat visibly, with a large-scale tint so the ground is not uniform.
// Inside town_radius (when set) it blends to a packed-earth street set. Steep ground that is
// also high (the hills round the edge, not the dunes) shows dry rock instead of sand.

uniform sampler2D albedo_tex : source_color, filter_linear_mipmap_anisotropic, repeat_enable;
uniform sampler2D normal_tex : hint_normal, filter_linear_mipmap_anisotropic, repeat_enable;
uniform sampler2D rough_tex : hint_default_white, filter_linear_mipmap_anisotropic, repeat_enable;
uniform sampler2D town_albedo : source_color, filter_linear_mipmap_anisotropic, repeat_enable;
uniform sampler2D town_normal : hint_normal, filter_linear_mipmap_anisotropic, repeat_enable;
uniform float town_radius = 0.0;
// The town set's average brightness (linear), round which its contrast is raised.
uniform float town_mean = 0.2;
uniform sampler2D rock_albedo : source_color, filter_linear_mipmap_anisotropic, repeat_enable;
uniform sampler2D rock_normal : hint_normal, filter_linear_mipmap_anisotropic, repeat_enable;
uniform bool use_rock = false;
// Rock shows above this height (metres) where the ground is steeper than slope_start.
uniform float rock_height = 2.5;
uniform float slope_start = 0.99;
uniform float tile = 2.5;
uniform vec3 tint_low : source_color = vec3(0.86, 0.8, 0.72);
uniform vec3 tint_high : source_color = vec3(1.06, 1.03, 0.98);

varying vec3 world_pos;
varying vec3 world_normal;

void vertex() {
	world_pos = (MODEL_MATRIX * vec4(VERTEX, 1.0)).xyz;
	world_normal = normalize((MODEL_MATRIX * vec4(NORMAL, 0.0)).xyz);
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
		// A second, larger and turned sampling over it, so the 3 m tile does not repeat to the eye
		// down a street, and the large-scale noise lightening and darkening it in patches.
		vec2 tuv2 = mat2(vec2(0.6, -0.8), vec2(0.8, 0.6)) * world_pos.xz / 7.3 + vec2(0.21, 0.53);
		vec3 town = mix(texture(town_albedo, tuv).rgb, texture(town_albedo, tuv2).rgb, 0.35);
		// Its grit and cracks drawn a third stronger (from eye height, at a grazing angle, the
		// filtered texture went flat), and patches lighter and darker over the street.
		float lum = dot(town, vec3(0.3, 0.59, 0.11));
		town = max(mix(vec3(lum), town, 1.1) + (town - vec3(town_mean)) * 0.35, vec3(0.0)) * (0.9 + 0.22 * macro) * vec3(0.86, 0.82, 0.76);
		col = mix(col, mix(town, col, 0.12), t);
		nrm = mix(nrm, mix(texture(town_normal, tuv).rgb, texture(town_normal, tuv2).rgb, 0.4), t);
		rough = mix(rough, 0.95, t);
	}
	if (use_rock) {
		float steep = smoothstep(slope_start, slope_start - 0.08, world_normal.y);
		float high = smoothstep(rock_height, rock_height + 3.0, world_pos.y);
		float r = clamp(steep * high * 2.4 * (0.4 + macro), 0.0, 1.0);
		vec2 ruv = world_pos.xz / 4.0 + vec2(0.0, world_pos.y / 4.0);
		// A little darker and warmer than the sand, so the ridges read from afar.
		col = mix(col, texture(rock_albedo, ruv).rgb * vec3(0.78, 0.68, 0.58), r);
		nrm = mix(nrm, texture(rock_normal, ruv).rgb, r);
		rough = mix(rough, 0.9, r);
	}
	ALBEDO = col;
	NORMAL_MAP = nrm;
	ROUGHNESS = rough;
}
