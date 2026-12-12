shader_type spatial;
#include "res://scenes/maps/vcol.gdshaderinc"
// Woven cloth inside open houses (rugs, floor cushions): the colour comes from the vertex colour,
// a fine weave breaks up the flat colour, and the room's bounce light is added (as for the walls
// in building.gdshader, which this renderer does not trace).

uniform float bounce = 0.45;

varying vec3 world_pos;

void vertex() {
	world_pos = (MODEL_MATRIX * vec4(VERTEX, 1.0)).xyz;
}

void fragment() {
	// Two crossing sets of threads, about 3 mm apart.
	vec2 p = (abs(NORMAL.y) > 0.5 ? world_pos.xz : world_pos.xy + world_pos.zy) * 330.0;
	float weave = 0.9 + 0.1 * sin(p.x) * sin(p.y);
	vec3 col = vcol(COLOR.rgb) * weave;
	ALBEDO = col;
	ROUGHNESS = 0.95;
	EMISSION = col * bounce;
}
