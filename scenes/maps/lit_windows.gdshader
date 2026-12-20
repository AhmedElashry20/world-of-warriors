shader_type spatial;
// Windows with a light behind them: by day as the other window glass (vertex colour, a little
// glossy, as openings.gdshader: at 0.35/0.7 they mirrored the sky, the owner 2026-10-30); at
// night (`night` 1) a warm glow, dimmer towards the window's edges and brighter in a band where a
// curtain is drawn back, each window as bright as its vertex alpha (one in four lit, at different
// strengths: they read as rooms, not the flat cream panels they were).
uniform float night = 0.0;
uniform vec3 glow : source_color = vec3(1.0, 0.62, 0.3);
uniform float energy = 1.1;

void fragment() {
	ALBEDO = COLOR.rgb;
	ROUGHNESS = 0.5;
	SPECULAR = 0.22;
	vec2 c = UV - vec2(0.5);
	// Soft towards the frame, a curtain's fold down one side, a little brighter at the top.
	float edge = 1.0 - smoothstep(0.25, 0.5, max(abs(c.x), abs(c.y)));
	float curtain = 0.55 + 0.45 * smoothstep(0.1, 0.35, abs(c.x + 0.18));
	float top = mix(0.8, 1.05, 1.0 - UV.y);
	EMISSION = glow * energy * night * COLOR.a * (0.35 + 0.65 * edge) * curtain * top;
}
