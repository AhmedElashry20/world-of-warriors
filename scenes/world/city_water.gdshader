shader_type spatial;
render_mode depth_draw_always;
// A city's rivers, lakes and sea (CityMap._water): scenes/world/water.gdshader's two layers of ripples,
// and the water's depth: clear and pale at the bank (the ground shows through, a line of foam on it),
// darkening to deep water by `shore_reach` metres out. `shore_tex` holds each place's distance to the
// bank (R8, 0..1 of `shore_reach` metres) over the rectangle `shore_rect` (x, z of its corner, then its
// size); with no rectangle (size 0) the water is deep everywhere. World-space, so any flat mesh works.
// Works on the Compatibility renderer.

uniform vec3 deep : source_color = vec3(0.03, 0.12, 0.15);
uniform vec3 shallow : source_color = vec3(0.17, 0.33, 0.32);
uniform vec3 bank : source_color = vec3(0.2, 0.36, 0.33);
uniform sampler2D ripples : filter_linear_mipmap, repeat_enable;
uniform sampler2D shore_tex : filter_linear, repeat_disable;
uniform vec4 shore_rect = vec4(0.0);
uniform float shore_reach = 24.0;
uniform vec2 wind = vec2(1.0, 0.3);
uniform float ripple_scale = 0.22;
uniform float ripple_strength = 0.45;
uniform float lift = 0.0;
// Raised deep water (CityMap._water): `rise` metres over `base_y` in the deep part, a smooth ramp
// `ramp` metres wide from the bank and down to a bridge's street (the depth map's R and G). The mesh is cut
// fine along the bank, so each vertex's height is set here from the map (vertex colour white: the sea's
// far strips, black, keep their own). 0 = flat.
uniform float base_y = 0.04;
uniform float rise = 0.0;
uniform float ramp = 6.0;
// The sky in the water at a low angle (a style's own river: BaghdadiStyle.tigris), its sun glint's
// roughness and the specular at a grazing view; the defaults are every other city's water as it was.
uniform vec3 sky_tint : source_color = vec3(0.6, 0.68, 0.75);
uniform float sky_mirror = 0.0;
uniform float gloss = 0.35;
uniform float spec_grazing = 0.12;

varying vec3 world_pos;

void vertex() {
	world_pos = (MODEL_MATRIX * vec4(VERTEX, 1.0)).xyz;
	if (rise > 0.0 && COLOR.r > 0.5) {
		float h = 1.0;
		vec2 at = (world_pos.xz - shore_rect.xy) / shore_rect.zw;
		if (shore_rect.z > 0.0 && at.x >= 0.0 && at.y >= 0.0 && at.x <= 1.0 && at.y <= 1.0) {
			vec2 sd = textureLod(shore_tex, at, 0.0).rg * shore_reach;
			h = smoothstep(0.0, ramp, min(sd.r, sd.g));
		}
		float target_y = base_y + rise * h;
		VERTEX.y += target_y - world_pos.y;
		world_pos.y = target_y;
	}
	// (Lifted with distance, as water.gdshader: 4 cm over the ground is lost to it from afar.)
	float far = length((VIEW_MATRIX * vec4(world_pos, 1.0)).xyz);
	VERTEX.y += far * lift;
}

void fragment() {
	vec2 drift = wind * 0.012;
	vec2 uv = world_pos.xz * ripple_scale;
	vec3 n1 = texture(ripples, uv + TIME * drift).rgb;
	vec3 n2 = texture(ripples, uv * 2.3 - TIME * drift.yx * 1.7).rgb;
	vec2 slope = (n1.xy + n2.xy - 1.0) * ripple_strength * (0.6 + 0.4 * clamp(length(wind) / 10.0, 0.0, 1.0));
	vec3 up = normalize(vec3(slope.x, 1.0, slope.y));
	NORMAL = normalize((VIEW_MATRIX * vec4(up, 0.0)).xyz);
	float facing = clamp(dot(NORMAL, VIEW), 0.0, 1.0);
	float fresnel = pow(1.0 - facing, 4.0);

	// How far from the bank (metres): far where there is no rectangle.
	float d = shore_reach;
	// (Past the rectangle the water is deep, as the vertex shader has it: the map's edge, clamped,
	// was drawn on out to the horizon, straight lines of foam and a pale patch across Dubai's creek.)
	vec2 at = (world_pos.xz - shore_rect.xy) / max(shore_rect.zw, vec2(0.001));
	if (shore_rect.z > 0.0 && at.x >= 0.0 && at.y >= 0.0 && at.x <= 1.0 && at.y <= 1.0) {
		vec2 sd = texture(shore_tex, at).rg * shore_reach;
		d = sd.r;
	}
	float depth = smoothstep(0.3, shore_reach * 0.4, d);
	vec3 body = mix(bank, deep, depth);
	vec3 col = mix(body, shallow, fresnel * 0.6 * depth);
	col = mix(col, sky_tint, clamp(fresnel * sky_mirror, 0.0, 1.0) * depth);
	// Foam where the ripples lap the bank.
	float lap = 0.55 + 0.9 * (n1.x - 0.5) + 0.25 * sin(TIME * 0.8 + world_pos.x * 0.6 + world_pos.z * 0.4);
	float foam = (1.0 - smoothstep(0.0, 0.7, d - lap * 0.5)) * 0.8;
	col = mix(col, vec3(0.85, 0.88, 0.85), foam);
	ALBEDO = col;
	// Clear at the bank (the ground shows through), opaque a few metres out; foam is opaque.
	ALPHA = clamp(max(mix(0.45, 1.0, smoothstep(0.0, 3.5, d)), foam), 0.0, 1.0);
	ROUGHNESS = gloss;
	METALLIC = 0.0;
	SPECULAR = 0.05 + spec_grazing * fresnel;
	EMISSION = col * mix(0.35, 0.55, depth);
}
