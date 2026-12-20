extends RefCounted
## Fictional trade names and artwork. Only the trade tag comes from the map.
const TRADES := [
	["convenience", "بقالة وتموينات", "125940", "fcffed", "9bdb91", "سلة السنبلة", "مونة الدرب", "سوق القطوف"],
	["restaurant", "مطعم ومشويات", "a32525", "fff3d6", "ffca47", "طبق وجمرة", "سفرة الحارة", "رغيف وصحن"],
	["chemist", "صيدلية", "f3f6e6", "075039", "008563", "نسمة زهر", "عافية الدرب", "ورق الندى"],
	["mobile_phone", "جوالات وصيانة", "102957", "f1fcff", "55e9fb", "وصلة برق", "نبضة سلك", "مدار الشحن"],
	["tailor", "خياطة وأقمشة", "502648", "fff0df", "f6b6cd", "غرز ونقش", "طرف الحرير", "ثوب وغيمة"],
	["herbalist", "عطارة وبهارات", "562e1d", "ffdf93", "ecad45", "رشة عنبر", "هاون وريحان", "حبق وقرفة"],
	["hairdresser", "حلاقة رجالية", "153a67", "ffffff", "ff6051", "مقص ومرآة", "مشط الحارة", "حد الشفرة"],
	["bakery", "مخبز ومعجنات", "bd501c", "fff6d8", "ffda86", "فرن الفجر", "قمح ورغيف", "خبز الزقاق"],
	["jewelry", "ذهب ومجوهرات", "1d1a21", "ffdf98", "dcae51", "نقش وعيار", "خيط العقيق", "تاج الياقوت"],
	["money_changer", "صرافة وعملات", "063c3a", "edffea", "9fdeb0", "ميزان الواحة", "صرف الدرب", "دينار ونخلة"],
	["juice", "عصائر طازجة", "00666a", "ffffdf", "ffce42", "قطرة رمان", "كأس وبستان", "ليمون ومشمش"],
	["coffee", "قهوة وتحميص", "592632", "fff2d0", "edb575", "بن الساحة", "فنجان ودار", "ركوة المساء"],
]
const ALIASES := {
	"supermarket": "convenience", "grocery": "convenience", "greengrocer": "convenience",
	"fast_food": "restaurant", "pharmacy": "chemist", "electronics": "mobile_phone",
	"fabric": "tailor", "clothes": "tailor", "spices": "herbalist", "barber": "hairdresser",
	"jewellery": "jewelry", "bureau_de_change": "money_changer", "cafe": "coffee", "juice_bar": "juice",
}


static func trade(tag: String) -> int:
	var key := String(ALIASES.get(tag, tag))
	for i in TRADES.size():
		if TRADES[i][0] == key:
			return i
	return -1


static func aged(index: int) -> bool:
	return index % 4 == 1
