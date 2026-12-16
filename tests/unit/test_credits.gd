extends TestCase
## The in-game credits (data/credits.json, from CREDITS.md): every Creative Commons Attribution
## work the game ships is listed there with its author, and the soldier is not credited as MIT.


func _all() -> Array:
	var items: Array = []
	for section: Dictionary in CreditsView.entries():
		for item: Dictionary in section.get("items", []):
			items.append(item)
	return items


func _find(word: String) -> Dictionary:
	for item: Dictionary in _all():
		if word in str(item.get("what", "")):
			return item
	return {}


func test_the_file_reads_and_has_the_sketchfab_works() -> void:
	check(CreditsView.entries().size() >= 5, "data/credits.json reads (%d sections)" % CreditsView.entries().size())
	for pair: Array in [["FP arms", "DJMaesen"], ["Assault rifle M4A1", "bobeer"], ["LMG", "DJMaesen"],
			["Soldier Full Tactical Gear", "DanlyVostok"], ["Military Tactical Backpack", "DanlyVostok"], ["knee pad", "RivierKlee"]]:
		var item := _find(pair[0])
		check(not item.is_empty(), "%s is credited" % pair[0])
		# (The author first; a modified work says so after the name: CC BY, the owner's step 6.)
		check(str(item.get("who", "")).begins_with(pair[1]), "%s by %s (%s)" % [pair[0], pair[1], item.get("who", "")])
		check("Attribution" in str(item.get("licence", "")) or "CC BY" in str(item.get("licence", "")), "%s under CC BY" % pair[0])
	check("متعدّل" in str(_find("Soldier Full Tactical Gear").get("who", "")), "the soldier's body credited as modified")


func test_the_plane_and_the_cars_are_credited() -> void:
	check(not _find("Lockheed C-130 Hercules").is_empty() and "Dave Love" in str(_find("Lockheed C-130 Hercules").get("what", "")), "the plane by Dave Love")
	check(not _find("Generic passenger car pack").is_empty(), "the car pack")


func test_the_soldier_is_not_listed_as_a_rocketbox_avatar() -> void:
	var avatars := _find("Avatars:")
	check(not avatars.is_empty(), "the Rocketbox avatars row is there")
	check(not ("nimr" in str(avatars.get("what", ""))), "nimr is not among the MIT avatars")
