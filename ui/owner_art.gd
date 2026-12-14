class_name OwnerArt
extends RefCounted
## The owner's pictures (assets/ui/art/, made by him with Gemini to the prompts in his list, the
## maker's corner mark taken out by tools/textures/prepare_owner_art.py): the splash's emblem, the
## loading screens, the lobby's mode cards, the story's missions and radio faces.

const DIR := "res://assets/ui/art/"
const LOADING := DIR + "loading_main.jpg"
const LOGO := DIR + "logo_emblem.png"
## The game's logo with a clear background (tools/textures/make_logo.py, Dec 14): the emblem with
## the Arabic name under it; the emblem alone; the Arabic name alone.
const LOGO_GAME := DIR + "logo_game.png"
const LOGO_CUT := DIR + "logo_emblem_cut.png"
const LOGO_NAME_AR := DIR + "logo_name_ar.png"
## A story mission's picture by its city.
const MISSION := {"riyadh": DIR + "mission_dirah.jpg", "cairo": DIR + "mission_cairo.jpg", "jeddah": DIR + "mission_jeddah.jpg"}
## A map's card (the owner's pictures) by the map's name.
const MAP := {"riyadh": DIR + "map_riyadh_dirah.jpg", "jeddah": DIR + "map_jeddah_balad.jpg", "cairo": DIR + "map_cairo_muizz.jpg",
	"damascus": DIR + "map_damascus_old.jpg", "dubai": DIR + "map_dubai_fahidi.jpg", "abudhabi": DIR + "map_abudhabi_hosn.jpg",
	"riyadh_olaya": DIR + "map_riyadh_olaya.jpg", "jeddah_hamra": DIR + "map_jeddah_hamra.jpg", "cairo_downtown": DIR + "map_cairo_downtown.jpg"}
## A lobby card's picture by its mode.
const MODE := {"training": DIR + "mode_training.jpg", "op": DIR + "mode_battle.jpg", "team": DIR + "mode_team.jpg", "case": DIR + "mode_team.jpg",
	"war": DIR + "mode_war.jpg", "story": DIR + "mode_story.jpg"}
## A radio speaker's face by their name key.
const RADIO := {"story.who.salem": DIR + "radio_salem.jpg", "story.who.rashid": DIR + "radio_rashid.jpg",
	"story.who.hana": DIR + "radio_hana.jpg", "story.who.yasser": DIR + "radio_yasser.jpg"}


## A picture filling its parent, cut to cover it (no bars), or null if it is missing.
static func cover(path: String) -> TextureRect:
	if path == "" or not ResourceLoader.exists(path):
		return null
	var t := TextureRect.new()
	t.texture = load(path)
	t.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	t.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_COVERED
	t.mouse_filter = Control.MOUSE_FILTER_IGNORE
	t.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	return t


## A dark band rising from the bottom (so white letters read over a picture): `strength` its
## darkest, at the bottom.
static func shade(strength := 0.85, from_top := false) -> TextureRect:
	var g := Gradient.new()
	g.set_color(0, Color(0, 0, 0, 0.0))
	g.set_color(1, Color(0, 0, 0, strength))
	var gt := GradientTexture2D.new()
	gt.gradient = g
	gt.fill_from = Vector2(0, 1) if from_top else Vector2(0, 0)
	gt.fill_to = Vector2(0, 0) if from_top else Vector2(0, 1)
	var t := TextureRect.new()
	t.texture = gt
	t.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	t.mouse_filter = Control.MOUSE_FILTER_IGNORE
	t.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	return t
