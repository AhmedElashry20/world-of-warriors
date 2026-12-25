shader_type spatial;
#include "res://scenes/maps/vcol.gdshaderinc"
#include "res://scenes/maps/collapse.gdshaderinc"
#include "res://scenes/maps/night_light.gdshaderinc"
varying flat float current;
// Windows with a light behind them: by day as the other window glass (vertex colour, glossy); at
// night (`night` 1) a warm glow, dimmer towards the window's edges and brighter in a band where a
// curtain is drawn back, each window as bright as its vertex alpha (one in four lit, at different
// strengths: they read as rooms, not the flat cream panels they were).
uniform float night = 0.0;
uniform vec3 glow : source_color = vec3(1.0, 0.62, 0.3);
uniform float energy = 1.1;

void vertex() {
	current = night_current((MODEL_MATRIX * vec4(VERTEX, 1.0)).xz);
	VERTEX += collapse_shift((MODEL_MATRIX * vec4(VERTEX, 1.0)).xyz, CUSTOM0.r) * mat3(MODEL_MATRIX);
}

void fragment() {
	ALBEDO = vcol(COLOR.rgb);
	ROUGHNESS = 0.35;
	SPECULAR = 0.7;
	vec2 c = UV - vec2(0.5);
	// Soft towards the frame, a curtain's fold down one side, a little brighter at the top.
	float edge = 1.0 - smoothstep(0.25, 0.5, max(abs(c.x), abs(c.y)));
	float curtain = 0.55 + 0.45 * smoothstep(0.1, 0.35, abs(c.x + 0.18));
	float top = mix(0.8, 1.05, 1.0 - UV.y);
	EMISSION = glow * energy * night * current * COLOR.a * (0.35 + 0.65 * edge) * curtain * top;
}
