shader_type spatial;
// The tall buildings round the district past CityMap.SKY_TALL_REACH (to the data's 12 km), the
// highest by how high they stand in the view: pulled in to the view's reach, painted farthest first.
// See skyline.gdshaderinc and skyline_haze.gdshaderinc.
render_mode fog_disabled, depth_draw_opaque;

#define SKY_FAR
#include "res://scenes/maps/skyline_haze.gdshaderinc"
