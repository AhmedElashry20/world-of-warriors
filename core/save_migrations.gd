class_name SaveMigrations
extends RefCounted
## Upgrades older save payloads to the current schema, one version step at a time.
## Add a branch here whenever CharacterData.SCHEMA_VERSION is bumped.


static func migrate(payload: Dictionary, from_version: int) -> Variant:
	var v := from_version
	if v < 1:
		return null
	# Example for the future:
	# if v == 1:
	#     payload["character"]["new_field"] = default
	#     v = 2
	return payload if v == CharacterData.SCHEMA_VERSION else null
