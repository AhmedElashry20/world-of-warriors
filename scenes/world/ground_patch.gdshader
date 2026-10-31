shader_type spatial;
render_mode cull_back, depth_draw_never;
// A round patch laid on the ground (an oasis's green, the wet mud round a pond): its colour broken
// by noise, and an edge that frays into the ground below instead of a hard circle. On a PlaneMesh
// as wide as the patch (UV 0..1 across it).

uniform vec3 color_a : source_color = vec3(0.42, 0.42, 0.24);
uniform vec3 color_b : source_color = vec3(0.30, 0.33, 0.17);
uniform sampler2D noise : filter_linear_mipmap, repeat_enable;
uniform float solid = 0.62;   // (fraction of the radius fully covered)
uniform float fray = 0.35;    // (how far the noise pushes the edge in and out)

varying vec3 world_pos;

void vertex() {
	world_pos = (MODEL_MATRIX * vec4(VERTEX, 1.0)).xyz;
}

void fragment() {
	float r = length(UV - vec2(0.5)) * 2.0;
	float n = texture(noise, world_pos.xz * 0.045).r;
	float fine = texture(noise, world_pos.xz * 0.31).r;
	float edge = 1.0 - smoothstep(solid, 1.0, r + (n - 0.5) * fray);  // (smoothstep needs edge0 < edge1)
	ALBEDO = mix(color_b, color_a, smoothstep(0.25, 0.75, fine * 0.6 + n * 0.4));
	ALPHA = edge;
	ROUGHNESS = 1.0;
	SPECULAR = 0.2;
}
