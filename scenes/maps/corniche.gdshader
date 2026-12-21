shader_type spatial;
render_mode blend_mix, depth_draw_opaque, cull_disabled, diffuse_burley, specular_schlick_ggx;
// The Gulf corniches (GulfCorniche.dress): the lawn, the promenade's pavers, the kerb and the
// promenade's things, vertex-coloured (sRGB) as the plain material was, both sides. The ground
// strips (flat, under 0.15 m) face straight up and are broken up by a real texture's light and
// dark: the pavers' joints on the promenade, the dirt's grain under the lawn's green, so neither
// reads as one flat colour (the QA look review on Low, Dec 21: the promenade a washed-out white with
// salmon palm shadows, the lawn a flat bright green in big light and dark triangles).

uniform sampler2D pavers : source_color, filter_linear_mipmap_anisotropic, repeat_enable;
uniform sampler2D grain : source_color, filter_linear_mipmap_anisotropic, repeat_enable;
// Each texture's mean luminance, as sampled: sRGB in the compatibility renderer, linear in the others
// (so the pattern varies round the vertex colour and leaves it no lighter or darker on the whole).
uniform vec2 pavers_mean = vec2(0.472, 0.191);
uniform vec2 grain_mean = vec2(0.331, 0.091);
uniform float pavers_scale = 0.45;
uniform float grain_scale = 0.35;
uniform float roughness : hint_range(0.0, 1.0) = 0.85;

varying vec3 world;
varying float ground;

void vertex() {
	world = (MODEL_MATRIX * vec4(VERTEX, 1.0)).xyz;
	ground = (world.y < 0.15 && abs(NORMAL.y) > 0.9) ? 1.0 : 0.0;
	// (A strip's top faces up whichever way round its corners were laid.)
	if (abs(NORMAL.y) > 0.9) {
		NORMAL = vec3(0.0, 1.0, 0.0);
	}
	if (!OUTPUT_IS_SRGB) {
		COLOR.rgb = mix(pow((COLOR.rgb + vec3(0.055)) * (1.0 / (1.0 + 0.055)), vec3(2.4)), COLOR.rgb * (1.0 / 12.92), lessThan(COLOR.rgb, vec3(0.04045)));
	}
}

void fragment() {
	vec3 col = COLOR.rgb;
	if (ground > 0.5) {
		// (Green over red: the lawn; else the pavers.)
		bool lawn = col.g > col.r * 1.15;
		vec3 t = lawn ? texture(grain, world.xz * grain_scale).rgb : texture(pavers, world.xz * pavers_scale).rgb;
		vec2 m = lawn ? grain_mean : pavers_mean;
		float l = dot(t, vec3(0.2126, 0.7152, 0.0722)) / (OUTPUT_IS_SRGB ? m.x : m.y);
		col *= clamp(l, 0.4, 1.6);
	}
	ALBEDO = col;
	METALLIC = 0.0;
	SPECULAR = 0.5;
	ROUGHNESS = roughness;
}
