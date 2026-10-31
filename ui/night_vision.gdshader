shader_type canvas_item;
// Night-vision goggles' picture (NightVision.look): the scene's light lifted by `gain`, shown in a
// white-phosphor tint (blue-green, as modern tubes), grain that grows with the gain, washed out
// towards white in daylight, the tube's round field darkening to its edge. Drawn over the 3D
// view, under the HUD.

uniform sampler2D screen : hint_screen_texture, filter_linear;
uniform float gain = 10.0;
uniform float grain = 0.5;
uniform float wash = 0.0;
uniform vec3 phosphor : source_color = vec3(0.66, 0.93, 0.9);

float hash(vec2 p) {
	return fract(sin(dot(p, vec2(12.9898, 78.233))) * 43758.5453);
}

void fragment() {
	vec3 c = texture(screen, SCREEN_UV).rgb;
	float l = dot(c, vec3(0.299, 0.587, 0.114)) * gain;
	l = l / (1.0 + l * 0.55);                        // the tube's soft ceiling: lights bloom, never clip hard
	l = mix(l, 0.95, wash * 0.7);                    // too much light: the picture whitens
	vec2 px = floor(SCREEN_UV / SCREEN_PIXEL_SIZE * 0.5);
	float n = hash(px + floor(TIME * 30.0) * vec2(17.0, 31.0));
	l = clamp(l + (n - 0.5) * grain * 0.45, 0.0, 1.0);
	vec2 p = SCREEN_UV - 0.5;
	p.x *= SCREEN_PIXEL_SIZE.y / SCREEN_PIXEL_SIZE.x;
	float field = 1.0 - 0.7 * smoothstep(0.5, 1.05, length(p));  // (the whole screen, the corners darker: a narrow tube hid too much of a shooter)
	COLOR = vec4(phosphor * l * field, 1.0);
}
