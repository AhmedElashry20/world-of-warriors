extends RefCounted
## One snapshot per visit to the picker. Never modifies the saved CSV.
var unlocked: Array[String] = []
var next_id := ""
var selected := ""
var total := 0
var completed := 0
var cleared: Dictionary = {}

func _init(order: Array, saved: String, previous: String) -> void:
	var done := saved.split(",", false)
	var seen := {}
	for key in order:
		if not key is String or key == "" or seen.has(key):
			continue
		seen[key] = true
		total += 1
		if next_id.is_empty():
			unlocked.append(key)
		if key in done:
			cleared[key] = true
			completed += 1
		elif next_id.is_empty():
			next_id = key
	if previous in unlocked:
		selected = previous
	elif not next_id.is_empty():
		selected = next_id
	elif not unlocked.is_empty():
		selected = unlocked.back()

func caption(ar: bool) -> String:
	var fmt := "المهام المكتملة %d من %d" if ar else "Missions complete  %d / %d"
	return fmt % [completed, total]

func status(id: String, ar: bool) -> String:
	if cleared.has(id):
		return "مكتملة" if ar else "Complete"
	if id == next_id:
		return "التالية" if ar else "Next"
	return "مغلقة" if ar else "Locked"

func progress_row(ar: bool, choose_next: Callable) -> HBoxContainer:
	var row := HBoxContainer.new()
	row.add_theme_constant_override("separation", 12)
	var caption_label := Label.new()
	caption_label.text = caption(ar)
	caption_label.add_theme_color_override("font_color", Color("f2d27a"))
	caption_label.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	row.add_child(caption_label)
	var bar := ProgressBar.new()
	bar.max_value = maxi(total, 1)
	bar.value = completed
	bar.show_percentage = false
	bar.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	bar.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	bar.custom_minimum_size = Vector2(36, 10)
	bar.mouse_filter = Control.MOUSE_FILTER_IGNORE
	for part in ["background", "fill"]:
		var style := StyleBoxFlat.new()
		style.set_corner_radius_all(5)
		style.bg_color = Color("283848") if part == "background" else Color("e2b04a")
		bar.add_theme_stylebox_override(part, style)
	row.add_child(bar)
	if not next_id.is_empty():
		var next_button := Button.new()
		next_button.text = "اختيار التالية" if ar else "Select next"
		next_button.custom_minimum_size.y = 48
		next_button.pressed.connect(choose_next.bind(next_id))
		row.add_child(next_button)
	return row
