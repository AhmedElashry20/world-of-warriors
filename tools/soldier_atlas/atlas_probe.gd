extends SceneTree
## Isolated atlas comparison. It does not load gameplay or modify game assets.

var folder: String
var camera: Camera3D
var bounds := AABB()
var shader: Shader
var packed: ShaderMaterial
var controls := {}
var stats := {}
var empty_draws := 0


func _initialize() -> void:
    call_deferred("run")


func load_model(name: String) -> Node3D:
    var document := GLTFDocument.new()
    var state := GLTFState.new()
    if document.append_from_file(folder.path_join(name + ".glb"), state) != OK:
        return null
    var model := document.generate_scene(state) as Node3D
    root.add_child(model)
    return model


func textures_for(prefix: String) -> ShaderMaterial:
    var material := ShaderMaterial.new()
    material.shader = shader
    for kind in ["color", "normal", "orm"]:
        var path := "res://%s_%s.png" % [prefix, kind]
        var texture := load(path) as Texture2D
        material.set_shader_parameter(kind + "_map", texture)
        var image := texture.get_image()
        stats.textures[path] = {
            "width": image.get_width(), "height": image.get_height(),
            "bytes": image.get_data_size(), "compressed": image.is_compressed()
        }
    material.set_shader_parameter("camo_map", load("res://packed_camo.png"))
    material.set_shader_parameter("team_mask", load("res://team_mask.png"))
    return material


func geometry(model: Node3D) -> Dictionary:
    var surfaces := 0
    var triangles := 0
    var box := AABB()
    for mesh_instance: MeshInstance3D in model.find_children("*", "MeshInstance3D", true, false):
        var local_box := mesh_instance.global_transform * mesh_instance.get_aabb()
        box = local_box if surfaces == 0 else box.merge(local_box)
        for surface in mesh_instance.mesh.get_surface_count():
            var arrays := mesh_instance.mesh.surface_get_arrays(surface)
            var indices: Variant = arrays[Mesh.ARRAY_INDEX]
            var count: int = indices.size() if indices != null else arrays[Mesh.ARRAY_VERTEX].size()
            triangles += count / 3
            surfaces += 1
    return {"surfaces": surfaces, "triangles": triangles, "bounds": box}


func dress(model: Node3D, before: bool) -> MeshInstance3D:
    var result: MeshInstance3D
    for mesh_instance: MeshInstance3D in model.find_children("*", "MeshInstance3D", true, false):
        result = mesh_instance
        mesh_instance.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
        for surface in mesh_instance.mesh.get_surface_count():
            if before:
                var source := mesh_instance.mesh.surface_get_material(surface)
                var slot := String(source.resource_name).trim_suffix("_comparison")
                mesh_instance.set_surface_override_material(surface, controls[slot])
            else:
                mesh_instance.set_surface_override_material(surface, packed)
    return result


func frame(y_fraction: float, scale: float) -> void:
    var target := bounds.get_center() + Vector3(0, y_fraction - 0.5, 0) * bounds.size.y
    camera.size = bounds.size.y * scale
    camera.position = target + Vector3(0.25, 0.07, 2.0) * bounds.size.y
    camera.look_at(target)


func capture(name: String) -> void:
    for ignored in 4:
        await RenderingServer.frame_post_draw
    var image := root.get_texture().get_image()
    if image.save_png(folder.path_join(name + ".png")) != OK:
        quit(8)


func sample() -> int:
    var values: Array[int] = []
    for frame_index in 40:
        await RenderingServer.frame_post_draw
        if frame_index >= 10:
            values.append(root.get_render_info(
                Viewport.RENDER_INFO_TYPE_VISIBLE,
                Viewport.RENDER_INFO_DRAW_CALLS_IN_FRAME))
    values.sort()
    return values[15]


func write_report() -> void:
    var file := FileAccess.open(folder.path_join("atlas.json"), FileAccess.WRITE)
    file.store_string(JSON.stringify(stats, "  "))
    file.close()


