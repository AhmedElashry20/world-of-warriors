extends TestCase
## The loading screens (the owner, Dec 14): the city's picture over the whole screen, a thin line
## along the bottom that fills and never goes back, no words about loading, the game's logo cut
## out, and no videos.


func test_city_picture() -> void:
	check(LoadingView.picture_for("riyadh") == OwnerArt.MAP["riyadh"], "a city with the owner's picture shows it")
	check(LoadingView.picture_for("amman") == OwnerArt.DIR + "map_amman.jpg", "a city without one shows our render of it, not the general picture")
	for map: String in CityMap.CITIES:
		var pic := LoadingView.picture_for(map)
		check(pic != OwnerArt.LOADING and ResourceLoader.exists(pic), "%s has a picture of its own (%s)" % [map, pic])
	check(LoadingView.picture_for("riyadh", OwnerArt.MISSION["cairo"]) == OwnerArt.MISSION["cairo"], "a story mission's own picture first")
	check(LoadingView.picture_for("") == OwnerArt.LOADING, "no place: the general picture")


func test_thin_line_along_the_bottom() -> void:
	var r := LoadingView.bar_rect(Vector2(1600, 720))
	check(r.size.x == 1600.0 and r.end.y == 720.0, "the full width, at the very bottom")
	check(r.size.y >= 3.0 and r.size.y <= 6.0, "thin (%.1f px)" % r.size.y)
	check(LoadingView.bar_rect(Vector2(2400, 1080)).size.y == 6.0, "the same share of a bigger screen")


func test_line_never_goes_back() -> void:
	var shown := 0.0
	for i in 60:
		shown = LoadingView.step(shown, 0.3, 1.0 / 30.0)
	check(shown > 0.25 and shown < 0.4, "it catches up with the load (%.3f)" % shown)
	var before := shown
	shown = LoadingView.step(shown, 0.1, 1.0 / 30.0)
	check(shown >= before, "a smaller number does not take it back")
	# A long step with no news: it creeps on, but never to the end by itself.
	for i in 3000:
		shown = LoadingView.step(shown, 0.3, 1.0 / 30.0)
	check(shown > 0.5 and shown <= LoadingView.CREEP_CAP, "it creeps on and stops short of the end (%.3f)" % shown)
	check(LoadingView.step(0.5, 1.0, 1.0) == 1.0, "done fills it")


func test_no_loading_words() -> void:
	var v := LoadingView.make(OwnerArt.MAP["riyadh"], "الرياض، الديرة", "مباراة فرق")
	var words: Array[String] = []
	for l in v.find_children("*", "Label", true, false):
		words.append((l as Label).text)
	check(words.size() == 2, "the mode and the place only (%s)" % [words])
	for w in words:
		check(not w.contains("تحميل") and not w.to_lower().contains("loading"), "no loading words (%s)" % w)
	check(v.find_child("Picture", true, false) != null, "the city's picture")
	check(v.find_child("Logo", true, false) != null, "the game's logo")
	v.free()
	var csv := FileAccess.get_file_as_string("res://localization/strings.csv")
	check(not csv.contains("range.loading_map"), "the old line \"loading: the city\" is gone")


func test_logo_corner() -> void:
	var size := Vector2(1600, 720)
	var ar := LoadingView.logo_rect(size, true)
	var en := LoadingView.logo_rect(size, false)
	check(ar.end.x > size.x * 0.85 and ar.position.y < 40.0, "in Arabic, the top right")
	check(en.position.x < size.x * 0.15, "in English, the top left")
	check(ar.size.y == 150.0, "150 px tall at 720 (%.0f)" % ar.size.y)


func test_logo_cut_out() -> void:
	for path: String in [OwnerArt.LOGO_GAME, OwnerArt.LOGO_CUT, OwnerArt.LOGO_NAME_AR]:
		var img := (load(path) as Texture2D).get_image()
		if img.is_compressed():
			img.decompress()
		check(img.detect_alpha() != Image.ALPHA_NONE, "%s has a clear background" % path.get_file())
		check(img.get_pixel(1, 1).a < 0.05 and img.get_pixel(img.get_width() - 2, img.get_height() - 2).a < 0.05, "%s: clear corners" % path.get_file())
		check(img.get_pixel(img.get_width() / 2, img.get_height() / 2).a > 0.9 or path == OwnerArt.LOGO_NAME_AR, "%s: solid in the middle" % path.get_file())


## The game opening shows the cities' pictures in turn, the general one first.
func test_opening_pictures() -> void:
	var pics := LoadingView.slideshow()
	check(pics.size() >= 5, "several pictures (%d)" % pics.size())
	check(pics[0] == OwnerArt.LOADING, "the general one first")
	var seen := {}
	for p in pics:
		check(not seen.has(p), "no picture twice (%s)" % p)
		seen[p] = true


## No videos anywhere (the owner, Dec 14): the opening goes to the lobby through the pictures, and
## nothing in the lobby or the splash goes to the video scene.
func test_no_videos() -> void:
	for path: String in ["res://scenes/boot/splash.gd", "res://scenes/main_menu/main_menu.gd", "res://scenes/range/story_hud.gd"]:
		var code := FileAccess.get_file_as_string(path)
		check(not code.contains("GameState.INTRO") and not code.contains("intro_clip"), "%s plays no video" % path.get_file())


func test_lobby_logo() -> void:
	var menu_script: GDScript = load("res://scenes/main_menu/main_menu.gd")
	var ar: HBoxContainer = menu_script.lobby_logo(true)
	check(ar.find_child("Emblem", true, false) is TextureRect, "the emblem")
	check(ar.find_child("Name", true, false) is TextureRect, "the gold Arabic name in Arabic")
	ar.free()
	var en: HBoxContainer = menu_script.lobby_logo(false)
	check(en.find_child("Name", true, false) is Label, "the title in English")
	en.free()
