extends SceneTree
## The game's tunable data written as plain JSON in data/export/, for any engine to read (the
## M5 Pro and Unreal Engine 5: docs/M5_PRO_PLAN.md). Godot keeps its .tres files as the source;
## this writes them out, and tests/unit/test_export.gd fails when an export is out of date.
##   godot --headless --path . --script res://tools/export_neutral.gd
## weapons.json: the four built-in weapons and the owner's catalog (WeaponCatalog), every field;
## balance.json (BalanceConfig), items.json (ItemCatalog), match_rules.json (MatchRules, tdm).
## Maps (data/maps/*.json) and the story (data/story/*.json) are JSON already.

const OUT := "res://data/export/"


func _initialize() -> void:
	DirAccess.make_dir_recursive_absolute(OUT)
	for name: String in documents():
		var f := FileAccess.open(OUT + name + ".json", FileAccess.WRITE)
		f.store_string(JSON.stringify(documents()[name], "\t", true) + "\n")
		print("EXPORT %s.json" % name)
	quit()


## Each export's name and content (also read by the test).
static func documents() -> Dictionary:
	var weapons: Array = []
	for path: String in ["res://data/weapons/rifle.tres", "res://data/weapons/pistol.tres", "res://data/weapons/dmr.tres", "res://data/weapons/shotgun.tres"]:
		weapons.append(fields(load(path)))
	for w: WeaponData in WeaponCatalog.weapons():
		weapons.append(fields(w))
	return {
		"weapons": {"units": "metres, seconds, degrees; damage in health points of 100", "weapons": weapons},
		"balance": fields(load("res://data/balance.tres")),
		"items": fields(load("res://data/items.tres")),
		"match_rules": fields(load("res://data/modes/tdm.tres")),
		"attachments": Attachments.table(),
	}


## A resource's own exported fields (not Resource's), as plain values.
static func fields(r: Resource) -> Dictionary:
	var out := {}
	for p: Dictionary in r.get_property_list():
		if not (int(p["usage"]) & PROPERTY_USAGE_SCRIPT_VARIABLE) or not (int(p["usage"]) & PROPERTY_USAGE_STORAGE):
			continue
		out[p["name"]] = plain(r.get(p["name"]))
	return out


static func plain(v: Variant) -> Variant:
	match typeof(v):
		TYPE_VECTOR2: return [v.x, v.y]
		TYPE_VECTOR3: return [v.x, v.y, v.z]
		TYPE_COLOR: return [v.r, v.g, v.b, v.a]
		TYPE_ARRAY, TYPE_PACKED_FLOAT32_ARRAY, TYPE_PACKED_INT32_ARRAY, TYPE_PACKED_STRING_ARRAY, TYPE_PACKED_VECTOR2_ARRAY:
			var a: Array = []
			for e: Variant in v:
				a.append(plain(e))
			return a
		TYPE_DICTIONARY:
			var d := {}
			for k: Variant in v:
				d[str(k)] = plain(v[k])
			return d
		TYPE_OBJECT:
			if v is Resource and v.resource_path != "":
				return v.resource_path
			return fields(v) if v is Resource else null
	return v
