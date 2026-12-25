shader_type spatial;
// Our own cars' glass: tinted and see-through, the black baked edge round each pane solid (the sheet's
// metal layer says where), the sky caught on it more at a slant.
render_mode blend_mix, depth_draw_never, cull_back, diffuse_burley, specular_schlick_ggx, shadows_disabled;

uniform sampler2D diff : source_color, filter_linear_mipmap, repeat_disable;
uniform sampler2D mre : hint_default_black, filter_linear_mipmap, repeat_disable;
uniform float tint = 0.42;

void fragment() {
	vec3 d = texture(diff, UV).rgb;
	float edge = texture(mre, UV).b;
	float slant = pow(1.0 - clamp(dot(NORMAL, VIEW), 0.0, 1.0), 3.0);
	ALBEDO = d;
	ROUGHNESS = 0.05;
	METALLIC = 0.0;
	SPECULAR = 0.8;
	ALPHA = clamp(tint + slant * 0.45 + edge, 0.0, 1.0);
}
