shader_type spatial;
#include "res://scenes/maps/vcol.gdshaderinc"
// Baghdad's open houses: the patterned cement tiles of their floors (styles/baghdadi_home.gd), the
// texture repeating every 0.4 m (UVs in metres / 0.4, set when the floor is drawn), the house's
// own tint from the vertex colour, and the light bounced in from the street as furniture.gdshader.

uniform sampler2D tiles : source_color, filter_linear_mipmap, repeat_enable;
uniform float bounce = 0.35;
global uniform float daylight;

void fragment() {
	vec3 c = texture(tiles, UV).rgb * vcol(COLOR.rgb);
	ALBEDO = c;
	ROUGHNESS = 0.55;
	EMISSION = c * bounce * daylight;
}
