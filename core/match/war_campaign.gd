class_name WarCampaign
extends RefCounted
## The war of armies (the owner's fifth mode, Dec 14: "build the coming-soon mode, with the stories
## inside it"): an invented mercenary army, the Grey Legion, has taken a city; the player's side,
## the Shield Force, takes it back district by district. Each city is a campaign of CHAPTERS
## chapters; a chapter is a control-point fight ("cp") at one of the district's landmarks, the
## chapter's own (CityMap.landmark_index = chapter - 1, a different place each time, never a mosque
## or a church). Win it and the next chapter opens. No real country, army or side is named.
##
## The progress lives in Settings.war_progress as "city:won,city:won" (chapters won per city).

const CHAPTERS := 5
## The setting's separators.
const SEP := ","
const KV := ":"


## The chapters won in each city: {"riyadh": 2, ...}. Bad parts are skipped.
static func parse(progress: String) -> Dictionary:
	var out := {}
	for part in progress.split(SEP, false):
		var kv := part.split(KV)
		if kv.size() != 2 or kv[0].strip_edges() == "" or not kv[1].is_valid_int():
			continue
		out[kv[0].strip_edges()] = clampi(int(kv[1]), 0, CHAPTERS)
	return out


static func dump(won: Dictionary) -> String:
	var keys := won.keys()
	keys.sort()
	var parts: PackedStringArray = []
	for k: String in keys:
		if int(won[k]) > 0:
			parts.append("%s%s%d" % [k, KV, int(won[k])])
	return SEP.join(parts)


## Chapters won in `city` (0..CHAPTERS).
static func won_in(progress: String, city: String) -> int:
	return int(parse(progress).get(city, 0))


## The chapter the city's campaign plays next (1..CHAPTERS; a city taken back replays the last).
static func next_chapter(progress: String, city: String) -> int:
	return mini(won_in(progress, city) + 1, CHAPTERS)


## Whether the whole city has been taken back.
static func liberated(progress: String, city: String) -> bool:
	return won_in(progress, city) >= CHAPTERS


## The progress after winning `chapter` in `city`: only the next chapter in line moves it on (a
## replayed chapter changes nothing).
static func after_win(progress: String, city: String, chapter: int) -> String:
	var won := parse(progress)
	if chapter == int(won.get(city, 0)) + 1 and chapter <= CHAPTERS:
		won[city] = chapter
	return dump(won)


## The chapter's title and its story, by key (localization/strings.csv); the story takes {city}.
static func title_key(chapter: int) -> String:
	return "war.chapter_title.%d" % clampi(chapter, 1, CHAPTERS)


static func story_key(chapter: int) -> String:
	return "war.chapter_story.%d" % clampi(chapter, 1, CHAPTERS)


## The landmark a chapter is fought at (CityMap.landmark_index).
static func landmark_index(chapter: int) -> int:
	return clampi(chapter, 1, CHAPTERS) - 1
