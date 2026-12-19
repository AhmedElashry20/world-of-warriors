shader_type spatial;
// The first-person arms' sleeves in one colour (ArmSleeves): the map's own light and shade (its
// folds, seams and stitching) kept, squeezed toward the middle so its camouflage's blotches do not
// show through, over the outfit's colour. Bare (a T-shirt's short sleeves): skin, smoother still.

uniform sampler2D albedo_tex : source_color, filter_linear_mipmap;
uniform sampler2D normal_tex : hint_normal, filter_linear_mipmap;
uniform bool use_normal = false;
uniform vec4 tint : source_color = vec4(0.5, 0.5, 0.5, 1.0);
uniform bool bare = false;

void fragment() {
	vec3 c = texture(albedo_tex, UV).rgb;
	// (The sleeve's middle brightness in its map: 0.43 as stored (sRGB), 0.18 in light. The
	// Compatibility renderer hands the map and the colour over as stored, and takes them so.)
#if CURRENT_RENDERER == RENDERER_COMPATIBILITY
	float mid = 0.43;
#else
	float mid = 0.18;
#endif
	float l = dot(c, vec3(0.2126, 0.7152, 0.0722));
	float relief = bare ? 0.12 : 0.2;
	ALBEDO = tint.rgb * clamp(1.0 + (l / mid - 1.0) * relief, 0.7, 1.25);
	if (use_normal) {
		NORMAL_MAP = texture(normal_tex, UV).rgb;
		NORMAL_MAP_DEPTH = bare ? 0.3 : 1.0;
	}
	ROUGHNESS = bare ? 0.6 : 0.9;
}
