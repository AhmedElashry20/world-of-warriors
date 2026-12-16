shader_type spatial;
render_mode cull_disabled;

uniform sampler2D color_map : source_color, filter_linear_mipmap, repeat_enable;
uniform sampler2D camo_map : source_color, filter_linear_mipmap, repeat_enable;
uniform sampler2D normal_map : hint_normal, filter_linear_mipmap, repeat_enable;
uniform sampler2D orm_map : filter_linear_mipmap, repeat_enable;
uniform sampler2D team_mask : filter_nearest, repeat_disable;

instance uniform vec4 team_color : source_color = vec4(1.0);
instance uniform float team_style = -1.0;

void fragment() {
    vec3 base = texture(color_map, UV).rgb;
    vec2 mask = texture(team_mask, UV).rg;
    float active = step(-0.5, team_style);
    float side = step(0.5, team_style);
    vec2 camo_uv = vec2(UV.x + side * 0.5, UV.y * 2.0);
    base = mix(base, texture(camo_map, camo_uv).rgb, mask.r * active);
    ALBEDO = base * mix(vec3(1.0), team_color.rgb, mask.g * active);
    NORMAL_MAP = texture(normal_map, UV).rgb;
    vec3 orm = texture(orm_map, UV).rgb;
    AO = orm.r;
    ROUGHNESS = orm.g;
    METALLIC = orm.b;
}
