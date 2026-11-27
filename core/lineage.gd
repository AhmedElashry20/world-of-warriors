class_name Lineage
extends RefCounted
## The heirloom (docs/IDEAS.md 4; the owner, Nov 27: "a game of imagination with something new"):
## a warrior who has served long enough (BalanceConfig.retire_age) may retire; his record becomes
## an heirloom, his weapon with it engraved: his name, the years he served, his kills, the year.
## His heir starts at 18 as anyone, with a little of what his teacher learned (heir_skill_share of
## what he gained in HEIR_SKILLS, at most heir_skill_max each), the heirloom and the line before
## him. Players keep a lineage, not one character.
##
## Pure rules on CharacterData, no scene tree: an online server can run them as they are. Each
## step is safe to repeat: retiring again gives the same heirloom; an heir takes it once.

const HEIR_SKILLS: Array[String] = ["marksmanship", "tactics"]
const MAX_HEIRLOOMS := 12
const MAX_ANCESTORS := 12


## "" when `ch` may retire on `day` (or already has), else why not (a localization key).
static func can_retire(ch: CharacterData, cfg: BalanceConfig, day: int) -> String:
	if ch.retired_day >= 0:
		return ""
	if ch.age_on_day(day, cfg) < cfg.retire_age:
		return "lineage.err_young"
	return ""


## Retires `ch` on `day`, carrying `weapon_id`: his heirloom record, the same one if he has
## already retired; {} if he may not.
static func retire(ch: CharacterData, cfg: BalanceConfig, day: int, weapon_id: String) -> Dictionary:
	if ch.retired_day >= 0 and not ch.retired_heirloom.is_empty():
		return ch.retired_heirloom
	if can_retire(ch, cfg, day) != "":
		return {}
	var skills := {}
	for key in HEIR_SKILLS:
		skills[key] = float(ch.skills.get(key, cfg.skill_start))
	var rec := {
		"id": "heirloom:" + ch.id,
		"from": ch.id,
		"name": ch.display_name,
		"weapon": weapon_id,
		"years": maxi(0, ch.age_on_day(day, cfg) - cfg.start_age),
		"kills": int(ch.stats.get("kills", 0.0)),
		"matches": int(ch.stats.get("matches", 0.0)),
		"level": ch.level,
		"year": floori(float(day) / cfg.days_per_year) + 1,
		"skills": skills,
	}
	ch.retired_day = day
	ch.retired_heirloom = clean_heirloom(rec, cfg)
	ch.add_history(day, "history.retired", {"years": rec["years"]})
	return ch.retired_heirloom


## What a teacher's record gives his heir: per skill, points to add.
static func heir_bonus(rec: Dictionary, cfg: BalanceConfig) -> Dictionary:
	var out := {}
	var sk: Dictionary = rec.get("skills", {})
	for key in HEIR_SKILLS:
		out[key] = clampf((float(sk.get(key, cfg.skill_start)) - cfg.skill_start) * cfg.heir_skill_share, 0.0, cfg.heir_skill_max)
	return out


## Makes the new warrior `heir` the heir of the retired `teacher`, once: his teacher's skills'
## share, the heirloom (and those his teacher had), the line. False when there is nothing to hand
## down or he already has it.
static func inherit(heir: CharacterData, teacher: CharacterData, cfg: BalanceConfig, day: int) -> bool:
	var rec := teacher.retired_heirloom
	if rec.is_empty() or heir.id == teacher.id:
		return false
	if heir.heirlooms.any(func(h: Dictionary) -> bool: return h["id"] == rec["id"]):
		return false
	var bonus := heir_bonus(rec, cfg)
	for key in bonus:
		heir.skills[key] = minf(cfg.skill_cap, float(heir.skills.get(key, cfg.skill_start)) + float(bonus[key]))
	for h: Dictionary in teacher.heirlooms + [rec]:
		if not heir.heirlooms.any(func(o: Dictionary) -> bool: return o["id"] == h["id"]):
			heir.heirlooms.append(h.duplicate(true))
	heir.heirlooms = heir.heirlooms.slice(-MAX_HEIRLOOMS)
	heir.lineage = teacher.lineage.duplicate(true)
	heir.lineage.append({"name": teacher.display_name, "years": rec["years"], "kills": rec["kills"]})
	heir.lineage = heir.lineage.slice(-MAX_ANCESTORS)
	heir.add_history(day, "history.heir_of", {"name": teacher.display_name})
	return true


## The engraving on an heirloom's stock: Loc.fmt("lineage.engraving", engraving(rec)).
static func engraving(rec: Dictionary) -> Dictionary:
	return {"name": rec.get("name", ""), "years": int(rec.get("years", 0)), "kills": int(rec.get("kills", 0)), "year": int(rec.get("year", 1))}


## The heirloom his weapon is, if `weapon_id` is one he was handed down (the newest), else {}.
static func heirloom_for(ch: CharacterData, weapon_id: String) -> Dictionary:
	for i in range(ch.heirlooms.size() - 1, -1, -1):
		if ch.heirlooms[i].get("weapon", "") == weapon_id:
			return ch.heirlooms[i]
	return {}


## A record as saved, checked: a hand-edited save cannot give a teacher a better skill than the
## cap or a name the rules refuse. {} when it is not one.
static func clean_heirloom(d: Variant, cfg: BalanceConfig) -> Dictionary:
	if not (d is Dictionary):
		return {}
	var id: Variant = d.get("id")
	var nm: Variant = d.get("name")
	if not (id is String) or (id as String).length() > 80 or not (nm is String) or NameRules.validate(nm) != "":
		return {}
	var weapon := String(d.get("weapon", "")) if d.get("weapon") is String else ""
	if weapon.length() > 32 or not weapon.is_valid_ascii_identifier() and weapon != "":
		weapon = ""
	var skills := {}
	var sk: Variant = d.get("skills", {})
	for key in HEIR_SKILLS:
		var v: Variant = sk.get(key, cfg.skill_start) if sk is Dictionary else cfg.skill_start
		skills[key] = clampf(float(v), 0.0, cfg.skill_cap) if (v is float or v is int) else cfg.skill_start
	return {
		"id": id, "from": String(d.get("from", "")) if d.get("from") is String else "", "name": nm, "weapon": weapon,
		"years": clampi(_int(d.get("years")), 0, 200), "kills": clampi(_int(d.get("kills")), 0, 10000000),
		"matches": clampi(_int(d.get("matches")), 0, 10000000), "level": clampi(_int(d.get("level")), 1, cfg.max_level),
		"year": clampi(_int(d.get("year")), 1, 100000), "skills": skills,
	}


static func clean_ancestor(d: Variant) -> Dictionary:
	if not (d is Dictionary) or not (d.get("name") is String) or NameRules.validate(d["name"]) != "":
		return {}
	return {"name": d["name"], "years": clampi(_int(d.get("years")), 0, 200), "kills": clampi(_int(d.get("kills")), 0, 10000000)}


static func _int(v: Variant) -> int:
	return int(v) if (v is float or v is int) and is_finite(float(v)) else 0
