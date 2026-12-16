extends VBoxContainer
## Cosmetic only. The offline build never grants a paid entitlement.
signal equipped(id: String)
signal closed
const Journal = preload("res://scenes/archive/echo_journal.gd")
const PATH := "user://city_badges.cfg"
const Rewards = preload("res://core/story/chapter_rewards.gd")
var story_done := ""
const ITEMS := [
	["classic", "الرمال", "Sand", "ffda95", "654423", 0, true],
	["oasis", "الواحة", "Oasis", "87f5ce", "114a4b", 1, true],
	["riyadh", "ليالي الرياض", "Riyadh Nights", "ffd47c", "291f4b", 2, false],
	["cairo", "فجر القاهرة", "Cairo Dawn", "ffae8d", "642544", 3, false],
	["jeddah", "مرجان جدة", "Jeddah Coral", "97eaff", "123058", 4, false],
	["echo", "صدى المدن", "City Echoes", "fff1ad", "15555a", 5, false]
] + Rewards.FRAMES
var ar := true
var initial := "A"
var active := "classic"
var index := 0
var preview: Label
var title_label: Label
var action: Button
var note: Label

class Rim extends Control:
	var ink: Color
	var motif: int
	func _draw() -> void:
		var c := size * 0.5
		var r := minf(c.x,c.y) - 2.0
		if r < 4.0:
			return
		draw_arc(c,r,0,TAU,64,ink,2.0,true)
		if motif == 0:
			return
		if motif >= 6:
			var rays := [8, 5, 12, 10]
			var n: int = rays[motif-6]
			for j in n:
				var axis := Vector2.from_angle(TAU*j/n - PI*0.5)
				var wing := axis.orthogonal()
				var a := c + axis*r*0.80
				if motif == 8:
					draw_arc(a,r*0.15,TAU*j/n-PI,TAU*j/n,10,ink,1.5,true)
				else:
					draw_colored_polygon(PackedVector2Array([c+axis*r*0.98,a+wing*r*0.13,c+axis*r*0.64,a-wing*r*0.13]),ink)
			draw_arc(c,r*0.60,0,TAU,48,ink,1.0,true)
			return
		var count := 4 + 2 * motif
		for i in count:
			var dir := Vector2.from_angle(TAU*i/count - PI*0.5)
			var side := dir.orthogonal()
			var p := c + dir * (r*0.83)
			var k := r * 0.12
			if motif == 4:
				draw_circle(p,k*0.7,ink)
			else:
				draw_colored_polygon(PackedVector2Array([p+dir*k,p+side*k*0.65,p-dir*k,p-side*k*0.65]),ink)
		if motif >= 2:
			draw_arc(c,r*0.65,0,TAU,48,ink,1.0,true)

static func owned(id: String, csv := "") -> bool:
	var chapter := Rewards.slot(id)
	if chapter >= 0:
		return Rewards.unlocked(chapter,csv)
	if id == "echo":
		return Journal.read().earned
	for item in ITEMS:
		if item[0] == id:
			return item[6]
	return false

static func current(path := PATH, csv := "") -> String:
	var cfg := ConfigFile.new()
	if cfg.load(path) == OK:
		var id := str(cfg.get_value("profile","badge","classic"))
		if owned(id,csv):
			return id
	return "classic"

static func save_choice(id: String, path := PATH, csv := "") -> bool:
	if not owned(id,csv):
		return false
	var cfg := ConfigFile.new()
	cfg.set_value("profile","badge",id)
	return cfg.save(path) == OK

static func paint(label: Label, id: String, pixels: int) -> void:
	var item: Array = ITEMS[0]
	for entry in ITEMS:
		if id == entry[0]:
			item = entry
	var style := StyleBoxFlat.new()
	style.bg_color = Color(item[4])
	style.set_corner_radius_all(pixels/2)
	label.add_theme_stylebox_override("normal",style)
	label.add_theme_color_override("font_color",Color(item[3]))
	var rim := label.get_node_or_null("Rim") as Rim
	if not rim:
		rim = Rim.new()
		rim.name = "Rim"
		rim.mouse_filter = Control.MOUSE_FILTER_IGNORE
		label.add_child(rim)
		rim.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	rim.ink = Color(item[3])
	rim.motif = item[5]
	rim.queue_redraw()

func _text(pixels: int) -> Label:
	var label := Label.new()
	label.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	label.add_theme_font_size_override("font_size",pixels)
	add_child(label)
	return label

func _button(parent: Container, caption: String, callback: Callable) -> Button:
	var b := Button.new()
	b.text = caption
	b.custom_minimum_size.y = 48
	b.size_flags_horizontal = SIZE_EXPAND_FILL
	b.pressed.connect(callback)
	parent.add_child(b)
	return b

func _ready() -> void:
	layout_direction = LAYOUT_DIRECTION_RTL if ar else LAYOUT_DIRECTION_LTR
	alignment = BoxContainer.ALIGNMENT_CENTER
	add_theme_constant_override("separation",10)
	active = current(PATH,story_done)
	_text(22).text = "متجر إطارات الملف الشخصي" if ar else "Profile frame shop"
	preview = _text(40)
	preview.text = initial.substr(0,1)
	preview.custom_minimum_size = Vector2(116,116)
	preview.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
	preview.size_flags_horizontal = SIZE_SHRINK_CENTER
	title_label = _text(20)
	title_label.add_theme_color_override("font_color",Color("ffda95"))
	var row := HBoxContainer.new()
	row.add_theme_constant_override("separation",10)
	add_child(row)
	_button(row,"السابق" if ar else "Previous",_move.bind(-1))
	action = _button(row,"",_apply)
	_button(row,"التالي" if ar else "Next",_move.bind(1))
	note = _text(16)
	note.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	_button(self,"رجوع" if ar else "Back",func() -> void: closed.emit())
	for i in ITEMS.size():
		if ITEMS[i][0] == active:
			index = i
	_move(0)

func _move(direction: int) -> void:
	index = posmod(index + direction,ITEMS.size())
	var item: Array = ITEMS[index]
	var id: String = item[0]
	paint(preview,id,116)
	title_label.text = "%s   ·   %d / %d" % [item[1 if ar else 2],index+1,ITEMS.size()]
	var available := owned(id,story_done)
	var chapter := Rewards.slot(id)
	action.disabled = not available or active == id
	if chapter >= 0 and not available:
		action.text = "مكافأة" if ar else "Reward"
		var fmt := "أكمل الفصل %d  •  %d من %d" if ar else "Complete chapter %d  •  %d of %d"
		note.text = fmt % [chapter+1, Rewards.count_done(chapter,story_done), Rewards.MISSIONS[chapter].size()]
	elif id == "echo" and not available:
		action.text = "مكافأة" if ar else "Reward"
		note.text = "أكمل ألغاز صدى المدن لفتح الإطار مجانًا" if ar else "Finish City Echoes to unlock this frame for free"
	elif not available:
		action.text = "معاينة فقط" if ar else "Preview only"
		note.text = "إطار تجميلي فقط. الشراء غير متاح حالياً." if ar else "Cosmetic only. Purchases are currently unavailable."
	else:
		action.text = ("مستخدم" if ar else "Equipped") if id == active else ("استخدام" if ar else "Equip")
		note.text = "مجاني • لا يؤثر على قدرات اللاعب" if ar else "Free • No gameplay benefits"

func _apply() -> void:
	var id: String = ITEMS[index][0]
	if not owned(id,story_done):
		return
	if not save_choice(id,PATH,story_done):
		note.text = "تعذّر الحفظ" if ar else "Could not save"
		return
	active = id
	equipped.emit(id)
	_move(0)
