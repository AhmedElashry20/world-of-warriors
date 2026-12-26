shader_type sky;

// Same bindings as the clear city preset. Changing quality preserves its textures.
uniform sampler2D panorama : source_color, filter_linear, repeat_enable;
uniform sampler2D cloud_noise : hint_default_black, filter_linear_mipmap, repeat_enable;
uniform float energy = 1.0;
uniform float saturation = 1.0;
uniform float haze_amount = 0.25;
uniform vec3 haze_color : source_color = vec3(0.85, 0.8, 0.71);
uniform float cloud_amount = 0.42;
uniform float ground_haze = 1.0;
uniform float ground_energy = 1.0;
uniform float ground_grey = -0.2;
uniform float ground_scatter = 0.0;
uniform vec3 noon_direction;
uniform vec3 noon_tint : source_color = vec3(1.0);

float cloud_cover(vec2 uv) {
	float a = texture(cloud_noise, uv).r;
	float b = texture(cloud_noise, uv * 2.7 + vec2(0.31, 0.17)).r;
	return smoothstep(1.0 - cloud_amount, 1.3 - cloud_amount, mix(a, b, 0.35));
}

void sky() {
	vec3 sun = noon_direction;
	vec3 tint = noon_tint;
	if (LIGHT0_ENABLED) {
		sun = LIGHT0_DIRECTION;
		tint = LIGHT0_COLOR;
	}

	vec3 hdr = texture(panorama, SKY_COORDS).rgb;
#if CURRENT_RENDERER != RENDERER_COMPATIBILITY
	hdr = pow(max(hdr, vec3(0.0)), vec3(1.45));
#endif
	hdr *= energy;
	float luma = dot(hdr, vec3(0.2126, 0.7152, 0.0722));
	float height = max(EYEDIR.y, 0.0);
	// Wind-blown dust softens the horizon. Keep the HDR disc and the light around it.
	vec3 blue = mix(vec3(0.69, 0.88, 1.11), vec3(0.28, 0.5, 0.91), sqrt(height));
	vec3 clear = max(blue, mix(vec3(luma), hdr, saturation));
	float dust = (1.0 - smoothstep(0.0, 0.36, height)) * (0.6 + haze_amount);
	vec3 sky_color = mix(clear, haze_color * 1.12, dust);

	if (cloud_amount > 0.0 && height > 0.0) {
		vec2 uv = EYEDIR.xz * (0.22 / (height + 0.12));
		float cover = cloud_cover(uv) * smoothstep(0.045, 0.28, height);
		vec2 toward = sun.xz * (0.035 / max(length(sun.xz), 0.001));
		float shade = 1.0 - 0.28 * cloud_cover(uv + toward);
		float rim = pow(max(dot(EYEDIR, sun), 0.0), 8.0) * (1.0 - cover);
		vec3 lit = mix(vec3(1.0), tint, 0.35) * (2.25 * shade * shade + rim);
		sky_color = mix(sky_color, lit, 0.86 * cover);
	}

	sky_color = mix(sky_color, hdr, smoothstep(4.0, 12.0, luma));
	if (ground_haze > 0.0 && !AT_CUBEMAP_PASS) {
		float grey = dot(haze_color, vec3(0.2126, 0.7152, 0.0722));
		vec3 ground = mix(haze_color, vec3(grey), ground_grey) * ground_energy;
		if (LIGHT0_ENABLED) {
			ground += tint * LIGHT0_ENERGY * ground_scatter * pow(max(dot(EYEDIR, sun), 0.0), 8.0);
		}
		sky_color = mix(sky_color, ground, (1.0 - smoothstep(-0.01, 0.05, EYEDIR.y)) * ground_haze);
	}
	COLOR = sky_color;
}
