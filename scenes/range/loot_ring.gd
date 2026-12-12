class_name LootRing
extends RefCounted
## A soft ring of light on the ground under a thing that can be picked up, so loot is seen in a
## dim room or on a busy street: in the colour of its level for a vest, a helmet or a backpack
## (HudBackpack.LEVEL_COLORS: 1 grey, 2 blue, 3 purple), warm gold under a gun, a pale white
## under the rest. It breathes slowly; drawn only within SEEN metres.

const SEEN := 40.0
const SIZE := 0.7
const GUN := Color(1.0, 0.78, 0.35)
const ITEM := Color(0.7, 0.75, 0.8, 0.6)
const SHADER := """
shader_type spatial;
render_mode unshaded, blend_add, cull_disabled, depth_draw_never, shadows_disabled, fog_disabled;
uniform vec4 tint : source_color = vec4(1.0);
void fragment() {
	float d = length(UV - vec2(0.5)) * 2.0;
	float ring = smoothstep(0.68, 0.8, d) * (1.0 - smoothstep(0.84, 0.98, d));
	float fill = (1.0 - smoothstep(0.0, 0.85, d)) * 0.06;
	float breath = 0.65 + 0.35 * sin(TIME * 2.4);
	ALBEDO = tint.rgb * (ring * 0.32 + fill) * breath * tint.a;
}
"""

static var _shader: Shader
static var _materials := {}
static var _mesh: PlaneMesh


static func material(color: Color) -> ShaderMaterial:
	var key := color.to_html()
	if not _materials.has(key):
		if _shader == null:
			_shader = Shader.new()
			_shader.code = SHADER
		var m := ShaderMaterial.new()
		m.shader = _shader
		m.set_shader_parameter("tint", color)
		_materials[key] = m
	return _materials[key]


## The ring's colour for a thing of `kind` at `level` (gear's 1-3; 0 for the rest), or a clear
## colour for none (the airdrop's crate and the tags carry no ring). `gun` when it is a weapon.
static func color_for(gun: bool, level: int) -> Color:
	if level > 0:
		return HudBackpack.level_color(level)
	return GUN if gun else ITEM


## The ring, flat on the ground at `at`; top_level, so a thing turned on its side or still falling
## (Range._draw_pickup) leaves it where it rests.
static func make(at: Vector3, color: Color) -> MeshInstance3D:
	if _mesh == null:
		_mesh = PlaneMesh.new()
		_mesh.size = Vector2(SIZE, SIZE)
	var mi := MeshInstance3D.new()
	mi.mesh = _mesh
	mi.material_override = material(color)
	mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	mi.visibility_range_end = SEEN
	mi.top_level = true
	return mi
