extends TestCase
## The war of armies' campaigns (WarCampaign): chapters won per city, the next one, a city freed.


func test_progress_reads_and_writes() -> void:
	check_eq(WarCampaign.parse("riyadh:2,cairo:1"), {"riyadh": 2, "cairo": 1}, "two cities")
	check_eq(WarCampaign.parse("riyadh:x,:3,cairo:9,bad"), {"cairo": WarCampaign.CHAPTERS}, "bad parts skipped, too many clamped")
	check_eq(WarCampaign.dump({"cairo": 1, "riyadh": 2, "dubai": 0}), "cairo:1,riyadh:2", "sorted, nothing for none won")
	check_eq(WarCampaign.parse(WarCampaign.dump({"amman": 3})), {"amman": 3}, "round trip")


func test_the_next_chapter_opens_only_in_order() -> void:
	check_eq(WarCampaign.next_chapter("", "riyadh"), 1, "a new city starts at chapter 1")
	var p := WarCampaign.after_win("", "riyadh", 1)
	check_eq(WarCampaign.next_chapter(p, "riyadh"), 2, "chapter 1 won: 2 next")
	check_eq(WarCampaign.after_win(p, "riyadh", 1), p, "winning chapter 1 again changes nothing")
	check_eq(WarCampaign.after_win(p, "riyadh", 4), p, "a chapter out of turn changes nothing")
	check_eq(WarCampaign.next_chapter(p, "cairo"), 1, "each city its own campaign")


func test_a_city_is_freed_after_the_last_chapter() -> void:
	var p := ""
	for c in range(1, WarCampaign.CHAPTERS + 1):
		check(not WarCampaign.liberated(p, "beirut"), "not freed before chapter %d" % c)
		p = WarCampaign.after_win(p, "beirut", c)
	check(WarCampaign.liberated(p, "beirut"), "freed after the last")
	check_eq(WarCampaign.next_chapter(p, "beirut"), WarCampaign.CHAPTERS, "a freed city replays its last chapter")


var _strings := FileAccess.get_file_as_string("res://localization/strings.csv")


func test_each_chapter_has_its_own_landmark_and_words() -> void:
	var seen := {}
	for c in range(1, WarCampaign.CHAPTERS + 1):
		seen[WarCampaign.landmark_index(c)] = true
		check(_strings.contains("\n" + WarCampaign.title_key(c) + ","), "chapter %d has a title" % c)
		check(_strings.contains("\n" + WarCampaign.story_key(c) + ","), "chapter %d has a story" % c)
	check_eq(seen.size(), WarCampaign.CHAPTERS, "five different landmarks")
