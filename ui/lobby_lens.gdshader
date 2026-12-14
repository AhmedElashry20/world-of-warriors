shader_type canvas_item;
// The lobby's lens (the owner, Dec 14: the lobby "بدائي"; the phone shooters' lobbies show their
// soldier sharp against a soft background). gl_compatibility has no depth of field, so this fakes
// one on the stage's picture: what stands above the horizon (the fort, the sky) and the far edges
// go soft, the soldier stays sharp inside an oval round him, and the corners darken a little.
// One pass on the 3D picture; nothing is read twice where the mask is clear.

// The oval kept sharp: its middle (x, y) and half its size (x, y), in the picture's 0..1.
uniform vec4 keep = vec4(0.55, 0.62, 0.08, 0.32);
// Where the ground meets the fort, 0..1 down the picture: above it goes soft.
uniform float horizon = 0.6;
// How far the soft part reaches, in pixels of the picture.
uniform float blur_px = 3.2;
// 0: no lens (the wardrobe's close look, a line-up); 1: the lobby's.
uniform float strength = 1.0;
// How much the corners darken.
uniform float vignette = 0.3;

const vec2 TAPS[12] = vec2[](
	vec2(1.0, 0.0), vec2(0.5, 0.866), vec2(-0.5, 0.866), vec2(-1.0, 0.0), vec2(-0.5, -0.866), vec2(0.5, -0.866),
	vec2(1.732, 1.0), vec2(0.0, 2.0), vec2(-1.732, 1.0), vec2(-1.732, -1.0), vec2(0.0, -2.0), vec2(1.732, -1.0));

float lens_mask(vec2 uv) {
	vec2 d = (uv - keep.xy) / max(keep.zw, vec2(0.001));
	float inside = 1.0 - smoothstep(0.8, 1.25, length(d));
	float far = smoothstep(horizon + 0.05, horizon - 0.16, uv.y);
	float edge = smoothstep(0.32, 0.5, abs(uv.x - 0.5)) * 0.55;
	return clamp(max(far, edge) * (1.0 - inside), 0.0, 1.0) * strength;
}

void fragment() {
	vec4 col = texture(TEXTURE, UV);
	float m = lens_mask(UV);
	if (m > 0.02) {
		vec2 px = TEXTURE_PIXEL_SIZE * blur_px * m;
		vec4 acc = col * 0.16;
		float w = 0.16;
		for (int i = 0; i < 12; i++) {
			float k = i < 6 ? 0.08 : 0.06;
			acc += texture(TEXTURE, UV + TAPS[i] * px) * k;
			w += k;
		}
		col = acc / w;
	}
	vec2 c = (UV - vec2(0.5)) * vec2(1.25, 1.0);
	col.rgb *= 1.0 - vignette * smoothstep(0.38, 0.85, length(c)) * strength;
	COLOR = vec4(col.rgb, 1.0);
}
