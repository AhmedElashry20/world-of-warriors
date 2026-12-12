shader_type spatial;
#include "res://scenes/maps/vcol.gdshaderinc"
// The city round the district's blocks and the district's own buildings' proxies: in the scene's
// fog, as the district's buildings are (a proxy takes over from its building at the same haze).
// See skyline.gdshaderinc.

#include "res://scenes/maps/skyline.gdshaderinc"

void fragment() {
	vec3 a;
	vec3 e;
	float r;
	float s;
	sky_wall(vcol(COLOR.rgb), UV, fwidth(UV), sky_up, a, e, r, s);
	ALBEDO = a;
	EMISSION = e;
	ROUGHNESS = r;
	SPECULAR = s;
}
