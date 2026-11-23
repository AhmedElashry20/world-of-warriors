shader_type spatial;
// Rain round the view (RainFx): each drop a thin streak, its place in the world its own plus its
// fall since the start, wrapped into the box round the eye: the drops stay where they are in the
// world as the view moves, and there are always some all round it. Slanted by the wind, turned to
// face the eye about the way it falls, faded out very near the eye and towards the box's edge.
// Only `amount` of them (each drop's own share: fewer under a covered street, none inside).
render_mode unshaded, cull_disabled, depth_draw_never, shadows_disabled, blend_mix;

uniform vec3 box = vec3(36.0, 22.0, 36.0);
uniform float speed = 9.5;
uniform vec2 wind = vec2(0.0);
uniform float amount = 1.0;
uniform vec3 tint : source_color = vec3(0.8, 0.83, 0.88);
uniform float alpha = 0.24;

varying float keep;
varying float fade;

void vertex() {
	vec3 eye = INV_VIEW_MATRIX[3].xyz;
	vec3 base = MODEL_MATRIX[3].xyz;
	float h = fract(sin(dot(base, vec3(12.9898, 78.233, 37.719))) * 43758.5453);
	vec3 vel = vec3(wind.x, -speed, wind.y);
	vec3 p = base + vel * (TIME + h * 11.0);
	p = mod(p - eye + box * 0.5, box) - box * 0.5 + eye;
	vec3 axis = normalize(vel);
	vec3 side = normalize(cross(axis, normalize(eye - p)));
	vec3 w = p + side * VERTEX.x - axis * VERTEX.y;
	keep = step(h, amount);
	float d = distance(w, eye);
	fade = smoothstep(0.6, 1.6, d) * (1.0 - smoothstep(min(box.x, box.z) * 0.3, min(box.x, box.z) * 0.5, d));
	VERTEX = (inverse(MODEL_MATRIX) * vec4(w, 1.0)).xyz;
}

void fragment() {
	float across = 1.0 - abs(UV.x * 2.0 - 1.0);
	float along = sin(UV.y * 3.14159);
	ALBEDO = tint;
	ALPHA = alpha * keep * fade * across * along;
}
