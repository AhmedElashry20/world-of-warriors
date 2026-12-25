shader_type spatial;
render_mode unshaded, cull_disabled, fog_disabled, shadows_disabled;
// The room a guest sits in (HavenRoom), lit by the one lamp hanging in it and nothing else: its light
// worked out here, so the room looks the same at any hour outside and costs the phone no light. The
// vertex colour's alpha says the part: the door's picture (1), the woven band's (0.75), plaster (0.6),
// brass (0.45), lit glass (0.25), the line of light under a door (0.1), else its own colour.

uniform sampler2D door_tex : source_color, filter_linear_mipmap_anisotropic, repeat_disable;
uniform sampler2D band_tex : source_color, filter_linear_mipmap_anisotropic, repeat_enable;
uniform sampler2D noise_tex : hint_default_white, filter_linear, repeat_enable;
uniform vec3 lamp = vec3(0.0, 1.95, 0.0);
uniform vec3 half_room = vec3(2.3, 2.7, 2.3);
// The light outside, seen in the gap under the doors.
uniform vec3 outside : source_color = vec3(0.9, 0.85, 0.75);
// Someone's feet before each door: how far along it (-1..1) and how near (0 none, 1 at the door).
uniform vec4 feet = vec4(0.0);
uniform vec4 back = vec4(0.0, 1.0, -1.0, 0.0);

// The light a door's gap throws on the floor before it, two feet's shadows in it. `out_way` the door's
// way out, `along` its left to right.
float spill(vec2 q, vec2 out_way, vec2 along, vec2 f) {
	float deep = half_room.x - dot(q, out_way);
	float a = dot(q, along) / 0.68;
	float wide = 0.09 + deep * 0.12;
	float on = smoothstep(1.05 + deep * 0.3, 0.92 - deep * 0.25, abs(a)) * exp(-deep * 2.6);
	float s = max(smoothstep(wide * 2.0, wide, abs(a - f.x + 0.17)), smoothstep(wide * 2.0, wide, abs(a - f.x - 0.17)));
	return on * (1.0 - s * f.y * 0.95);
}

varying vec3 p;
varying vec3 n;
varying vec4 part;

void vertex() {
	part = COLOR;
	p = VERTEX;
	n = NORMAL;
}

void fragment() {
	vec3 col = part.rgb;
	float gloss = 0.0;
	if (part.a > 0.9) {
		col = texture(door_tex, UV).rgb * 0.9;
	} else if (part.a > 0.7) {
		col = texture(band_tex, UV).rgb * part.rgb;
	} else if (part.a > 0.55) {
		// Mud plaster, laid by hand: soft patches and the strokes of the palm.
		vec2 q = abs(n.y) > 0.5 ? p.xz : (abs(n.x) > 0.5 ? p.zy : p.xy);
		float a = texture(noise_tex, q * 0.16).r;
		float b = texture(noise_tex, q * vec2(0.9, 1.7) + a).r;
		col *= 0.78 + 0.26 * a + 0.16 * b;
	} else if (part.a > 0.4) {
		gloss = 1.0;
	}
	vec3 to = lamp - p;
	float d = length(to);
	to /= d;
	vec3 face = dot(n, normalize((INV_VIEW_MATRIX * vec4(VIEW, 0.0)).xyz)) < 0.0 && part.a > 0.7 && part.a < 0.8 ? -n : n;
	float flicker = 0.95 + 0.05 * sin(TIME * 7.1) * sin(TIME * 4.3 + 1.0);
	float lamp_on = max(dot(face, to), 0.0) / (0.3 + d * d * 0.3) * 2.1 * flicker;
	// What the walls give back, less in the corners.
	vec3 edge = half_room * vec3(1.0, 0.5, 1.0) - abs(p - vec3(0.0, half_room.y * 0.5, 0.0));
	float corner = smoothstep(0.0, 0.55, edge.x + edge.y) * smoothstep(0.0, 0.55, edge.x + edge.z) * smoothstep(0.0, 0.55, edge.y + edge.z);
	vec3 light = vec3(1.0, 0.76, 0.5) * lamp_on + vec3(0.62, 0.42, 0.28) * (0.3 + 0.7 * corner) * 0.8 * flicker;
	vec3 c = col * light / (1.0 + dot(light, vec3(0.33)) * 0.35);
	if (n.y > 0.9 && p.y < 0.05) {
		c += col * outside * (spill(p.xz, vec2(0.0, -1.0), vec2(1.0, 0.0), feet.xy) + spill(p.xz, back.xy, back.zw, feet.zw)) * 1.5;
	}
	if (gloss > 0.5) {
		vec3 v = normalize((INV_VIEW_MATRIX * vec4(VIEW, 0.0)).xyz);
		float s = pow(max(dot(reflect(-to, n), v), 0.0), 24.0);
		c += vec3(1.0, 0.8, 0.45) * s * 1.6 + col * vec3(0.5, 0.32, 0.18) * pow(1.0 - max(dot(n, v), 0.0), 3.0);
	}
	if (part.a < 0.3 && part.a > 0.2) {
		c = vec3(1.0, 0.78, 0.42) * 1.5 * flicker;
	} else if (part.a < 0.15) {
		// (UV.x along the door -1..1, UV.y 0 the front door, 1 the other.)
		vec2 f = UV.y < 0.5 ? feet.xy : feet.zw;
		float step_a = smoothstep(0.17, 0.09, abs(UV.x - f.x + 0.17));
		float step_b = smoothstep(0.17, 0.09, abs(UV.x - f.x - 0.17));
		c = outside * (1.0 - max(step_a, step_b) * f.y);
	}
	ALBEDO = c;
}
