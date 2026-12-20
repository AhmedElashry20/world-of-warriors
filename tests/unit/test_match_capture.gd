extends TestCase

const Capture = preload("res://tools/match_capture.gd")


class Host extends Node:
	var local_player: Node
	var _loading: CanvasLayer
	var map: Node3D

	func ping_ms() -> int:
		return 0


func test_facades_and_shader_warmup_must_both_finish() -> void:
	var host := Host.new()
	var city := CityMap.new()
	host.map = city
	host.add_child(city)
	check(not Capture.ready(host), "no player yet")
	host.local_player = Node.new()
	host.add_child(host.local_player)
	host._loading = CanvasLayer.new()
	city.facades_pending = true
	check(not Capture.ready(host), "facades pending")
	city.facades_pending = false
	host._loading.visible = false
	check(not Capture.ready(host), "a hidden loading screen can still be warming materials")
	host._loading.free()
	host._loading = null
	check(Capture.ready(host), "the street is ready")
	city.facades_pending = true
	check(not Capture.ready(host), "facades still block even without a loading screen")
	city.facades_pending = false
	host.free()


func test_other_maps_and_scene_changes() -> void:
	var host := Host.new()
	check(not Capture.ready(null), "scene replacement")
	host.local_player = Node.new()
	host.add_child(host.local_player)
	check(not Capture.ready(host.local_player), "a scene outside the match")
	host.map = Node3D.new()
	host.add_child(host.map)
	check(Capture.ready(host), "training range with no city facades")
	host.free()
