class_name DistrictMemory
extends RefCounted
## The town that remembers (docs/IDEAS.md 6; the owner, Nov 27: "a game of imagination with
## something new"): each quarter of a town (a CELL-metre square) keeps a standing from -100 (wrecked:
## its people flee, its doors shut) to +100 (it has known peace: its market full). Violence there
## lowers it: a shot fired, a kill, a caravan's guard downed, a caravan raided; a caravan brought
## safely in raises it; and time without violence slowly mends it, up to PEACE_UP_TO.
##
## Engine-neutral rules, owned by the server: it decides every change, keeps them, sends them on,
## and saves them with the world (to_dict, VERSION). Clients only read it.

const VERSION := 1
const CELL := 100.0
## Where a quarter stands before anything has happened there (an ordinary town: calm).
const START := 20.0
const LOWEST := -100.0
const HIGHEST := 100.0
const SHOT := -0.4
const KILL := -6.0
const GUARD := -10.0
const RAID := -30.0
const ESCORT := 15.0
## Seconds without violence before it mends, how fast (a minute), and how far by itself.
const PEACE_AFTER := 60.0
const PEACE_RATE := 2.0
const PEACE_UP_TO := 40.0
## Its mood from its standing (the HUD's words, the townsfolk's ways).
const HOSTILE := -50.0
const WARY := -15.0
const FRIENDLY := 40.0
const MAX_CELLS := 10000

## Quarter (Vector2i) -> standing, for those where something has happened.
var cells := {}
## Quarter -> seconds since its last violence.
var quiet := {}
## Quarters changed since the last take_changes().
var dirty := {}


static func cell_of(p: Vector3) -> Vector2i:
	return Vector2i(floori(p.x / CELL), floori(p.z / CELL))


func standing_at(p: Vector3) -> float:
	return float(cells.get(cell_of(p), START))


static func mood(standing: float) -> String:
	# (A hair's slack: ten shots of -0.4 summed to a hair above the line.)
	if standing <= HOSTILE + 0.001:
		return "hostile"
	if standing <= WARY + 0.001:
		return "wary"
	if standing >= FRIENDLY - 0.001:
		return "friendly"
	return "calm"


## Changes the standing of the quarter at `p` by `amount` (violence when it is a loss: the
## quarter's quiet starts again).
func change(p: Vector3, amount: float) -> void:
	var key := cell_of(p)
	if not cells.has(key) and cells.size() >= MAX_CELLS:
		return
	cells[key] = clampf(float(cells.get(key, START)) + amount, LOWEST, HIGHEST)
	if amount < 0.0:
		quiet[key] = 0.0
	dirty[key] = true


## Time passes: each quarter quiet for PEACE_AFTER seconds mends PEACE_RATE a minute, up to
## PEACE_UP_TO (sent on when it has mended a whole point).
func step(dt: float) -> void:
	for key: Vector2i in cells:
		var q: float = float(quiet.get(key, PEACE_AFTER)) + dt
		quiet[key] = q
		var v: float = cells[key]
		if q >= PEACE_AFTER and v < PEACE_UP_TO:
			var nv := minf(v + PEACE_RATE * dt / 60.0, PEACE_UP_TO)
			cells[key] = nv
			if floori(nv) != floori(v):
				dirty[key] = true


## The quarters changed since the last call, as [keys (x, z pairs), standings], and forgets them.
func take_changes() -> Array:
	var keys := PackedInt32Array()
	var values := PackedFloat32Array()
	for key: Vector2i in dirty:
		keys.append(key.x)
		keys.append(key.y)
		values.append(cells.get(key, START))
	dirty.clear()
	return [keys, values]


## Everything, as take_changes() gives it (for a player joining).
func all() -> Array:
	for key: Vector2i in cells:
		dirty[key] = true
	return take_changes()


## A client: what the server sent.
func apply(keys: PackedInt32Array, values: PackedFloat32Array) -> void:
	for i in mini(keys.size() / 2, values.size()):
		if cells.size() >= MAX_CELLS and not cells.has(Vector2i(keys[i * 2], keys[i * 2 + 1])):
			break
		cells[Vector2i(keys[i * 2], keys[i * 2 + 1])] = clampf(values[i], LOWEST, HIGHEST)


func to_dict(map_name: String) -> Dictionary:
	var out := {}
	for key: Vector2i in cells:
		out["%d,%d" % [key.x, key.y]] = snappedf(cells[key], 0.01)
	return {"version": VERSION, "map": map_name, "cells": out}


## A saved memory for `map_name`, checked; null when it is not one (another map, a newer
## version, not a memory).
static func from_dict(d: Variant, map_name: String) -> DistrictMemory:
	if not (d is Dictionary) or d.get("map") != map_name or not (d.get("cells") is Dictionary):
		return null
	var v: Variant = d.get("version")
	if not (v is int or v is float) or int(v) < 1 or int(v) > VERSION:
		return null
	var m := DistrictMemory.new()
	for k: Variant in d["cells"]:
		var parts := String(k).split(",")
		var val: Variant = d["cells"][k]
		if parts.size() != 2 or not parts[0].is_valid_int() or not parts[1].is_valid_int() or not (val is float or val is int):
			continue
		if m.cells.size() >= MAX_CELLS:
			break
		m.cells[Vector2i(int(parts[0]), int(parts[1]))] = clampf(float(val), LOWEST, HIGHEST)
	return m
