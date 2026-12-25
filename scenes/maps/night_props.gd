class_name NightProps
extends RefCounted
## The street's plain things by night: bins, barrels, shutters, crates, stalls and the rest wear a
## StandardMaterial3D, which knows nothing of the city's lamps and signs (NightLight paints them in a
## picture the ground and the walls read). A shutter under a neon sign stayed black (Deira, Dec 25).
## At night each such material is changed for the same one in a shader that reads that picture, on the
## mesh itself, and put back when the map goes. By day nothing is touched. No more draw calls.

const CODE := "shader_type spatial;
render_mode blend_mix, depth_draw_opaque, %s, diffuse_burley, specular_schlick_ggx;
#include \"res://scenes/maps/vcol.gdshaderinc\"
#include \"res://scenes/maps/night_light.gdshaderinc\"
uniform vec4 tint : source_color = vec4(1.0);
uniform sampler2D albedo_tex : source_color, %s, repeat_enable, hint_default_white;
uniform float tint_by_vertex = 0.0;
uniform vec3 uv_scale = vec3(1.0);
uniform vec3 uv_offset = vec3(0.0);
uniform sampler2D rough_tex : hint_default_white, %s, repeat_enable;
uniform vec4 rough_part = vec4(1.0, 0.0, 0.0, 0.0);
uniform float rough = 1.0;
uniform sampler2D metal_tex : hint_default_white, %s, repeat_enable;
uniform vec4 metal_part = vec4(1.0, 0.0, 0.0, 0.0);
uniform float metal = 0.0;
uniform float shine = 0.5;
%s
varying vec3 lit;
void vertex() {
	UV = UV * uv_scale.xy + uv_offset.xy;
	lit = night_light((MODEL_MATRIX * vec4(VERTEX, 1.0)).xyz, normalize(mat3(MODEL_MATRIX) * NORMAL));
}
void fragment() {
	vec3 c = tint.rgb * texture(albedo_tex, UV).rgb * mix(vec3(1.0), vcol(COLOR.rgb), tint_by_vertex);
	ALBEDO = c;
	ROUGHNESS = rough * dot(texture(rough_tex, UV), rough_part);
	METALLIC = metal * dot(texture(metal_tex, UV), metal_part);
	SPECULAR = shine;
	EMISSION = c * lit;
%s}
"
const PARTS := [Vector4(1, 0, 0, 0), Vector4(0, 1, 0, 0), Vector4(0, 0, 1, 0), Vector4(0, 0, 0, 1), Vector4(0.333, 0.333, 0.333, 0)]

static var _shaders := {}
## What was changed: [mesh or instance, surface (-1: its material_override), the material it had].
var _changed: Array = []
## Each material's own night one.
var _made := {}
var _seen := {}


## Every plain material under `root` as its night one. How many materials.
func light(root: Node) -> int:
	for n: Node in root.find_children("*", "GeometryInstance3D", true, false):
		var g := n as GeometryInstance3D
		if g.material_override:
			_take(g, -1, g.material_override)
			continue
		var mesh: Mesh = null
		if g is MeshInstance3D:
			mesh = (g as MeshInstance3D).mesh
			for i in (g as MeshInstance3D).get_surface_override_material_count():
				var own := (g as MeshInstance3D).get_surface_override_material(i)
				if own:
					_take(g, i, own)
		elif g is MultiMeshInstance3D and (g as MultiMeshInstance3D).multimesh:
			mesh = (g as MultiMeshInstance3D).multimesh.mesh
		if mesh == null or not mesh is ArrayMesh or _seen.has(mesh):
			continue
		_seen[mesh] = true
		for i in mesh.get_surface_count():
			_take(mesh, i, mesh.surface_get_material(i))
	return _made.size()


func _take(on: Object, surface: int, was: Material) -> void:
	if not plain(was):
		return
	if not _made.has(was):
		_made[was] = night_one(was)
	_changed.append([on, surface, was])
	_put(on, surface, _made[was])


static func _put(on: Object, surface: int, m: Material) -> void:
	if on is ArrayMesh:
		(on as ArrayMesh).surface_set_material(surface, m)
	elif surface < 0:
		(on as GeometryInstance3D).material_override = m
	else:
		(on as MeshInstance3D).set_surface_override_material(surface, m)


