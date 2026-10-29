shader_type spatial;
// The ground and the streets: a Poly Haven set laid flat in world space, its repeat broken up (the
// owner: the paving's repeat showed). The set is sampled twice, the second time turned and at
// another scale, and a slow noise chooses between them. A second, slower noise darkens and warms
// broad patches. Sand drifts over the paving in patches and along its joints. Dark stains are
// scattered (oil on the asphalt, damp on the paving). Flat faces only (the ground and the streets
// are), so the normal map is turned into world space with a fixed frame and needs no tangents.

uniform sampler2D albedo_tex : source_color, filter_linear_mipmap_anisotropic, repeat_enable;
uniform sampler2D normal_tex : hint_normal, filter_linear_mipmap_anisotropic, repeat_enable;
uniform sampler2D rough_tex : hint_default_white, filter_linear_mipmap_anisotropic, repeat_enable;
uniform sampler2D sand_tex : source_color, filter_linear_mipmap_anisotropic, repeat_enable;
// A seamless soft noise (MapKit.wear_noise): which of the two samples, and where sand and stains lie.
uniform sampler2D noise_tex : hint_default_black, filter_linear, repeat_enable;
uniform vec4 tint : source_color = vec4(1.0);
// Metres per texture repeat.
uniform float metres = 2.0;
// How much sand lies on it (0 on sand itself), and how dark and how many the stains are.
uniform float sand_amount = 0.0;
uniform float stain_amount = 0.0;
uniform vec3 stain_color : source_color = vec3(0.32, 0.29, 0.26);

varying vec3 world_pos;

void vertex() {
	world_pos = (MODEL_MATRIX * vec4(VERTEX, 1.0)).xyz;
}

void fragment() {
	vec2 p = world_pos.xz;
	vec2 uv1 = p / metres;
	// The second sample: turned 37 degrees, 1.37 times larger, shifted.
	const float ca = 0.7986;
	const float sa = 0.6018;
	vec2 uv2 = mat2(vec2(ca, sa), vec2(-sa, ca)) * (p / (metres * 1.37)) + vec2(0.31, 0.77);
	// Which: patches some 12 m across, with a soft edge between them.
	float pick = smoothstep(0.4, 0.6, texture(noise_tex, p / 23.0).r);
	vec3 col = mix(texture(albedo_tex, uv1).rgb, texture(albedo_tex, uv2).rgb, pick);
	vec2 nxy = mix(texture(normal_tex, uv1).rg, texture(normal_tex, uv2).rg, pick);
	float rough = mix(texture(rough_tex, uv1).r, texture(rough_tex, uv2).r, pick);
	col *= tint.rgb;

	// Broad patches a little darker or warmer (sun-bleached here, trodden there).
	float broad = texture(noise_tex, p / 61.0 + vec2(0.5, 0.2)).r;
	col *= mix(0.88, 1.08, broad);
	col = mix(col, col * vec3(1.05, 1.0, 0.92), smoothstep(0.55, 0.8, broad) * 0.6);

	// Sand: in patches, and first in the low parts of the surface (its joints and hollows, which the
	// set's own brightness gives: darker texels are lower).
	float lum = dot(col, vec3(0.299, 0.587, 0.114)) / max(dot(tint.rgb, vec3(0.299, 0.587, 0.114)), 0.01);
	float drift = texture(noise_tex, p / 17.0 + vec2(0.13, 0.61)).r;
	float sand = smoothstep(0.45, 0.75, drift + (0.5 - lum) * 0.6) * sand_amount;
	col = mix(col, texture(sand_tex, p / 2.5).rgb, sand);

	// Stains: small dark blots where a finer noise peaks.
	float blot = texture(noise_tex, p / 5.3 + vec2(0.71, 0.29)).r;
	float stain = smoothstep(0.66, 0.74, blot) * stain_amount;
	col = mix(col, col * stain_color * 1.6, stain);

	vec3 nt;
	nt.xy = nxy * 2.0 - 1.0;
	nt.xy *= 1.0 - sand * 0.7;
	nt.z = sqrt(max(1.0 - dot(nt.xy, nt.xy), 0.0));
	// World frame of a face looking up: u along +x, the OpenGL map's green against +z.
	vec3 n = normalize(vec3(1.0, 0.0, 0.0) * nt.x + vec3(0.0, 0.0, -1.0) * nt.y + vec3(0.0, 1.0, 0.0) * nt.z);
	NORMAL = normalize((VIEW_MATRIX * vec4(n, 0.0)).xyz);
	ALBEDO = col;
	ROUGHNESS = clamp(mix(rough, 1.0, sand) - stain * 0.25, 0.0, 1.0);
}
