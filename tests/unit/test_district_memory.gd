extends TestCase
## The town that remembers (DistrictMemory, docs/IDEAS.md 6): what lowers a quarter, what mends
## it, its mood, and its keeping.


func test_violence_lowers_its_quarter_only() -> void:
	var m := DistrictMemory.new()
	var here := Vector3(30, 0, 40)
	var next_door := Vector3(130, 0, 40)
	check(m.standing_at(here) == DistrictMemory.START and DistrictMemory.mood(m.standing_at(here)) == "calm", "untouched: calm")
	for i in 10:
		m.change(here, DistrictMemory.SHOT)
	m.change(here, DistrictMemory.KILL)
	var v := m.standing_at(here)
	check(is_equal_approx(v, DistrictMemory.START + 10 * DistrictMemory.SHOT + DistrictMemory.KILL), "ten shots and a kill (%.1f)" % v)
	check(m.standing_at(next_door) == DistrictMemory.START, "the next quarter has not seen it")
	m.change(here, DistrictMemory.RAID)
	m.change(here, DistrictMemory.RAID)
	check(DistrictMemory.mood(m.standing_at(here)) == "hostile", "a quarter twice raided turns against you (%.1f)" % m.standing_at(here))
	for i in 100:
		m.change(here, DistrictMemory.RAID)
	check(m.standing_at(here) == DistrictMemory.LOWEST, "never below %.0f" % DistrictMemory.LOWEST)


func test_peace_mends_it_slowly() -> void:
	var m := DistrictMemory.new()
	var here := Vector3(10, 0, 10)
	m.change(here, -40.0)
	m.step(DistrictMemory.PEACE_AFTER - 1.0)
	check(is_equal_approx(m.standing_at(here), DistrictMemory.START - 40.0), "within a minute of it: nothing mends")
	m.step(61.0)
	var v := m.standing_at(here)
	check(v > DistrictMemory.START - 40.0 and v < DistrictMemory.START - 37.0, "then %.0f a minute (%.2f)" % [DistrictMemory.PEACE_RATE, v])
	for i in 200:
		m.step(60.0)
	check(is_equal_approx(m.standing_at(here), DistrictMemory.PEACE_UP_TO), "by itself, up to %.0f" % DistrictMemory.PEACE_UP_TO)
	m.change(here, DistrictMemory.ESCORT)
	m.change(here, DistrictMemory.ESCORT)
	check(DistrictMemory.mood(m.standing_at(here)) == "friendly", "a caravan brought in safely: friendly (%.0f)" % m.standing_at(here))


func test_changes_go_out_once() -> void:
	var m := DistrictMemory.new()
	m.change(Vector3(5, 0, 5), -5.0)
	m.change(Vector3(250, 0, -5), 5.0)
	var c: Array = m.take_changes()
	check((c[0] as PackedInt32Array).size() == 4 and (c[1] as PackedFloat32Array).size() == 2, "two quarters changed")
	check((m.take_changes()[1] as PackedFloat32Array).is_empty(), "then nothing until the next change")
	var client := DistrictMemory.new()
	client.apply(c[0], c[1])
	check(client.standing_at(Vector3(5, 0, 5)) == m.standing_at(Vector3(5, 0, 5)) and client.standing_at(Vector3(250, 0, -5)) == m.standing_at(Vector3(250, 0, -5)), "a client has them as the server")


func test_kept_with_the_world() -> void:
	var m := DistrictMemory.new()
	m.change(Vector3(-120, 0, 30), -33.3)
	m.change(Vector3(220, 0, 330), 12.0)
	var d: Variant = JSON.parse_string(JSON.stringify(m.to_dict("riyadh")))
	var back := DistrictMemory.from_dict(d, "riyadh")
	check(back != null and absf(back.standing_at(Vector3(-120, 0, 30)) - m.standing_at(Vector3(-120, 0, 30))) < 0.01 and back.cells.size() == 2, "saved and loaded")
	check(DistrictMemory.from_dict(d, "cairo") == null, "another town's memory is not this one's")
	d["version"] = DistrictMemory.VERSION + 1
	check(DistrictMemory.from_dict(d, "riyadh") == null, "a newer version is not read")
	var bad := {"version": 1, "map": "riyadh", "cells": {"1,2": 9999.0, "x,y": 3.0, "4,5": "no"}}
	var b := DistrictMemory.from_dict(bad, "riyadh")
	check(b.cells.size() == 1 and b.cells[Vector2i(1, 2)] == DistrictMemory.HIGHEST, "a hand-edited memory: checked and capped")
