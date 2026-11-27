extends TestCase
## The heirloom (Lineage, docs/IDEAS.md 4): who may retire, what he leaves, what his heir starts
## with, each step once, and the line kept through saves.


func _warrior(name: String, c: BalanceConfig) -> CharacterData:
	return CharacterData.create(name, CharacterData.default_appearance(), CharacterData.default_attributes(c), c, 0)


## A warrior born `age` years before day 0 (so he is that old on day 0).
func _aged(name: String, age: int, c: BalanceConfig) -> CharacterData:
	var ch := _warrior(name, c)
	ch.birth_day = -age * c.days_per_year
	ch.last_birthday_age = age
	return ch


func test_retires_once_old_enough() -> void:
	var c := cfg()
	var young := _aged("Rashid", c.retire_age - 1, c)
	check(Lineage.can_retire(young, c, 0) == "lineage.err_young" and Lineage.retire(young, c, 0, "dmr").is_empty() and young.retired_day < 0, "at %d: not yet" % (c.retire_age - 1))
	var old := _aged("Rashid", c.retire_age + 2, c)
	old.stats["kills"] = 312.0
	old.stats["matches"] = 57.0
	old.skills["marksmanship"] = 88.0
	var rec := Lineage.retire(old, c, 0, "dmr")
	check(not rec.is_empty() and old.retired_day == 0, "at %d: he retires" % (c.retire_age + 2))
	check(rec["name"] == "Rashid" and rec["weapon"] == "dmr" and rec["kills"] == 312 and rec["years"] == c.retire_age + 2 - c.start_age, "his record: name, weapon, kills, years served (%s)" % rec)
	var again := Lineage.retire(old, c, 30, "rifle")
	var retired_notes := old.history.filter(func(e: Dictionary) -> bool: return e["event"] == "history.retired").size()
	check(again == rec and again["weapon"] == "dmr" and retired_notes == 1, "retiring again: the same heirloom, noted once")


func test_the_heir_learns_a_little_from_his_teacher() -> void:
	var c := cfg()
	var teacher := _aged("Rashid", c.retire_age, c)
	teacher.skills["marksmanship"] = 88.0
	teacher.skills["tactics"] = 100.0
	teacher.skills["melee"] = 95.0
	Lineage.retire(teacher, c, 0, "dmr")
	var heir := _warrior("Hamad", c)
	check(Lineage.inherit(heir, teacher, c, 0), "the heir takes it")
	var m: float = heir.skills["marksmanship"]
	var t: float = heir.skills["tactics"]
	check(is_equal_approx(m, c.skill_start + (88.0 - c.skill_start) * c.heir_skill_share), "marksmanship: a share of what his teacher gained (%.1f)" % m)
	check(is_equal_approx(t, c.skill_start + c.heir_skill_max), "tactics: at most heir_skill_max more (%.1f)" % t)
	check(is_equal_approx(heir.skills["melee"], c.skill_start), "not the skills he does not teach")
	check(heir.age_on_day(0, c) == c.start_age, "he starts at %d as anyone" % c.start_age)
	check(not Lineage.inherit(heir, teacher, c, 5) and is_equal_approx(heir.skills["marksmanship"], m), "a second time: nothing more (no duplicate, no double start)")
	check(heir.heirlooms.size() == 1 and Lineage.heirloom_for(heir, "dmr")["name"] == "Rashid", "the weapon is his teacher's, engraved")
	var serving := _aged("Badr", 30, c)
	check(not Lineage.inherit(_warrior("Saqr", c), serving, c, 0), "nothing from one still serving")


func test_the_line_goes_down_the_generations() -> void:
	var c := cfg()
	var first := _aged("Rashid", c.retire_age, c)
	Lineage.retire(first, c, 0, "rifle")
	var second := _warrior("Hamad", c)
	Lineage.inherit(second, first, c, 0)
	second.birth_day = -c.retire_age * c.days_per_year
	Lineage.retire(second, c, 0, "dmr")
	var third := _warrior("Zayed", c)
	Lineage.inherit(third, second, c, 0)
	check(third.heirlooms.size() == 2 and third.lineage.size() == 2, "two heirlooms and two before him")
	check(third.lineage[0]["name"] == "Rashid" and third.lineage[1]["name"] == "Hamad", "his line in order, his teacher last")
	check(Lineage.heirloom_for(third, "rifle")["name"] == "Rashid" and Lineage.heirloom_for(third, "dmr")["name"] == "Hamad", "each weapon with its own engraving")
	var e := Lineage.engraving(Lineage.heirloom_for(third, "dmr"))
	check(e["name"] == "Hamad" and e["years"] == c.retire_age - c.start_age and e["year"] == 1, "the engraving: name, years, year (%s)" % e)


func test_the_line_survives_a_save() -> void:
	var c := cfg()
	var teacher := _aged("Rashid", c.retire_age, c)
	teacher.stats["kills"] = 40.0
	Lineage.retire(teacher, c, 0, "dmr")
	var heir := _warrior("Hamad", c)
	Lineage.inherit(heir, teacher, c, 0)
	var d: Dictionary = JSON.parse_string(JSON.stringify(heir.to_dict()))
	var back := CharacterData.from_dict(d, c)
	check(back != null and back.heirlooms.size() == 1 and back.heirlooms[0]["kills"] == 40 and back.lineage[0]["name"] == "Rashid", "heirlooms and line come back from a save")
	var t: Dictionary = JSON.parse_string(JSON.stringify(teacher.to_dict()))
	var tb := CharacterData.from_dict(t, c)
	check(tb.retired_day == 0 and tb.retired_heirloom["id"] == "heirloom:" + teacher.id, "a retired warrior stays retired, his heirloom with him")
	# A hand-edited save: the same heirloom twice, a teacher's skill past the cap, a bad name.
	d["heirlooms"] = [d["heirlooms"][0], d["heirlooms"][0], {"id": "x", "name": "!!"}]
	d["heirlooms"][0]["skills"]["marksmanship"] = 999.0
	var edited := CharacterData.from_dict(d, c)
	check(edited.heirlooms.size() == 1 and float(edited.heirlooms[0]["skills"]["marksmanship"]) <= c.skill_cap, "one copy each, skills capped, bad names dropped")


func test_older_saves_take_the_line() -> void:
	var c := cfg()
	var d := _warrior("Rashid", c).to_dict()
	for k in ["retired_day", "retired_heirloom", "heirlooms", "lineage"]:
		d.erase(k)
	var m: Variant = SaveMigrations.migrate({"character": d}, 3)
	check(m is Dictionary, "a v3 save migrates to v%d" % CharacterData.SCHEMA_VERSION)
	var ch := CharacterData.from_dict(m["character"], c)
	check(ch != null and ch.retired_day == -1 and ch.heirlooms.is_empty() and ch.lineage.is_empty(), "serving, nothing handed down")
