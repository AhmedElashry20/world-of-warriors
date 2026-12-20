shader_type spatial;
// Windows, shutters, frames, doors and wall wood drawn on the facades (vertex colours, no
// texture). They were one glossy material (roughness 0.35, specular 0.7), so the wooden shutters
// and frames in the sun mirrored the bright sky and every window read as a pale pane you could see
// into (the owner 2026-10-30: "the house is like a mirror, you see inside"). Now only the glass
// (the near-black window colour, or the blue-grey of modern towers) is a little glossy, and dimmer;
// wood and paint are matte.

void fragment() {
	vec3 c = COLOR.rgb;
	float hi = max(c.r, max(c.g, c.b));
	// Glass: Color(0.09, 0.08, 0.07) in the old towns, Color(0.18, 0.24, 0.28) on modern towers.
	float glass = (hi < 0.1 || (c.b > c.r + 0.06 && hi < 0.32)) ? 1.0 : 0.0;
	ALBEDO = c;
	ROUGHNESS = mix(0.82, 0.5, glass);
	SPECULAR = mix(0.2, 0.22, glass);
	METALLIC = 0.0;
}
