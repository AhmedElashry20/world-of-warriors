shader_type spatial;
// A far parked car (CarModel.parked_mesh, drawn 45-160 m off in the cities' rows) in one draw call:
// its seven parts kept their own StandardMaterial3D (plain colours, no textures), one surface and a
// draw call each, seven a car cell; here one surface whose every vertex carries its part's index
// (UV.x) and the parts' materials as uniforms (CarModel.one_surface), lit as StandardMaterial3D lights
// them: the same render modes, its albedo and emission colours given as its own are (source_color
// uniforms: this renderer's handling of them, not a conversion of ours), metallic, roughness,
// specular 0.5, emission times its energy. The body is painted by the instance's colour
// (vertex_color_use_as_albedo).
render_mode blend_mix, depth_draw_opaque, cull_back, diffuse_burley, specular_schlick_ggx;
#include "res://scenes/maps/vcol.gdshaderinc"

const int PARTS = 8;
uniform vec3 albedos[PARTS] : source_color;
// metallic, roughness, painted (1) or not (0).
uniform vec3 params[PARTS];
// the glow's colour and energy (0 for a part that does not glow).
uniform vec3 emissions[PARTS] : source_color;
uniform float energies[PARTS];
varying flat int part;

void vertex() {
	part = clamp(int(UV.x + 0.5), 0, PARTS - 1);
}

void fragment() {
	vec3 p = params[part];
	ALBEDO = p.z > 0.5 ? albedos[part] * vcol(COLOR.rgb) : albedos[part];
	METALLIC = p.x;
	ROUGHNESS = p.y;
	SPECULAR = 0.5;
	EMISSION = emissions[part] * energies[part];
}
