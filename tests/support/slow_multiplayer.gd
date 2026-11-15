extends MultiplayerAPIExtension
## A test's multiplayer: SceneMultiplayer, with every call sent held `delay_ms` first, in order (a
## reliable event on a far line: late, never lost, never out of turn). The calls in `skip` go at
## once: inputs and snapshots, which NetConditions holds and loses on the side that gets them.
## (MultiplayerAPIExtension as the engine's reference shows it, Godot 4.7.)

var base := SceneMultiplayer.new()
var delay_ms := 0.0
var skip: Array[StringName] = [&"_rpc_input", &"_rpc_snapshot"]
## Calls held: [due (ms), peer, object, method, args].
var _held: Array = []
var held_count := 0


func _init() -> void:
	base.peer_connected.connect(func(id: int) -> void: peer_connected.emit(id))
	base.peer_disconnected.connect(func(id: int) -> void: peer_disconnected.emit(id))
	base.connected_to_server.connect(func() -> void: connected_to_server.emit())
	base.connection_failed.connect(func() -> void: connection_failed.emit())
	base.server_disconnected.connect(func() -> void: server_disconnected.emit())


func _poll() -> Error:
	var now := Time.get_ticks_msec()
	while not _held.is_empty() and _held[0][0] <= now:
		var h: Array = _held.pop_front()
		if is_instance_valid(h[2]) and (h[2] as Node).is_inside_tree():
			base.rpc(h[1], h[2], h[3], h[4])
	return base.poll()


func _rpc(peer: int, object: Object, method: StringName, args: Array) -> Error:
	if delay_ms <= 0.0 or method in skip:
		return base.rpc(peer, object, method, args)
	_held.append([Time.get_ticks_msec() + delay_ms, peer, object, method, args])
	held_count += 1
	return OK


func _object_configuration_add(object: Object, configuration: Variant) -> Error:
	return base.object_configuration_add(object, configuration)


func _object_configuration_remove(object: Object, configuration: Variant) -> Error:
	return base.object_configuration_remove(object, configuration)


func _set_multiplayer_peer(p_peer: MultiplayerPeer) -> void:
	base.multiplayer_peer = p_peer


func _get_multiplayer_peer() -> MultiplayerPeer:
	return base.multiplayer_peer


func _get_unique_id() -> int:
	return base.get_unique_id()


func _get_remote_sender_id() -> int:
	return base.get_remote_sender_id()


func _get_peer_ids() -> PackedInt32Array:
	return base.get_peers()
