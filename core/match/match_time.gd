class_name MatchTime
## The time of day of a match a player starts from the lobby (the server's own is --wow-time). Until now
## every match but the story's was at noon: the sunset, the lit streets by night and the rain were seen by
## nobody. "any", the first choice, draws one of them, never the same twice running.

const CHOICES: Array[String] = ["any", "morning", "noon", "sunset", "night", "rain"]
## How often each comes when none is chosen, the sunset most: night falls on it (Nightfall).
const DRAW := {"sunset": 4, "noon": 3, "morning": 2, "night": 3, "rain": 1, "night_rain": 1}


static func clean(choice: String) -> String:
	return choice if choice in CHOICES else CHOICES[0]


static func next(choice: String) -> String:
	return CHOICES[(CHOICES.find(clean(choice)) + 1) % CHOICES.size()]


static func name_key(choice: String) -> String:
	return "lobby.time_any" if choice == "any" else "story.card_time." + choice


## The time a match is played at: the one chosen, or one drawn (`roll` 0 to 1) that is not `last`.
static func pick(choice: String, last := "", roll := -1.0) -> String:
	if clean(choice) != "any":
		return choice
	var all := 0
	for t: String in DRAW:
		all += int(DRAW[t]) if t != last else 0
	var left := (randf() if roll < 0.0 else clampf(roll, 0.0, 0.9999)) * all
	for t: String in DRAW:
		if t == last:
			continue
		left -= int(DRAW[t])
		if left < 0.0:
			return t
	return "noon"
