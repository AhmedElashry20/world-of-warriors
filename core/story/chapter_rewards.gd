extends RefCounted
## Stable local cosmetic awards. Membership is explicit so a new mission can't revoke an award.
const FRAMES := [
	["lantern", "فانوس الديرة", "Dirah Lantern", "ffd787", "70312b", 6, false],
	["atlas", "نجمة الأطلس", "Atlas Star", "bfe7ff", "263f78", 7, false],
	["tide", "مدّ الخور", "Creek Tide", "75ffe6", "133b50", 8, false],
	["horizon", "أفق المدن", "City Horizon", "ffe1ae", "532a67", 9, false]
]
const MISSIONS := [
	["m1_dirah_sunset","m2_cairo_dawn","m3_jeddah_noon","m4_damascus_dusk"],
	["m5_baghdad_night","m6_tripoli_morning","m7_algiers_rain","m8_riyadh_tower"],
	["m9_beirut_noon","m10_khartoum_sunset","m11_amman_rain","m12_deira_night"],
	["m13_olaya_morning","m14_hamra_noon","m15_abudhabi_sunset","m16_dubai_rain"]
]

static func slot(id: String) -> int:
	for i in FRAMES.size():
		if FRAMES[i][0] == id:
			return i
	return -1

static func count_done(i: int, csv: String) -> int:
	var done := csv.split(",", false)
	var n := 0
	for mission in MISSIONS[i]:
		if mission in done:
			n += 1
	return n

static func unlocked(i: int, csv: String) -> bool:
	return i >= 0 and i < MISSIONS.size() and count_done(i,csv) == MISSIONS[i].size()

static func result(mission: String, before: String, ar: bool) -> String:
	if mission in before.split(",",false):
		return ""
	for i in MISSIONS.size():
		if mission not in MISSIONS[i]:
			continue
		var n := count_done(i,before) + 1
		var name_text: String = FRAMES[i][1 if ar else 2]
		if n == MISSIONS[i].size():
			return ("فتحت إطار %s في المتجر" if ar else "Frame unlocked in shop: %s") % name_text
		return ("إطار %s  •  %d / %d" if ar else "%s frame  •  %d / %d") % [name_text,n,MISSIONS[i].size()]
	return ""
