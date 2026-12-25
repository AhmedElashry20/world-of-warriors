extends TestCase
## The lessons in play (Lessons): said when of use, one at a time, gone for good once done.


func test_the_training_ground_in_order() -> void:
	var l := Lessons.new()
	l.tick(0.1, {"warming": true})
	check_eq(l.now, "look", "first to look round")
	check_eq(l.tick(0.1, {"warming": true, "looked": true}), "", "not gone before it can be read")
	check_eq(l.tick(Lessons.LEAST, {"warming": true, "looked": true}), "look", "then learnt")
	check(l.praise > 0.0, "and praised")
	l.tick(Lessons.PRAISE + 0.1, {"warming": true})
	l.tick(Lessons.REST + 0.1, {"warming": true})
	check_eq(l.now, "move", "then to move")
	l.tick(60.0, {"warming": true})
	check_eq(l.now, "move", "which waits for as long as it takes there")


func test_known_ones_are_not_said() -> void:
	var l := Lessons.new("look,move,shoot")
	l.tick(1.0, {"warming": true})
	check_eq(l.now, "", "a player who has done them is told nothing")
	check_eq(l.known(), "look,move,shoot", "what is known is kept")
	check_eq(l.tick(1.0, {"hurt": true, "healing": true}), "heal", "one done unasked is learnt")
	check_eq(l.now, "", "and never said")


func test_unheeded() -> void:
	var l := Lessons.new()
	for i in 6:
		l.tick(1.0, {"gun_low": true})
		l.tick(Lessons.MOST + 1.0, {"gun_low": true})
		l.tick(Lessons.REST + 0.1, {})
	l.tick(1.0, {"gun_low": true})
	check_eq(l.now, "", "one never heeded is not said for ever")


func test_no_longer_of_use() -> void:
	var l := Lessons.new()
	l.tick(1.0, {"hurt": true})
	check_eq(l.now, "heal", "hurt: told to heal")
	l.tick(1.0, {})
	check_eq(l.now, "", "no longer hurt: gone")
	check(not l.learnt.has("heal"), "but not learnt")


func test_every_lesson_has_its_words() -> void:
	for l: Array in Lessons.ALL:
		for how in ["touch", "keys"]:
			var key := "lesson.%s_%s" % [l[0], how]
			for lang in ["ar", "en"]:
				var t := TranslationServer.get_translation_object(lang)
				check(t != null and String(t.get_message(key)) != "", "%s in %s" % [key, lang])
	for mode in ["tdm", "kc", "dom", "hp", "cp", "case"]:
		check(String(TranslationServer.get_translation_object("ar").get_message("aim." + mode)).contains("{n}"), "what %s is won by" % mode)
