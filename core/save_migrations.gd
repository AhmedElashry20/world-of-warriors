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
	return payload if v == CharacterData.SCHEMA_VERSION else null
