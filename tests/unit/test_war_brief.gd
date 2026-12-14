extends TestCase
## The war chapter's briefing (part 44; the owner, Dec 14: the war mode's stories): on the loading
## screen a card with the chapter's number and name, the five bars, its story and its objective;
## on arrival a corner card with the chapter, where, and the objective.


func test_every_chapter_has_its_words() -> void:
	for n in range(1, WarCampaign.CHAPTERS + 1):
		var parts := WarBriefCard.title_parts(n)
		check(parts.size() == 2 and parts[0] != "" and parts[1] != "", "chapter %d: a number and a name" % n)
		var goal := WarBriefCard.goal_key(n)
		check(TranslationServer.translate(goal) != goal, "chapter %d: an objective" % n)
	check(WarBriefCard.goal_key(9) == "war.goal.%d" % WarCampaign.CHAPTERS, "past the last: the last")


func test_card_says_it_all() -> void:
	var card := WarBriefCard.make("Riyadh", 3, 2)
	var story := card.find_child("Story", true, false) as Label
	var goal := card.find_child("Goal", true, false) as Label
	var title := card.find_child("Title", true, false) as Label
	check(story != null and story.text.length() > 20, "the chapter's story")
	check(goal != null and TranslationServer.translate("war.goal.3") in goal.text, "the objective in gold")
	check(title != null and title.text == WarBriefCard.title_parts(3)[1], "the chapter's name big")
	var pips := card.find_children("*", "ChapterPips", true, false)
	check(pips.size() == 1 and pips[0].won == 2, "the bars: two won")
	card.free()
	var first := WarBriefCard.make("Riyadh", 1, 0)
	check("Riyadh" in (first.find_child("Story", true, false) as Label).text, "the first story names the city")
	first.free()


func test_loading_screen_carries_it() -> void:
	var v := LoadingView.make("", "Riyadh, Diriyah", "War", {"city": "Riyadh", "chapter": 2, "won": 1})
	check(v.find_children("*", "WarBriefCard", true, false).size() == 1, "the card on the loading screen")
	check(not v._mode.visible, "the line over the place not saying it twice")
	v.free()
	var plain := LoadingView.make("", "Riyadh", "Team")
	check(plain.find_children("*", "WarBriefCard", true, false).is_empty(), "no card for other matches")
	plain.free()


func test_arrival_card() -> void:
	var hud: GDScript = load("res://scenes/range/range_hud.gd")
	var lines: Array = hud.war_lines(4, "Riyadh, Diriyah")
	check(lines.size() == 3, "three lines")
	check(lines[0] == TranslationServer.translate(WarCampaign.title_key(4)), "the chapter first")
	check(lines[1] == "Riyadh, Diriyah", "where")
	check(TranslationServer.translate("war.goal.4") in String(lines[2]), "the objective")
