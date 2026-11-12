extends SceneTree
## Writes Compact's bytes of tests/data/compact_state.gd's STATE to unreal/RulesTests/data/compact_state.bin,
## the fixture the Unreal rules' WowNet test reads (the same bytes from both):
##   godot --headless --path . --script res://tools/compact_fixture.gd


func _init() -> void:
	var t: GDScript = load("res://tests/data/compact_state.gd")
	var bytes := Compact.pack(t.STATE)
	var f := FileAccess.open("res://unreal/RulesTests/data/compact_state.bin", FileAccess.WRITE)
	f.store_buffer(bytes)
	f.close()
	print("compact fixture: %d bytes" % bytes.size())
	quit()
