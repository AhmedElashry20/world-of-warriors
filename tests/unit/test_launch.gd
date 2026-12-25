extends TestCase
## What the first release needs with no store behind it: a report of a problem the player can send, and
## word of a newer version.


func test_versions_in_order() -> void:
	check(UpdateCheck.newer("0.2.0", "0.1.9") and UpdateCheck.newer("0.10", "0.9.5") and UpdateCheck.newer("1", "0.99"), "later versions are later")
	check(not UpdateCheck.newer("0.1.0", "0.1.0") and not UpdateCheck.newer("0.1", "0.1.0") and not UpdateCheck.newer("", "0.1"), "the same or older are not")


func test_reads_the_notice() -> void:
	var n := UpdateCheck.read('{"version":"0.2.0","protocol":41,"page":"https://example.org/w","ar":"جديد"}', "0.1.0", 39)
	check(n.get("version") == "0.2.0" and n.get("page") == "https://example.org/w" and n.get("ar") == "جديد" and n.get("must") == true, "a newer version is told (got %s)" % [n])
	check(UpdateCheck.read('{"version":"0.1.0"}', "0.1.0").is_empty(), "his own version is no news")
	check(UpdateCheck.read("<html>not found</html>", "0.1.0").is_empty() and UpdateCheck.read("", "0.1.0").is_empty() and UpdateCheck.read("[1]", "0.1.0").is_empty(), "anything else is no news")
	check(UpdateCheck.read('{"version":"9","page":"javascript:alert(1)"}', "0.1.0").get("page") == "", "only a secure page is opened")


func test_asks_only_where_told() -> void:
	check(UpdateCheck.address_of(null) == "" and UpdateCheck.address_of({"check": ""}) == "" and UpdateCheck.address_of({"check": "http://x"}) == "", "no address, no question")
	check(FileAccess.file_exists(UpdateCheck.FILE) and JSON.parse_string(FileAccess.get_file_as_string(UpdateCheck.FILE)) is Dictionary, "the file reads")


func test_report_keeps_names_out() -> void:
	var s := ProblemReport.clean("join 192.168.1.44:7777 by سامر in ABCD12 at /home/someone/game/x.gd", ["سامر", "ABCD12", ""])
	check(not s.contains("192.168") and not s.contains("سامر") and not s.contains("ABCD12") and not s.contains("someone"), "nothing of his is in it (got %s)" % s)


func test_report_counts_repeats() -> void:
	check(ProblemReport.tail("a\nb\nb\nb\nc", 9) == "a\nb (x3)\nc", "a line said over and over is counted (got %s)" % ProblemReport.tail("a\nb\nb\nb\nc", 9))
	check(ProblemReport.tail("a\nb\nc", 2) == "b\nc", "the last lines are kept")


func test_a_fall_is_known() -> void:
	ProblemReport.playing({"map": "cairo", "match": "tdm", "mode": "host"})
	ProblemReport.start()
	check(ProblemReport.last_fall.get("map") == "cairo", "a match that never ended is a fall")
	check(ProblemReport.text(39, [], false).contains("ended in: cairo tdm"), "the report says where")
	ProblemReport.playing({"map": "cairo"})
	ProblemReport.away(true)
	ProblemReport.start()
	check(ProblemReport.last_fall.is_empty(), "ended in the background is no fall")
	ProblemReport.playing({"map": "cairo"})
	ProblemReport.away(true)
	ProblemReport.away(false)
	ProblemReport.start()
	check(not ProblemReport.last_fall.is_empty(), "back in front, it is watched again")
	ProblemReport.playing({"map": "cairo"})
	ProblemReport.forget()
	ProblemReport.start()
	check(ProblemReport.last_fall.is_empty(), "left by himself is no fall")


## The opening film's words: each at its own time, the city's name apart from what is said, and none without its
## text in both languages.
func test_the_films_words() -> void:
	var film: GDScript = load("res://scenes/boot/film.gd")
	var words := [{"at": 1.0, "for": 2.0, "who": "", "say": "film.l1"}, {"at": 0.5, "for": 1.0, "place": "film.place_riyadh"}]
	check(film.call("word_at", words, 0.7, false).is_empty() and film.call("word_at", words, 0.7, true).get("place") == "film.place_riyadh", "the city's name alone first")
	check(film.call("word_at", words, 1.2, false).get("say") == "film.l1", "then what is said, over it")
	check(film.call("word_at", words, 3.0, false).is_empty(), "and gone at its end")
	if not FileAccess.file_exists("res://data/story/opening_film.json"):
		return
	var all: Array = JSON.parse_string(FileAccess.get_file_as_string("res://data/story/opening_film.json"))
	check(all.size() >= 8, "the film has its words (got %d)" % all.size())
	var texts := FileAccess.get_file_as_string("res://localization/strings.csv")
	for w: Dictionary in all:
		for k in ["say", "place", "who"]:
			if String(w.get(k, "")) != "":
				check(texts.contains("\n" + String(w[k]) + ","), "%s has its text" % w[k])
