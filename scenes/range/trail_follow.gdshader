shader_type spatial;
// The prints the tracker follows (TrailPlay): gold laid in them, over their own dark (trail.gdshader).
render_mode blend_add, unshaded, depth_draw_never, cull_disabled, shadows_disabled, fog_disabled;
const bool ONLY_FOLLOWED = true;
#include "res://scenes/range/trail.gdshaderinc"

void fragment() {
	float h = height(UV, 0.0);
	// Thin where the sole's bars stood, brightest along its edge.
	float gold = smoothstep(0.06, 0.4, -h) * 0.5 + smoothstep(0.02, 0.1, -h) * smoothstep(0.26, 0.1, -h) * 0.7 + smoothstep(0.02, 0.14, h) * 0.45;
	ALBEDO = vec3(1.0, 0.6, 0.16) * gold * follow * mark.w * edge(UV) * (0.72 + 0.28 * sin(TIME * 3.0 + at.x + at.z));
}
