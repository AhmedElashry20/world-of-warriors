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

void sky() {
	vec3 c = texture(panorama, SKY_COORDS).rgb * energy;
	float lum = dot(c, vec3(0.2126, 0.7152, 0.0722));
	// Dust scatters light: the greyer the sky, the brighter (a pale sky, not a dark grey one).
	vec3 grey = mix(vec3(lum) * lift, c, saturation);
	float up = clamp(EYEDIR.y, 0.0, 1.0);
	float low = 1.0 - smoothstep(0.0, haze_top, up);
	// The haze takes the sky's own brightness, so it does not light a dim sky up.
	vec3 haze = haze_color * max(lum, 0.05) * lift / max(dot(haze_color, vec3(0.2126, 0.7152, 0.0722)), 0.01);
	// The sun's disc and glow (far brighter than the sky) stay as they are.
	float bright = smoothstep(4.0, 12.0, lum);
	COLOR = mix(mix(grey, haze, low * haze_amount), c, bright);
}
