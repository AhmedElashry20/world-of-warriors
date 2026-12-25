shader_type spatial;
// Smoke, dust, fire and bits (RangeFx.burst_material): a sheet turned to the eye and turned about
// by its particle, sized and coloured by it, showing one of its picture's `frames` x `frames`.
//
// What an engine material cannot do: a puff does not go like a ghost, whole and paler, but is eaten
// from its thin, shaded parts to its thick, lit ones as its particle's alpha runs out (`eaten`).
render_mode unshaded, blend_mix, depth_draw_never, cull_disabled, shadows_disabled, skip_vertex_transform;

uniform sampler2D sheet : source_color, filter_linear_mipmap;
uniform int frames = 2;
// The pictures are darker than white by their shade: made up here.
uniform float gain = 1.0;
// 0: thins evenly; 1: eaten away.
uniform float eaten : hint_range(0.0, 1.0) = 0.0;
// Clear at x metres from the eye, whole from y (a sheet one can stand in).
uniform vec2 near = vec2(-1.0, 0.0);

// The ground's height (world y): the sheet thins into it over half a metre.
uniform float ground = -10000.0;

varying flat vec3 tint;
varying float above;

vec3 linear(vec3 c) {
	return mix(pow((c + 0.055) / 1.055, vec3(2.4)), c / 12.92, lessThan(c, vec3(0.04045)));
}

void vertex() {
	float s = length(MODEL_MATRIX[0].xyz);
	float c = cos(INSTANCE_CUSTOM.x);
	float n = sin(INSTANCE_CUSTOM.x);
	vec2 at = vec2(VERTEX.x * c - VERTEX.y * n, VERTEX.x * n + VERTEX.y * c) * s;
	VERTEX = (VIEW_MATRIX * vec4(MODEL_MATRIX[3].xyz, 1.0)).xyz + vec3(at, 0.0);
	above = ((INV_VIEW_MATRIX * vec4(VERTEX, 1.0)).y - ground) / 0.5;
	NORMAL = vec3(0.0, 0.0, 1.0);
	int count = frames * frames;
	int frame = clamp(int(INSTANCE_CUSTOM.z * float(count)), 0, count - 1);
	UV = (UV + vec2(float(frame % frames), float(frame / frames))) / float(frames);
	// (As the engine's own materials do: this renderer lights in the colours as they are given.)
	tint = (OUTPUT_IS_SRGB ? COLOR.rgb : linear(COLOR.rgb)) * gain;
	if (near.y > 0.0) {
		COLOR.a *= clamp((length(VERTEX) - near.x) / (near.y - near.x), 0.0, 1.0);
	}
	// A sheet that shows nothing (not born yet, or thinned out before its end) fills nothing.
	if (COLOR.a <= 0.004) {
		VERTEX = vec3(0.0);
	}
}

void fragment() {
	vec4 t = texture(sheet, UV);
	ALBEDO = t.rgb * tint;
	float thick = t.a * (0.25 + 0.75 * t.r);
	float left = smoothstep(1.0 - COLOR.a * 1.75, 1.75 - COLOR.a * 1.75, thick);
	ALPHA = t.a * mix(COLOR.a, left * min(COLOR.a * 2.5, 1.0), eaten) * clamp(above, 0.0, 1.0);
}
