shader_type spatial;
render_mode specular_disabled;

// One rock scan. Vertex colour carries shade, grain, steel and dust coverage respectively.
uniform sampler2D rock : source_color, filter_linear_mipmap, repeat_enable;
uniform vec4 plaster : source_color;

varying vec2 stone_uv;
varying vec2 floor_pos;
varying vec3 face_tint;

void vertex() {
	// The pile is modelled in map coordinates. Keep the stone fixed to it as the walls fall.
	vec3 n = abs(NORMAL);
	vec2 plane = n.y >= max(n.x, n.z) ? VERTEX.xz : (n.x > n.z ? VERTEX.zy : VERTEX.xy);
	stone_uv = plane * 0.47;
	floor_pos = VERTEX.xz;
	vec3 dust = OUTPUT_IS_SRGB ? vec3(0.39, 0.36, 0.32) : vec3(0.126, 0.107, 0.084);
	vec3 steel = OUTPUT_IS_SRGB ? vec3(0.21, 0.125, 0.076) : vec3(0.036, 0.014, 0.007);
	vec3 mineral = mix(dust, plaster.rgb, 0.55 - 0.34 * COLOR.g);
	face_tint = mix(mineral, steel, COLOR.b) * COLOR.r;
}

void fragment() {
	vec3 grit = texture(rock, stone_uv).rgb;
	float lightness = dot(grit, vec3(0.3, 0.58, 0.12)) / (OUTPUT_IS_SRGB ? 0.35 : 0.12);
	// Fine grains fixed to the street thin out at the toe without a transparent pass.
	if (COLOR.a < 0.999) {
		vec3 cell = fract(floor(floor_pos.xyx * 70.0) * vec3(0.1031, 0.11369, 0.13787));
		cell += dot(cell, cell.yzx + 19.19);
		float grain = fract((cell.x + cell.y) * cell.z);
		if (grain > smoothstep(0.0, 1.0, COLOR.a + 0.21 * (lightness - 1.0))) {
			discard;
		}
	}
	ALBEDO = face_tint * mix(1.0, clamp(lightness, 0.38, 1.62), COLOR.g);
	ROUGHNESS = 0.95;
}
