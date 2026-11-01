shader_type spatial;
render_mode cull_back, depth_draw_never;
// A desert track laid on the sand (on a PlaneMesh: UV.x across, UV.y along): packed dirt from a
// texture in world space, edges that fray into the sand instead of a ruler line, and for a
// vehicle track two darker wheel ruts.

uniform sampler2D dirt : source_color, filter_linear_mipmap_anisotropic, repeat_enable;
uniform sampler2D noise : filter_linear_mipmap, repeat_enable;
uniform vec3 tint : source_color = vec3(1.0);
uniform float metres = 3.0;
uniform float ruts = 0.0;       // (0: a footpath; 1: wheel ruts)
uniform float fray = 0.3;

varying vec3 world_pos;

void vertex() {
	world_pos = (MODEL_MATRIX * vec4(VERTEX, 1.0)).xyz;
}

void fragment() {
	float n = texture(noise, world_pos.xz * 0.06).r;
	float across = abs(UV.x - 0.5) * 2.0;
	float edge = 1.0 - smoothstep(0.55, 1.0, across + (n - 0.5) * fray);
	vec3 col = texture(dirt, world_pos.xz / metres).rgb * tint;
	float rut = (1.0 - smoothstep(0.0, 0.09, abs(across - 0.55 + (n - 0.5) * 0.08))) * ruts;
	col *= 1.0 - rut * 0.28;
	ALBEDO = col;
	ALPHA = edge;
	ROUGHNESS = 1.0;
	SPECULAR = 0.2;
}
