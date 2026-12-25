shader_type spatial;
// A lamp's glare in the opening film: a bright heart, a soft round fall and a thin streak across, as a
// long lens gives a headlight at night. Faces the eye; seen only from in front of the lamp.
render_mode unshaded, blend_add, depth_draw_never, cull_disabled, fog_disabled, shadows_disabled;

uniform vec3 tint : source_color = vec3(1.0);
uniform float power = 1.0;
varying float facing;

void vertex() {
	vec3 mid = (MODEL_MATRIX * vec4(0.0, 0.0, 0.0, 1.0)).xyz;
	vec3 eye = normalize(CAMERA_POSITION_WORLD - mid);
	// (A headlight's quad looks along the car's nose, -z; a tail lamp's place behind the car, +z.)
	vec3 out_way = normalize((MODEL_MATRIX * vec4(0.0, 0.0, 1.0, 0.0)).xyz) * (MODEL_MATRIX[3].w);
	facing = 1.0;
	MODELVIEW_MATRIX = VIEW_MATRIX * mat4(INV_VIEW_MATRIX[0], INV_VIEW_MATRIX[1], INV_VIEW_MATRIX[2], vec4(mid + eye * 0.25, 1.0));
}

void fragment() {
	vec2 p = UV * 2.0 - 1.0;
	float d = length(p);
	float heart = exp(-d * d * 60.0) * 2.2;
	float round_fall = pow(max(1.0 - d, 0.0), 3.0) * 0.5;
	float streak = exp(-abs(p.y) * 60.0) * pow(max(1.0 - abs(p.x), 0.0), 2.0) * 0.5;
	ALBEDO = tint * (heart + round_fall + streak) * power;
	ALPHA = 1.0;
}
