shader_type spatial;
#include "res://scenes/maps/vcol.gdshaderinc"
#include "res://scenes/maps/collapse.gdshaderinc"
// Baghdad's open houses: the patterned cement tiles of their floors (styles/baghdadi_home.gd), the
// texture repeating every 0.4 m (UVs in metres / 0.4, set when the floor is drawn), the house's
// own tint from the vertex colour, and the light bounced in from the street as furniture.gdshader.

uniform sampler2D tiles : source_color, filter_linear_mipmap, repeat_enable;
uniform float bounce = 0.35;
global uniform float daylight;

// (Brought down with its house when the shelling drops it: CUSTOM0.r its number + 1, none on
// what carries no number, collapse.gdshaderinc.)
void vertex() {
	VERTEX += collapse_shift((MODEL_MATRIX * vec4(VERTEX, 1.0)).xyz, CUSTOM0.r) * mat3(MODEL_MATRIX);
}

void fragment() {
	vec3 c = texture(tiles, UV).rgb * vcol(COLOR.rgb);
	ALBEDO = c;
	ROUGHNESS = 0.55;
	EMISSION = c * bounce * daylight;
}
