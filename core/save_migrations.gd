class_name SaveMigrations
extends RefCounted
## Upgrades older save payloads to the current schema, one version step at a time.
## Add a branch here whenever CharacterData.SCHEMA_VERSION is bumped.


static func migrate(payload: Dictionary, from_version: int) -> Variant:
	var v := from_version
	if v < 1:
		return null
	if v == 1:
		# v2 added hunger, thirst, supplies and the water flask. Older characters start satisfied
		# with the standard starter supplies and a full flask.
		var ch: Variant = payload.get("character")
		if not (ch is Dictionary):
			return null
		ch["hunger"] = 100.0
		ch["thirst"] = 100.0
		ch["supplies"] = CharacterData.STARTER_SUPPLIES.duplicate()
		ch["flask_ml"] = 1000.0
		v = 2
	if v == 2:
		# v3 moved attributes from a 35-65 scale to the 1-20 scale and replaced the skills
		# (melee, ranged, defense) with melee, marksmanship, tactics and fitness. Attributes
		# scale so 50 becomes 6 (the average of a new character); every level already earned
		# becomes an unspent attribute point.
		var ch: Variant = payload.get("character")
		if not (ch is Dictionary) or not (ch.get("attributes") is Dictionary) or not (ch.get("skills") is Dictionary):
			return null
		var attrs: Dictionary = ch["attributes"]
		for k in attrs:
			if attrs[k] is float or attrs[k] is int:
				attrs[k] = clampf(roundf(float(attrs[k]) / 50.0 * 6.0), 1.0, 20.0)
		var old: Dictionary = ch["skills"]
		ch["skills"] = {
			"melee": old.get("melee", 50.0),
			"marksmanship": old.get("ranged", 50.0),
			"tactics": old.get("defense", 50.0),
			"fitness": 50.0,
		}
		var level: Variant = ch.get("level", 1)
		ch["free_points"] = maxi(0, int(level) - 1) if (level is int or level is float) else 0
		var stats: Variant = ch.get("stats")
		if stats is Dictionary:
			stats.erase("training_this_year")
		v = 3
	if v == 3:
		# v4 added the lineage (the heirloom, docs/IDEAS.md 4): serving, nothing handed down yet;
		# the kills and matches counted from now.
		var ch: Variant = payload.get("character")
		if not (ch is Dictionary):
			return null
		ch["retired_day"] = -1
		ch["retired_heirloom"] = {}
		ch["heirlooms"] = []
		ch["lineage"] = []
		v = 4
	return payload if v == CharacterData.SCHEMA_VERSION else null
