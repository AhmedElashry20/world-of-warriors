class_name UIKit
extends RefCounted
## Small constructors for the code-built interface. Text passed as a key is translated
## automatically by Godot; pass translate=false for text that is already formatted.


static func label(text: String, variation: StringName = &"", translate: bool = true) -> Label:
	var l := Label.new()
	l.text = text
	if variation != &"":
		l.theme_type_variation = variation
	if not translate:
		l.auto_translate_mode = Node.AUTO_TRANSLATE_MODE_DISABLED
	return l


static func button(text: String, on_press: Callable, variation: StringName = &"") -> Button:
	var b := Button.new()
	b.text = text
	if variation != &"":
		b.theme_type_variation = variation
	b.pressed.connect(on_press)
	# A click (Kenney's interface sounds, CC0); "Go" and the like (Primary) a confirmation.
	var sound := "confirm" if variation == &"Primary" else "click"
	b.pressed.connect(func() -> void:
		var gs: Node = b.get_tree().root.get_node_or_null("GameState") if b.is_inside_tree() else null
		if gs:
			gs.ui_sound(sound))
	press_feel(b)
	return b


## A press you feel: the button sinks a little under the finger and springs back when let go, as
## the phone shooters' buttons do. (Scale only: the containers place and size it.)
static func press_feel(b: Control, sink := 0.94) -> void:
	b.resized.connect(func() -> void: b.pivot_offset = b.size * 0.5)
	b.pivot_offset = b.size * 0.5
	var tween_to := func(to: float, time: float, spring: bool) -> void:
		if not b.is_inside_tree():
			return
		var old: Tween = b.get_meta(&"press_tween", null)
		if old and old.is_valid():
			old.kill()
		var t := b.create_tween()
		if spring:
			t.set_trans(Tween.TRANS_BACK).set_ease(Tween.EASE_OUT)
		else:
			t.set_trans(Tween.TRANS_QUAD).set_ease(Tween.EASE_OUT)
		t.tween_property(b, "scale", Vector2.ONE * to, time)
		b.set_meta(&"press_tween", t)
	if b is BaseButton:
		(b as BaseButton).button_down.connect(func() -> void: tween_to.call(sink, 0.07, false))
		(b as BaseButton).button_up.connect(func() -> void: tween_to.call(1.0, 0.22, true))


## A panel coming in: fades up from clear and rises a few pixels, quickly (0.2 s).
static func fade_in(c: CanvasItem, rise := 14.0) -> void:
	if not c.is_inside_tree():
		return
	c.modulate.a = 0.0
	var t := c.create_tween().set_parallel(true).set_trans(Tween.TRANS_CUBIC).set_ease(Tween.EASE_OUT)
	t.tween_property(c, "modulate:a", 1.0, 0.2)
	if c is Control and rise > 0.0 and not (c.get_parent() is Container):
		var ctl := c as Control
		var y := ctl.position.y
		ctl.position.y = y + rise
		t.tween_property(ctl, "position:y", y, 0.22)


static func vbox(sep: int = 10) -> VBoxContainer:
	var v := VBoxContainer.new()
	v.add_theme_constant_override("separation", sep)
	return v


static func hbox(sep: int = 10) -> HBoxContainer:
	var h := HBoxContainer.new()
	h.add_theme_constant_override("separation", sep)
	return h


static func margin(left: int, top: int = -1, right: int = -1, bottom: int = -1) -> MarginContainer:
	var m := MarginContainer.new()
	m.add_theme_constant_override("margin_left", left)
	m.add_theme_constant_override("margin_top", top if top >= 0 else left)
	m.add_theme_constant_override("margin_right", right if right >= 0 else left)
	m.add_theme_constant_override("margin_bottom", bottom if bottom >= 0 else (top if top >= 0 else left))
	return m


static func panel(variation: StringName = &"") -> PanelContainer:
	var p := PanelContainer.new()
	if variation != &"":
		p.theme_type_variation = variation
	return p


static func spacer() -> Control:
	var c := Control.new()
	c.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	c.size_flags_vertical = Control.SIZE_EXPAND_FILL
	c.mouse_filter = Control.MOUSE_FILTER_IGNORE
	return c


static func bar(color: Color, height: float = 8.0, max_value: float = 100.0) -> ProgressBar:
	var b := ProgressBar.new()
	b.show_percentage = false
	b.max_value = max_value
	b.custom_minimum_size = Vector2(0, height)
	b.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	b.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	b.add_theme_stylebox_override("fill", UITheme.box(color, Color.TRANSPARENT, 2, 0))
	return b


static func full_rect(c: Control) -> Control:
	c.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	return c


static var _used := {}


## The part of a picture that is not clear (its whole when it has no clear edge or can't be read),
## with 2 px of air, once a picture.
static func used_rect(tex: Texture2D) -> Rect2:
	var key := tex.get_rid()
	if not _used.has(key):
		var whole := Rect2(Vector2.ZERO, tex.get_size())
		var img := tex.get_image()
		if img and not img.is_compressed() and img.detect_alpha() != Image.ALPHA_NONE:
			var used := img.get_used_rect()
			if used.size.x > 0 and used.size.y > 0:
				whole = Rect2(used).grow(2.0).intersection(whole)
		_used[key] = whole
	return _used[key]


## An icon cut to a square round its drawn part, so icons drawn small or large inside the same
## canvas come out the same size on a button (a microphone drawn in a third of its square showed as
## a speck beside the others).
static func trimmed(tex: Texture2D) -> Texture2D:
	if tex == null:
		return null
	var r := used_rect(tex)
	var side := maxf(r.size.x, r.size.y)
	var sq := Rect2(r.get_center() - Vector2(side, side) * 0.5, Vector2(side, side))
	# (Kept inside the picture: a tall icon near its edge is moved in rather than cut.)
	var whole := Rect2(Vector2.ZERO, tex.get_size())
	sq.position = sq.position.clamp(Vector2.ZERO, whole.size - sq.size.min(whole.size))
	var at := AtlasTexture.new()
	at.atlas = tex
	at.region = sq.intersection(whole)
	return at
