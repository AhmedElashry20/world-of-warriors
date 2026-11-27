class_name AoOverlay
extends RefCounted
## Screen-space ambient occlusion for the compatibility renderer (env/ssao.gdshader): a quad
## fastened to the player's camera, drawn over the whole view after the opaque scene. The graphics
## tier (Quality.TIERS "ao") sets its samples; 0 hides it. The owner, Nov 27: "you can do better
## with what there is": the walls stood on the ground as if pasted on, nothing shaded where things
## meet.

const NODE := &"AoOverlay"
const SHADER := "res://env/ssao.gdshader"


## Puts the overlay on `cam` (once) and sets its samples; 0 samples: hidden.
static func fit(cam: Camera3D, samples: int) -> void:
	if cam == null:
		return
	var quad := cam.get_node_or_null(NodePath(NODE)) as MeshInstance3D
	if samples <= 0:
		if quad:
			quad.visible = false
		return
	if quad == null:
		quad = MeshInstance3D.new()
		quad.name = NODE
		quad.mesh = QuadMesh.new()
		var mat := ShaderMaterial.new()
		mat.shader = load(SHADER)
		quad.material_override = mat
		# Never culled (its vertices are placed over the screen by the shader), casts nothing.
		quad.extra_cull_margin = 16384.0
		quad.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		quad.position = Vector3(0.0, 0.0, -1.0)
		cam.add_child(quad)
	(quad.material_override as ShaderMaterial).set_shader_parameter("samples", samples)
	quad.visible = true
