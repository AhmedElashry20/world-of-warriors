shader_type spatial;
#include "res://scenes/maps/vcol.gdshaderinc"
// The open houses' furniture (cushions and rugs): the vertex and instance colour over an optional
// weave texture, and the light bounced in from the sunlit street and floor, which the renderer
// does not trace, added as a share of the colour (as the walls inside get: building.gdshader's
// `bounce`). Without it, a red cushion in a shaded room read as brown or black.

uniform sampler2D weave : source_color, filter_linear_mipmap, hint_default_white;
uniform float bounce = 0.9;
// 1 by day, 0 at night (set by the world; project setting shader_globals): no sun, nothing bounced.
global uniform float daylight;

void fragment() {
	vec3 c = texture(weave, UV).rgb * vcol(COLOR.rgb);
	ALBEDO = c;
	ROUGHNESS = 0.95;
	EMISSION = c * bounce * daylight;
}
