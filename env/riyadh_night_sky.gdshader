shader_type sky;
// The original panorama includes a ridge and very bright stars right at
// street level. Keep the stars overhead, behind cloud lit by the city.
uniform sampler2D panorama : source_color, filter_linear, repeat_enable;
uniform sampler2D clouds : filter_linear_mipmap, repeat_enable;
uniform vec3 moon_direction;
uniform vec3 horizon : source_color = vec3(0.285, 0.254, 0.415);
uniform vec3 zenith : source_color = vec3(0.018, 0.034, 0.105);
uniform vec3 ground : source_color = vec3(0.06, 0.07, 0.10);
// The sunset going out behind the night as it falls on a match (Nightfall): 1 the sunset's sky, 0 none.
uniform float dusk : hint_range(0.0, 1.0) = 0.0;
uniform float dusk_energy = 0.15;
uniform sampler2D dusk_panorama : source_color, filter_linear, repeat_enable;

void sky() {
	float h = max(0.0, EYEDIR.y);
	vec2 p = EYEDIR.xz * (0.19 / (0.14 + h));
	float n = texture(clouds, p).r * 0.72 + texture(clouds, p * 2.75).r * 0.28;
	float cover = smoothstep(0.31, 0.74, n);
	float band = 1.0 - smoothstep(0.0, 0.75, h);
	float city = 0.5 + 0.5 * dot(EYEDIR.xz, vec2(0.8, -0.6));
	vec3 air = mix(zenith, horizon, band * band);
	air += vec3(0.14, 0.051, 0.012) * (0.35 + city) * cover * band * band;
	air *= 1.0 - 0.31 * cover * smoothstep(0.05, 0.55, h);
	float stars = min(0.7, texture(panorama, SKY_COORDS).b);
	air += stars * smoothstep(0.32, 0.82, h) * (1.0 - cover) * 0.44;
	// Match the key light direction used by TimeOfDay. No changing radiance map.
	float r = length(EYEDIR - moon_direction);
	float disc = 1.0 - smoothstep(0.014, 0.017, r);
	air += vec3(0.72, 0.82, 1.0) * (disc + 0.18 / (1.0 + r * r * 89.0)) * (1.0 - cover * 0.76);
	COLOR = mix(ground, air, smoothstep(-0.025, 0.10, EYEDIR.y));
	if (dusk > 0.0) {
		// (Its last light keeps to the horizon.)
		// Bluer as it goes.
		vec3 last = texture(dusk_panorama, SKY_COORDS).rgb * dusk_energy * mix(vec3(0.62, 0.72, 1.35), vec3(1.0), dusk);
		COLOR = mix(COLOR, last, clamp(dusk * (1.5 - h) , 0.0, 1.0) * smoothstep(0.0, 0.25, dusk));
	}
}
