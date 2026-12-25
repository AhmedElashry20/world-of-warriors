shader_type spatial;
// (What lies under it darkened, not a colour laid over: the same print is right in the sun, in the shade
// and by night, and costs no light. Black at so much opacity, as env/ssao.gdshader's: multiplied under
// gl_compatibility, the picture's own exposure and film curve were taken of the "no change" too, and since the
// low tiers' room (Grade.give_room) each print was a black sheet.)
render_mode blend_mix, unshaded, depth_draw_never, cull_disabled, shadows_disabled, fog_disabled;
const bool ONLY_FOLLOWED = false;
#include "res://scenes/range/trail.gdshaderinc"

void fragment() {
	float soft = mark.x * 2.6;
	vec2 by = toward * vec2(1.0 / 128.0, 1.0 / 256.0) * (1.6 + soft * 1.4);
	float h = height(UV, soft);
	float slope = height(UV + by, soft) - height(UV - by, soft);
	// (Falling away from the sun it is dark; pressed in, it is in its own shade.)
	float dark = clamp(slope * 1.7 - h * 1.15, 0.0, 0.82) * mark.w * pow(1.0 - mark.x, 0.7) * edge(UV);
	ALBEDO = vec3(0.0);
	ALPHA = dark;
}
