extends SceneTree
## What attachments cost: AttachmentModel.fit() on a stand-in gun for every combination of the
## attachments (time a fit, nodes and draw calls it leaves), and the rules' lookups that the
## weapon's step makes (Attachments: magazine, kick, aim time, hip spread) a hundred thousand times.
##   godot --headless --path . --script res://tools/attachment_fit_probe.gd -- <out.json> [all]

const FITS := 200
const LOOKUPS := 100000


func _gun() -> Dictionary:
	var root := Node3D.new()
	var barrel := MeshInstance3D.new()
	var b := BoxMesh.new()
	b.size = Vector3(0.04, 0.06, 0.8)
	barrel.mesh = b
	barrel.position = Vector3(0, 0, -0.1)
	root.add_child(barrel)
	var mag := Node3D.new()
	mag.position = Vector3(0, -0.03, 0.05)
	root.add_child(mag)
	var box := MeshInstance3D.new()
	var mb := BoxMesh.new()
	mb.size = Vector3(0.025, 0.18, 0.05)
	box.mesh = mb
	box.position = Vector3(0, -0.09, 0)
	mag.add_child(box)
	return {"root": root, "mag": mag, "muzzle": Vector3(0, 0, -0.5), "fore": Vector3(0, -0.05, -0.25)}


func _calls(n: Node) -> int:
	var c := 0
	for mi: MeshInstance3D in n.find_children("*", "MeshInstance3D", true, false):
		c += mi.mesh.get_surface_count()
	return c


func _initialize() -> void:
	var out := "/tmp/attachment_fit.json"
	var args := OS.get_cmdline_user_args()
	if args.size() > 0:
		out = args[0]
	var combos: Array = []
	# The four attachments of before (so a run before and after compare the same combinations);
	# "all" as the second argument: every attachment there is now (Attachments.BITS).
	var bits: Array = [1, 2, 4, 8]
	if args.size() > 1 and args[1] == "all":
		bits = Array(Attachments.BITS)
	var every := 0
	for b: int in bits:
		every |= b
	var g := _gun()
	var root: Node3D = g["root"]
	var bare_nodes := root.find_children("*", "", true, false).size()
	var bare_calls := _calls(root)
	var total_us := 0
	var worst_nodes := 0
	var worst_calls := 0
	for mods in range(every + 1):
		if mods & ~every:
			continue
		if mods & 1 and mods & 2:
			continue
		var t := Time.get_ticks_usec()
		for i in FITS:
			AttachmentModel.fit(root, mods, g)
		var us := Time.get_ticks_usec() - t
		total_us += us
		var nodes := root.find_children("*", "", true, false).size() - bare_nodes
		var calls := _calls(root) - bare_calls
		worst_nodes = maxi(worst_nodes, nodes)
		worst_calls = maxi(worst_calls, calls)
		combos.append({"mods": mods, "fit_us": float(us) / FITS, "nodes_added": nodes, "draw_calls_added": calls})
	root.free()
	var t := Time.get_ticks_usec()
	var sink := 0.0
	for i in LOOKUPS:
		var m := i & every
		sink += Attachments.kick_up(m) + Attachments.kick_side(m) + Attachments.magazine(30, m)
	var look_us := Time.get_ticks_usec() - t
	var res := {"combos": combos, "fit_us_mean": float(total_us) / (FITS * combos.size()),
		"worst_nodes_added": worst_nodes, "worst_draw_calls_added": worst_calls,
		"lookup_ns_each": float(look_us) * 1000.0 / LOOKUPS, "sink": sink}
	var f := FileAccess.open(out, FileAccess.WRITE)
	f.store_string(JSON.stringify(res, " "))
	print(JSON.stringify({"fit_us_mean": res["fit_us_mean"], "worst_nodes": worst_nodes, "worst_calls": worst_calls, "lookup_ns": res["lookup_ns_each"]}))
	quit()
