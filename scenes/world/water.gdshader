shader_type spatial;
// Still or slow water (the oasis pond, city canals and pools): two layers of small ripples that
// drift with the wind, deep water where you look straight down and the sky's light at a glancing
// angle (Fresnel). World-space, so any flat mesh works and tiles never show. Works on the
// Compatibility renderer.

uniform vec3 deep : source_color = vec3(0.05, 0.17, 0.19);
uniform vec3 shallow : source_color = vec3(0.17, 0.33, 0.32);
uniform sampler2D ripples : filter_linear_mipmap, repeat_enable;
uniform vec2 wind = vec2(1.0, 0.3);
uniform float ripple_scale = 0.22;
uniform float ripple_strength = 0.45;
uniform float lift = 0.0;

varying vec3 world_pos;

void vertex() {
	world_pos = (MODEL_MATRIX * vec4(VERTEX, 1.0)).xyz;
	// Lifted a little more the further off it is seen from (`lift` metres a metre of distance):
	// lying 4 cm over the ground, a city's water lost to the ground in the depth buffer from any
	// way off on a phone (Tripoli's sea and lake were sand from the air). 0 leaves it where it is.
	float far = length((VIEW_MATRIX * vec4(world_pos, 1.0)).xyz);
	VERTEX.y += far * lift;
}

void fragment() {
	vec2 drift = wind * 0.012;
	vec2 uv = world_pos.xz * ripple_scale;
	vec3 n1 = texture(ripples, uv + TIME * drift).rgb;
	vec3 n2 = texture(ripples, uv * 2.3 - TIME * drift.yx * 1.7).rgb;
	// (built in world space, so the mesh needs no tangents: city water is triangulated polygons)
	vec2 slope = (n1.xy + n2.xy - 1.0) * ripple_strength * (0.6 + 0.4 * clamp(length(wind) / 10.0, 0.0, 1.0));
	vec3 up = normalize(vec3(slope.x, 1.0, slope.y));
	NORMAL = normalize((VIEW_MATRIX * vec4(up, 0.0)).xyz);
	float facing = clamp(dot(NORMAL, VIEW), 0.0, 1.0);
	float fresnel = pow(1.0 - facing, 4.0);
	ALBEDO = mix(deep, shallow, fresnel * 0.6);
	ROUGHNESS = 0.35;
	METALLIC = 0.0;
	SPECULAR = 0.05 + 0.12 * fresnel;  // (a desert sky is pale: full mirror reads as ice)
	// Its own colour whatever lights it: on the owner's phone neither Tripoli's sea nor Baghdad's
	// river could be told from the ground (Nov 16).
	EMISSION = ALBEDO * 0.55;
}
