class_name Interactable
extends Area3D
## Generic thing the player can use with E. prompt_fn returns the text or localization key to show
## ("" means nothing to do right now); action_fn receives the player.

var id: String = ""
var prompt_fn: Callable
var action_fn: Callable


static func make(id_: String, shape: Shape3D, prompt: Callable, action: Callable) -> Interactable:
	var a := Interactable.new()
	a.id = id_
	a.prompt_fn = prompt
	a.action_fn = action
	a.monitoring = false
	var col := CollisionShape3D.new()
	col.shape = shape
	a.add_child(col)
	a.add_to_group("interactable")
	return a


func get_interaction_key() -> String:
	return String(prompt_fn.call()) if prompt_fn.is_valid() else ""


func interact(player: Node) -> void:
	if action_fn.is_valid():
		action_fn.call(player)
