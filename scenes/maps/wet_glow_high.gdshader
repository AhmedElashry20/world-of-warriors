shader_type spatial;
// A street lamp's light on the wet street at night (CityMap.set_wet): the long bright streak a light
// makes on wet asphalt, as the city games draw it. The reflection of a lamp `head_h` up, seen from
// the eye, lies on the ground between the lamp's foot and the eye, at the point where the line to
// its mirror image meets the ground: d * head_h / (head_h + eye height) from the foot. The streak
// runs from the foot past that point towards the eye, brightest there, wider the longer it is (a
// rough wet surface smears a light along the view). Added light, no shadows; it fades with distance
// as the night's haze would, and is as strong as `strength` (how wet times night).
render_mode unshaded, blend_add, depth_draw_never, cull_disabled, shadows_disabled, fog_disabled;
#include "res://scenes/maps/night_light.gdshaderinc"

uniform float strength = 0.0;
uniform float head_h = 5.72;
uniform vec3 glow : source_color = vec3(1.0, 0.72, 0.4);
uniform float energy = 0.55;
uniform float fade_from = 35.0;
uniform float fade_to = 95.0;

varying vec2 asphalt;
varying float peak;
varying float far;

void vertex() {
	vec3 foot = (MODEL_MATRIX * vec4(0.0, 0.0, 0.0, 1.0)).xyz;
	vec3 eye = INV_VIEW_MATRIX[3].xyz;
	vec2 to = eye.xz - foot.xz;
	float d = max(length(to), 0.01);
	vec2 dir = to / d;
	vec2 side = vec2(-dir.y, dir.x);
	float e = max(eye.y - foot.y, 0.3);
	float reach = d * head_h / (head_h + e);
	float len = clamp(reach * 1.2, 1.5, 45.0);
	peak = reach / len;
	// (The quad lies flat: x across, z along, both -0.5 .. 0.5.)
	float along = (VERTEX.z + 0.5) * len;
	float across = VERTEX.x * mix(0.9, 2.4, clamp(len / 25.0, 0.0, 1.0));
	vec2 p = foot.xz + dir * along + side * across;
	asphalt = p;
	far = (1.0 - smoothstep(fade_from, fade_to, d)) * night_lamp(foot.xz);
	VERTEX = (inverse(MODEL_MATRIX) * vec4(p.x, foot.y + 0.035, p.y, 1.0)).xyz;
}

void fragment() {
	// (UV.y runs 0 .. 1 along the quad from its -z edge, the foot, to its +z edge, the eye's side.)
	float t = UV.y;
	// The pattern is anchored to the pavement, not to the camera-facing quad.
	float delta = (t - peak) / 0.32;
	float along = exp(-delta * delta) * smoothstep(0.0, 0.08, t);
	vec2 grid = asphalt * vec2(2.6, 5.0);
	vec2 phase = fract(grid);
	phase = phase * phase * (3.0 - 2.0 * phase);
	vec2 cell = floor(grid);
	vec4 n = fract((cell.x + cell.y * 37.0 + vec4(0.0, 1.0, 37.0, 38.0)) * 0.618034);
	n = fract(n * (n + 17.1));
	float patchiness = mix(mix(n.x,n.y,phase.x),mix(n.z,n.w,phase.x),phase.y);
	float detail = 1.0 - smoothstep(0.25, 1.6, length(fwidth(grid)));
	float edge = clamp(1.0 - abs(UV.x * 2.0 - 1.0), 0.0, 1.0);
	float across = pow(edge, 1.6);
	float damp = mix(1.0, 0.50 + patchiness, detail);
	ALBEDO = glow * energy * strength * along * across * far * damp;
}