func run() -> void:
    folder = OS.get_cmdline_user_args()[0]
    shader = load("res://team.gdshader")
    stats = {
        "renderer": RenderingServer.get_current_rendering_method(),
        "adapter": RenderingServer.get_video_adapter_name(),
        "textures": {}
    }

    camera = Camera3D.new()
    camera.projection = Camera3D.PROJECTION_ORTHOGONAL
    camera.near = 0.001
    camera.far = 10000.0
    root.add_child(camera)
    camera.current = true

    var environment := Environment.new()
    environment.background_mode = Environment.BG_COLOR
    environment.background_color = Color("303946")
    environment.ambient_light_source = Environment.AMBIENT_SOURCE_COLOR
    environment.ambient_light_color = Color.WHITE
    environment.ambient_light_energy = 0.65
    camera.environment = environment
    var sun := DirectionalLight3D.new()
    sun.rotation_degrees = Vector3(-28, 25, 0)
    sun.shadow_enabled = false
    root.add_child(sun)

    empty_draws = await sample()
    stats.empty_draws = empty_draws

    var memory_start := RenderingServer.get_rendering_info(RenderingServer.RENDERING_INFO_TEXTURE_MEM_USED)
    for slot in JSON.parse_string(FileAccess.get_file_as_string(folder.path_join("tiles.json"))):
        controls[slot] = textures_for(slot)
    for ignored in 4:
        await RenderingServer.frame_post_draw
    stats.before_texture_bytes = (
        RenderingServer.get_rendering_info(RenderingServer.RENDERING_INFO_TEXTURE_MEM_USED) - memory_start)

    memory_start = RenderingServer.get_rendering_info(RenderingServer.RENDERING_INFO_TEXTURE_MEM_USED)
    packed = textures_for("packed")
    var camo := load("res://packed_camo.png") as Texture2D
    var mask := load("res://team_mask.png") as Texture2D
    packed.set_shader_parameter("camo_map", camo)
    packed.set_shader_parameter("team_mask", mask)
    for key in ["packed_camo", "team_mask"]:
        var texture: Texture2D = camo if key == "packed_camo" else mask
        var image := texture.get_image()
        stats.textures[key] = {
            "width": image.get_width(), "height": image.get_height(),
            "bytes": image.get_data_size(), "compressed": image.is_compressed()
        }
    for ignored in 4:
        await RenderingServer.frame_post_draw
    stats.packed_texture_bytes = (
        RenderingServer.get_rendering_info(RenderingServer.RENDERING_INFO_TEXTURE_MEM_USED) - memory_start)

    for name in ["before_still", "body_still"]:
        var model := load_model(name)
        if model == null:
            quit(4)
            return
        var counts := geometry(model)
        if name == "before_still":
            bounds = counts.bounds
        dress(model, name == "before_still")
        frame(0.5, 1.12)
        var calls := await sample()
        stats[name] = {
            "surfaces": counts.surfaces, "triangles": counts.triangles,
            "body_draw_calls": calls - empty_draws
        }
        await capture(name)
        for part in [
            {"name": "face", "y": 0.89, "scale": 0.26},
            {"name": "vest", "y": 0.69, "scale": 0.40},
            {"name": "boots", "y": 0.09, "scale": 0.36}
        ]:
            frame(part.y, part.scale)
            await capture(name + "_" + part.name)
        model.hide()

    var left := load_model("body_still")
    var right := load_model("body_still")
    var left_mesh := dress(left, false)
    var right_mesh := dress(right, false)
    left.position.x = -bounds.size.y * 0.46
    right.position.x = bounds.size.y * 0.46
    left_mesh.set_instance_shader_parameter("team_style", 0.0)
    left_mesh.set_instance_shader_parameter("team_color", Color(1.06, 0.98, 0.78))
    right_mesh.set_instance_shader_parameter("team_style", 1.0)
    right_mesh.set_instance_shader_parameter("team_color", Color(0.58, 0.57, 0.56))
    frame(0.5, 1.35)
    camera.size *= 1.55
    var team_calls := await sample()
    stats.teams = {
        "body_draw_calls": team_calls - empty_draws,
        "shared_material": left_mesh.get_surface_override_material(0) == right_mesh.get_surface_override_material(0)
    }
    await capture("teams")
    write_report()
    quit()
