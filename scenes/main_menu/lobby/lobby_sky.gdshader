shader_type sky;
// The lobby's evening: the sun going down behind the fort, the sky deep blue overhead, burning
// low round the sun and cooling to violet away from it, with the sunset panorama's own clouds lit from under.
// The panorama alone was a pale lilac all over (Dec 25), a flat backdrop for a soldier.

uniform sampler2D panorama : source_color, filter_linear, repeat_enable;
uniform vec3 toward_sun = vec3(-0.3, 0.18, -0.93);
uniform vec3 overhead = vec3(0.035, 0.07, 0.15);
uniform vec3 middle = vec3(0.13, 0.115, 0.17);
uniform vec3 low_far = vec3(0.2, 0.125, 0.135);
uniform vec3 low_sun = vec3(0.6, 0.3, 0.15);

void sky() {
	float up = clamp(EYEDIR.y, 0.0, 1.0);
	float to_sun = max(dot(EYEDIR, normalize(toward_sun)), 0.0);
	float side = pow(max(dot(normalize(EYEDIR.xz + vec2(0.0001)), normalize(toward_sun.xz)), 0.0), 3.0);
	vec3 low = mix(low_far, low_sun, side);
	vec3 col = mix(low, middle, smoothstep(0.02, 0.2, up));
	col = mix(col, overhead, smoothstep(0.1, 0.42, up));
	// The clouds: where the panorama is brighter than its own blue, thin and lit from the sun's side.
	vec3 p = texture(panorama, SKY_COORDS).rgb;
	float cloud = smoothstep(0.3, 0.85, dot(p, vec3(0.45, 0.4, 0.15))) * smoothstep(0.02, 0.16, up);
	vec3 lit = mix(vec3(0.17, 0.115, 0.15), vec3(0.75, 0.33, 0.17), pow(to_sun, 4.0));
	col = mix(col, lit, cloud * 0.6);
	// The sun's glow, and its disc.
	col += vec3(0.5, 0.21, 0.075) * pow(to_sun, 16.0);
	col += vec3(1.5, 0.8, 0.35) * pow(to_sun, 220.0);
	col += vec3(14.0, 9.0, 4.5) * smoothstep(0.9993, 0.9997, to_sun);
	COLOR = col * smoothstep(-0.25, 0.0, EYEDIR.y);
}
