shader_type spatial;
// The cities' neon by night (Neon): glass tubes and the light about them, added to what stands
// behind. Three kinds in one surface, told by UV.x:
//   0..1     a sign of the sheet (red the tube, green its light);
//   -1..-2   a straight tube along the quad, UV.y across it;
//   -10 on   bulbs on a string, one a unit of -UV.x - 10, UV.y down the ribbon.
// COLOR: its colour; its alpha: 1 steady, under 1 a tube that fails now and then (its own number),
// and on a string 0 all one colour, 1 many.
#include "res://scenes/maps/night_light.gdshaderinc"
render_mode unshaded, blend_add, depth_draw_never, cull_disabled, shadows_disabled, fog_disabled;

uniform sampler2D sheet : filter_linear_mipmap, repeat_disable;

varying float reach;
varying flat float current;

void vertex() {
	vec3 at = (MODEL_MATRIX * vec4(VERTEX, 1.0)).xyz;
	reach = distance(at, CAMERA_POSITION_WORLD);
	current = night_current(at.xz);
	if (current < 0.5) {
		VERTEX = vec3(0.0);
	}
}

vec3 bulb_colour(float i) {
	float k = mod(i, 5.0);
	return k < 1.0 ? vec3(1.0, 0.25, 0.16) : k < 2.0 ? vec3(1.0, 0.72, 0.2) : k < 3.0 ? vec3(0.25, 1.0, 0.42) : k < 4.0 ? vec3(0.28, 0.6, 1.0) : vec3(1.0, 0.35, 0.8);
}

void fragment() {
	vec3 c = COLOR.rgb;
	float tube;
	float light;
	if (UV.x >= 0.0) {
		vec2 t = texture(sheet, UV).rg;
		tube = t.r;
		light = t.g;
	} else if (UV.x > -5.0) {
		float d = abs(UV.y - 0.5) * 2.0;
		// (Far off the tube is thinner than a pixel: widened, or it broke into dots.)
		float w = 0.1 + clamp(reach * 0.0035, 0.0, 0.3);
		tube = 1.0 - smoothstep(w * 0.6, w, d);
		light = pow(max(1.0 - d, 0.0), 2.2) * 0.6;
	} else {
		float x = -UV.x - 10.0;
		vec2 d = vec2((fract(x) - 0.5) * 1.5, UV.y - 0.5);
		float r = length(d);
		float w = 0.11 + clamp(reach * 0.003, 0.0, 0.16);
		tube = 1.0 - smoothstep(w * 0.55, w, r);
		light = pow(max(1.0 - r * 2.0, 0.0), 2.0) * 0.8;
		c = mix(c, bulb_colour(floor(x)), COLOR.a);
	}
	float on = 1.0;
	if (UV.x > -5.0 && COLOR.a < 0.995) {
		float t = TIME * 7.0 + COLOR.a * 91.0;
		float dip = step(0.94, fract(sin(floor(t) * 12.9898 + COLOR.a * 78.2) * 43758.5453)) * step(0.45, fract(TIME * 0.13 + COLOR.a * 7.0));
		on = 1.0 - 0.8 * dip;
	}
	ALBEDO = (c * light * 1.0 + mix(c, vec3(1.0), 0.34) * tube * 1.3) * on * current;
}