## Everything as it was (the meshes are shared by every match of the session). `keep`: it will be night here
## again (Nightfall), so what goes where is remembered (again()).
func put_back(keep := false) -> void:
	for c: Array in _changed:
		if is_instance_valid(c[0]):
			_put(c[0], c[1], c[2])
	if keep:
		return
	_changed.clear()
	_made.clear()
	_seen.clear()


## Night again, after put_back(true): no looking through the city, only the changes made.
func again() -> void:
	for c: Array in _changed:
		if is_instance_valid(c[0]):
			_put(c[0], c[1], _made[c[2]])


## Whether `m` is one the night shader draws just as it is: solid, lit, with no light of its own.
static func plain(m: Material) -> bool:
	var s := m as StandardMaterial3D
	return s != null and s.transparency == BaseMaterial3D.TRANSPARENCY_DISABLED and s.shading_mode == BaseMaterial3D.SHADING_MODE_PER_PIXEL \
			and not s.emission_enabled and not s.uv1_triplanar and not s.detail_enabled and not s.heightmap_enabled and not s.rim_enabled \
			and not s.clearcoat_enabled and s.blend_mode == BaseMaterial3D.BLEND_MODE_MIX and s.billboard_mode == BaseMaterial3D.BILLBOARD_DISABLED \
			and not s.no_depth_test and s.next_pass == null and s.cull_mode != BaseMaterial3D.CULL_FRONT \
			and s.distance_fade_mode == BaseMaterial3D.DISTANCE_FADE_DISABLED and not s.backlight_enabled and not s.grow


static func night_one(s: StandardMaterial3D) -> ShaderMaterial:
	var bumpy := s.normal_enabled and s.normal_texture != null
	var both := s.cull_mode == BaseMaterial3D.CULL_DISABLED
	var filter := "filter_linear_mipmap" if s.texture_filter in [BaseMaterial3D.TEXTURE_FILTER_LINEAR_WITH_MIPMAPS, BaseMaterial3D.TEXTURE_FILTER_NEAREST_WITH_MIPMAPS] \
			else "filter_linear_mipmap_anisotropic" if s.texture_filter >= BaseMaterial3D.TEXTURE_FILTER_NEAREST_WITH_MIPMAPS_ANISOTROPIC else "filter_linear"
	var key := "%s%s%s" % [bumpy, both, filter]
	if not _shaders.has(key):
		var sh := Shader.new()
		sh.code = CODE % ["cull_disabled" if both else "cull_back", filter, filter, filter,
			("uniform sampler2D bump_tex : hint_normal, %s, repeat_enable;\nuniform float bump = 1.0;" % filter) if bumpy else "",
			"	NORMAL_MAP = texture(bump_tex, UV).rgb;\n	NORMAL_MAP_DEPTH = bump;\n" if bumpy else ""]
		_shaders[key] = sh
	var m := ShaderMaterial.new()
	m.shader = _shaders[key]
	m.set_shader_parameter("tint", s.albedo_color)
	if s.albedo_texture:
		m.set_shader_parameter("albedo_tex", s.albedo_texture)
	m.set_shader_parameter("tint_by_vertex", 1.0 if s.vertex_color_use_as_albedo else 0.0)
	m.set_shader_parameter("uv_scale", s.uv1_scale)
	m.set_shader_parameter("uv_offset", s.uv1_offset)
	m.set_shader_parameter("rough", s.roughness)
	if s.roughness_texture:
		m.set_shader_parameter("rough_tex", s.roughness_texture)
		m.set_shader_parameter("rough_part", PARTS[s.roughness_texture_channel])
	m.set_shader_parameter("metal", s.metallic)
	if s.metallic_texture:
		m.set_shader_parameter("metal_tex", s.metallic_texture)
		m.set_shader_parameter("metal_part", PARTS[s.metallic_texture_channel])
	m.set_shader_parameter("shine", s.metallic_specular)
	if bumpy:
		m.set_shader_parameter("bump_tex", s.normal_texture)
		m.set_shader_parameter("bump", s.normal_scale)
	return m
