shader_type sky;
// The preset's sky panorama, made hazier the way a dusty city's is: its colour drawn towards grey
// (`saturation`), and towards the haze colour low down, fading up to `haze_top` (the owner: the
// panorama's deep blue down to the horizon did not look like Riyadh's pale sky). Bright parts (the
// sun) keep their light. Same lookup as PanoramaSkyMaterial, so the sun stays where it was measured.

uniform sampler2D panorama : source_color, filter_linear, repeat_enable;
uniform float energy = 1.0;
uniform float saturation : hint_range(0.0, 1.0) = 0.6;
uniform vec3 haze_color : source_color = vec3(0.85, 0.8, 0.72);
uniform float haze_amount : hint_range(0.0, 1.0) = 0.6;
// Height on the sky (0 the horizon, 1 straight up) where the haze has faded out.
uniform float haze_top = 0.45;
// How much brighter the greyed sky and the haze are than the panorama's own blue.
uniform float lift = 1.6;
// Clouds over the panorama (the cities' noon sky was one flat blue: the owner, Nov 27, "the game is
// weak"): a tiling noise laid on a flat cloud deck, `cloud_amount` of the sky covered (0: none),
// lit from the sun's side, darker underneath, a bright rim towards the sun, thinning into the haze
// low down. No TIME in it: the sky's light is worked out once.
uniform sampler2D cloud_noise : hint_default_black, filter_linear_mipmap, repeat_enable;
uniform float cloud_amount : hint_range(0.0, 1.0) = 0.0;
uniform float cloud_scale = 0.22;

void sky() {
	vec3 c = texture(panorama, SKY_COORDS).rgb * energy;
	float lum = dot(c, vec3(0.2126, 0.7152, 0.0722));
	// Dust scatters light: the greyer the sky, the brighter (a pale sky, not a dark grey one).
	vec3 grey = mix(vec3(lum) * lift, c, saturation);
	float up = clamp(EYEDIR.y, 0.0, 1.0);
	if (cloud_amount > 0.0 && EYEDIR.y > 0.0) {
		vec2 uv = EYEDIR.xz / (EYEDIR.y + 0.12) * cloud_scale;
		float n = texture(cloud_noise, uv).r * 0.65 + texture(cloud_noise, uv * 2.7 + vec2(0.31, 0.17)).r * 0.35;
		float cover = 1.0 - cloud_amount;
		float d = smoothstep(cover, cover + 0.3, n) * smoothstep(0.03, 0.25, EYEDIR.y);
		// The same deck a little towards the sun: thick there, this side is in its shade.
		vec2 toward = normalize(LIGHT0_DIRECTION.xz + vec2(0.0001)) * 0.035;
		float n2 = texture(cloud_noise, uv + toward).r * 0.65 + texture(cloud_noise, (uv + toward) * 2.7 + vec2(0.31, 0.17)).r * 0.35;
		float shade = mix(1.0, 0.72, smoothstep(cover, cover + 0.3, n2));
		float rim = pow(max(dot(EYEDIR, LIGHT0_DIRECTION), 0.0), 8.0) * (1.0 - d) * 1.5;
		vec3 sunlit = mix(vec3(1.0), LIGHT0_COLOR, 0.35);
		// White cloud a good deal brighter than the sky behind it, as on a dusty noon.
		vec3 cloud = sunlit * max(lum, 0.15) * lift * (1.9 * shade + rim);
		grey = mix(grey, cloud, d * 0.92);
	}
	float low = 1.0 - smoothstep(0.0, haze_top, up);
	// The haze takes the sky's own brightness, so it does not light a dim sky up.
	vec3 haze = haze_color * max(lum, 0.05) * lift / max(dot(haze_color, vec3(0.2126, 0.7152, 0.0722)), 0.01);
	// The sun's disc and glow (far brighter than the sky) stay as they are.
	float bright = smoothstep(4.0, 12.0, lum);
	COLOR = mix(mix(grey, haze, low * haze_amount), c, bright);
}
