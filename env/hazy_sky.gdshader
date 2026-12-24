shader_type sky;
// The preset's sky panorama, made hazier the way a dusty city's is: its colour drawn towards grey
// (`saturation`), and towards the haze colour low down, fading up to `haze_top` (the owner: the
// panorama's deep blue down to the horizon did not look like Riyadh's pale sky). Bright parts (the
// sun) keep their light. Same lookup as PanoramaSkyMaterial, so the sun stays where it was measured.

uniform sampler2D panorama : source_color, filter_linear, repeat_enable;
uniform float energy = 1.0;
// Forward+ only: how much deeper the panorama is drawn there (see sky()).
uniform float sky_gamma = 1.45;
uniform float saturation : hint_range(0.0, 1.0) = 0.6;
uniform vec3 haze_color : source_color = vec3(0.85, 0.8, 0.72);
uniform float haze_amount : hint_range(0.0, 1.0) = 0.6;
// Height on the sky (0 the horizon, 1 straight up) where the haze has faded out.
uniform float haze_top = 0.45;
// How much brighter the greyed sky and the haze are than the panorama's own blue.
uniform float lift = 1.6;
// A clear desert day's own blue under the panorama's (0: the panorama alone): away from the sun the
// noon panorama, drawn deep by the compatibility renderer and the grade, came out navy (sRGB
// 51,71,107 at 40 degrees up, over a street in full sun), a night's sky over a day's town. The
// sky is never darker than this gradient, pale low down and deeper overhead.
uniform float day_blue : hint_range(0.0, 1.0) = 0.0;
uniform vec3 day_low = vec3(0.62, 0.86, 1.18);
uniform vec3 day_high = vec3(0.2, 0.4, 0.85);
// Clouds over the panorama (the cities' noon sky was one flat blue: the owner, Nov 27, "the game is
// weak"): a tiling noise laid on a flat cloud deck, `cloud_amount` of the sky covered (0: none),
// lit from the sun's side, darker underneath, a bright rim towards the sun, thinning into the haze
// low down. No TIME in it: the sky's light is worked out once.
uniform sampler2D cloud_noise : hint_default_black, filter_linear_mipmap, repeat_enable;
uniform float cloud_amount : hint_range(0.0, 1.0) = 0.0;
uniform float cloud_scale = 0.22;
// Land on the panorama's horizon (the noon desert's mountains): far off, it is seen through miles
// of dusty air, so its darkest parts are drawn towards the haze at the sky's low brightness (the
// mountains stood as black cut-outs behind the town, 2026-12-12). 0: the land as it is.
uniform float land_haze : hint_range(0.0, 1.0) = 0.0;
// The sky under the horizon as the far ground is seen through the scene's fog: the fog's own colour
// (`haze_color`, its energy `ground_energy`) with the sun's glow through it (`ground_scatter`, the
// environment's fog_sun_scatter), up to `ground_band` over the horizon. From the plane the flat
// ground's square edge stood out against the darker panorama under the horizon (every city's
// plane_high view, 2026-12-13). Only in the view, not in the sky's light (AT_CUBEMAP_PASS): the
// light from below stays the panorama's. 0: the panorama as it is.
uniform float ground_haze : hint_range(0.0, 1.0) = 0.0;
uniform float ground_energy = 1.0;
// How far the fog's colour is drawn to its own grey there: the fogged ground takes some of the sky's
// colour too (aerial perspective). With ground_energy matched by eye on the plane's view (the ground
// at the haze's edge 217,209,196 sRGB on the compatibility renderer, the phones').
uniform float ground_grey : hint_range(-1.0, 1.0) = 0.0;
uniform float ground_scatter = 0.0;
uniform float ground_band = 0.05;

void sky() {
	vec3 c = texture(panorama, SKY_COORDS).rgb;
#if CURRENT_RENDERER != RENDERER_COMPATIBILITY
	// The skies were tuned on the compatibility renderer, which draws the panorama a good deal deeper
	// (sRGB 66,103,178 overhead at noon against 124,165,209 on Forward+, 2026-12-12): matched here.
	c = pow(c, vec3(sky_gamma));
#endif
	c *= energy;
	float lum = dot(c, vec3(0.2126, 0.7152, 0.0722));
	// Dust scatters light: the greyer the sky, the brighter (a pale sky, not a dark grey one).
	vec3 grey = mix(vec3(lum) * lift, c, saturation);
	float up = clamp(EYEDIR.y, 0.0, 1.0);
#if CURRENT_RENDERER == RENDERER_COMPATIBILITY
	if (day_blue > 0.0) {
		vec3 day = mix(day_low, day_high, sqrt(up));
		grey = mix(grey, max(grey, day), day_blue);
		lum = max(lum, dot(day, vec3(0.2126, 0.7152, 0.0722)) / lift * day_blue);
	}
#endif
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
#if CURRENT_RENDERER == RENDERER_COMPATIBILITY
		// (Over the day's own blue: white in the sun, a pale grey underneath.)
		cloud = mix(cloud, sunlit * (2.6 * shade * shade + rim), day_blue);
#endif
		grey = mix(grey, cloud, d * 0.92);
	}
	float low = 1.0 - smoothstep(0.0, haze_top, up);
	// The haze takes the sky's own brightness, so it does not light a dim sky up.
	vec3 haze = haze_color * max(lum, 0.05) * lift / max(dot(haze_color, vec3(0.2126, 0.7152, 0.0722)), 0.01);
	// The sun's disc and glow (far brighter than the sky) stay as they are.
	float bright = smoothstep(4.0, 12.0, lum);
	vec3 col = mix(mix(grey, haze, low * haze_amount), c, bright);
	if (land_haze > 0.0) {
		// Land is darker than the sky above it; only the band just over (and under) the horizon.
		float dark = 1.0 - smoothstep(0.08 * energy, 0.3 * energy, lum);
		float band = 1.0 - smoothstep(0.02, 0.2, up);
		vec3 far = haze_color * 0.42 * energy * lift;
		col = mix(col, far, dark * band * land_haze);
	}
	if (ground_haze > 0.0 && !AT_CUBEMAP_PASS) {
		float under = 1.0 - smoothstep(-0.01, ground_band, EYEDIR.y);
		vec3 ground = mix(haze_color, vec3(dot(haze_color, vec3(0.2126, 0.7152, 0.0722))), ground_grey) * ground_energy;
		if (LIGHT0_ENABLED) {
			ground += LIGHT0_COLOR * LIGHT0_ENERGY * ground_scatter * pow(max(dot(EYEDIR, LIGHT0_DIRECTION), 0.0), 8.0);
		}
		col = mix(col, ground, under * ground_haze);
	}
	COLOR = col;
}
