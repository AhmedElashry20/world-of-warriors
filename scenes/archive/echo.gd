extends Control
## Optional, offline museum puzzle. No network or campaign state.
signal closed
const Journal = preload("res://scenes/archive/echo_journal.gd")
var journal_path := Journal.PATH
var stored := true
const GOLD := Color("ffd28b")
const INK := Color("101d30")
const CASES := [
	["الرياض   /   مفتاح الدكان", "Riyadh   /   The shop key",
	"تركت لي جدتي مفتاحًا وشريطًا. قالت إن رقم الدكان هو عدد دقات الساعة بين صفارتين.\nصفارة، دقتان، دقة، صفارة، أربع دقات. أي دكان أفتح؟",
	"Grandma left me a key and a tape. Count the chimes between whistles.\nWhistle, two chimes, one chime, whistle, four chimes. Which shop?",
	["07","03","04"],1,"تجاهل ما بعد الصفارة الثانية.","Stop at the second whistle."],
	["القاهرة   /   صورة بلا تاريخ", "Cairo   /   The undated print",
	"في الدكان صورة لجدتي أمام استوديو بالقاهرة. على ظهرها لغز بخطها.\nافتتح الاستوديو عام ١٩٦٨. التقطت الصورة قبل الذكرى العاشرة بعامين. متى؟",
	"In the shop I found her photo outside a Cairo studio. She wrote on the back:\nThe studio opened in 1968. This was two years before its tenth anniversary. When?",
	["1978","1980","1976"],2,"احسب الذكرى العاشرة ثم ارجع عامين.","Find the tenth anniversary, then go back two years."],
	["جدة   /   بكرة البحر","Jeddah   /   The sea reel",
	"قادني التاريخ إلى ثلاث بكرات في أرشيف جدة. كتب أمين الأرشيف أن صوتها على أطول تسجيل.\nالأولى دقيقتان وربع، والثانية ١٣٠ ثانية، والثالثة دقيقتان. أيها أشغّل؟",
	"The date led to three reels in Jeddah. Her voice is on the longest.\nReel I lasts two and a quarter minutes, II lasts 130 seconds, III lasts two minutes. Which one?",
	["I","II","III"],0,"حوّل الدقائق إلى ثوانٍ.","Convert minutes to seconds."]
]
var page := 0
var ar := true
var box := VBoxContainer.new()
var hint: Label
var scroll := ScrollContainer.new()

func _ready() -> void:
	if get_tree().current_scene != self:
		ar = TranslationServer.get_locale().begins_with("ar")
	page = Journal.read(journal_path).page
	add_child(scroll)
	scroll.set_anchors_and_offsets_preset(PRESET_FULL_RECT)
	scroll.horizontal_scroll_mode = ScrollContainer.SCROLL_MODE_DISABLED
	var margin := MarginContainer.new()
	margin.size_flags_horizontal = SIZE_EXPAND_FILL
	margin.size_flags_vertical = SIZE_EXPAND_FILL
	for side in ["left","right","top","bottom"]:
		margin.add_theme_constant_override("margin_" + side, 28)
	scroll.add_child(margin)
	margin.add_child(box)
	box.alignment = BoxContainer.ALIGNMENT_CENTER
	box.add_theme_constant_override("separation", 14)
	_refresh()

func _draw() -> void:
	draw_rect(Rect2(Vector2.ZERO,size),INK)
	var sky: Color = [Color("ae604a"),Color("326f89"),Color("544e87"),Color("297574")][page]
	for i in 48:
		draw_rect(Rect2(0,size.y*i/48,size.x,size.y/48+1),INK.lerp(sky,0.56*i/48.0))
	var sun := size * Vector2(0.84,0.80)
	draw_circle(sun,size.y*0.095,Color("ffc47966"))
	for layer in 2:
		for i in range(0,int(size.x)+42,42):
			var h := size.y*(0.04+0.13*absf(sin(i*1.77+layer+page)))
			var x := i-layer*17
			draw_rect(Rect2(x,size.y-h,43,h),[Color("1b2d40"),Color("091522")][layer])
			for j in 3:
				if (i+j+layer)%4 == 0:
					draw_rect(Rect2(x+7+j*9,size.y-h+9,4,6),GOLD)

func _label(value: String, pixels: int, tint: Color) -> Label:
	var node := Label.new()
	node.text = value
	node.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	node.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	node.add_theme_font_size_override("font_size",pixels)
	node.add_theme_color_override("font_color",tint)
	box.add_child(node)
	return node

func _button(parent: Container, value: String, action: Callable) -> void:
	var b := Button.new()
	b.text = value
	b.custom_minimum_size = Vector2(0,52)
	b.size_flags_horizontal = SIZE_EXPAND_FILL
	b.add_theme_font_size_override("font_size",21)
	for state in ["normal","hover","pressed"]:
		var style := StyleBoxFlat.new()
		style.bg_color = Color("192940") if state == "normal" else Color("365670")
		style.set_corner_radius_all(9)
		style.border_width_bottom = 2
		style.border_color = GOLD
		b.add_theme_stylebox_override(state,style)
	b.pressed.connect(action)
	parent.add_child(b)

func _refresh() -> void:
	for child in box.get_children():
		box.remove_child(child)
		child.queue_free()
	box.layout_direction = LAYOUT_DIRECTION_RTL if ar else LAYOUT_DIRECTION_LTR
	scroll.scroll_vertical = 0
	queue_redraw()
	var row := HBoxContainer.new()
	box.add_child(row)
	_button(row,"English" if ar else "العربية",_toggle)
	_button(row,"رجوع" if ar else "Back",_close)
	_label(("صدى المدن" if ar else "CITY ECHOES") + "    •    %02d / 03" % mini(page+1,3),19,GOLD)
	if not stored:
		_label("تعذّر حفظ التقدم" if ar else "Progress could not be saved",18,GOLD)
	if page == CASES.size():
		if stored:
			_label("فتحت إطار صدى المدن في المتجر" if ar else "City Echoes frame unlocked in the shop",19,GOLD)
		_label("صوت جدتي" if ar else "Grandma’s voice",32,GOLD)
		_label("«كل ما نقلنا بيت، سجّلت صوت الشارع عشان ما أنساه.»\nوفي آخر البكرة سمعت صوتي وأنا صغير، بطلب منها تسجّل صوتها هي." if ar else "“Every time we moved, I recorded the street so I wouldn’t forget it.”\nAt the end I heard my younger self asking her to record her own voice.",23,Color.WHITE)
		_button(box,"من البداية" if ar else "Replay",_reset)
		return
	var c: Array = CASES[page]
	_label(c[0 if ar else 1],32,GOLD)
	_label(c[2 if ar else 3],23,Color.WHITE)
	var options := HBoxContainer.new()
	options.add_theme_constant_override("separation",12)
	box.add_child(options)
	for i in 3:
		_button(options,c[4][i],_answer.bind(i))
	hint = _label("",19,GOLD)
	hint.custom_minimum_size.y = 34

func _answer(i: int) -> void:
	if page >= CASES.size():
		return
	if i != CASES[page][5]:
		hint.text = CASES[page][6 if ar else 7]
		return
	page += 1
	stored = Journal.write(page, journal_path)
	_refresh()

func _toggle() -> void:
	ar = not ar
	_refresh()

func _reset() -> void:
	page = 0
	stored = Journal.write(page, journal_path)
	_refresh()

func _close() -> void:
	if get_tree().current_scene == self:
		get_tree().quit()
	else:
		closed.emit()
		queue_free()
