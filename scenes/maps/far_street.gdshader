shader_type spatial;
render_mode cull_disabled;
// The streets seen from far off (styles/gulf.gd far_streets): flat strips in their vertex colour,
// lifted with the distance as the city's water is (city_water.gdshader `lift`) so they do not
// flicker into the ground a kilometre away. Works on the Compatibility renderer.

uniform float lift = 0.002;
varying vec3 tint;

void vertex() {
	vec3 world_pos = (MODEL_MATRIX * vec4(VERTEX, 1.0)).xyz;
	float far = length((VIEW_MATRIX * vec4(world_pos, 1.0)).xyz);
	VERTEX.y += far * lift;
	tint = COLOR.rgb;
}

void fragment() {
	ALBEDO = tint;
	ROUGHNESS = 0.95;
	SPECULAR = 0.2;
}
