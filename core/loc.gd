class_name Loc
extends RefCounted
## Locale-aware formatting helpers. Arabic uses Arabic-Indic digits and the Arabic percent sign.


static func is_rtl() -> bool:
	return TranslationServer.get_locale().begins_with("ar")


static func lang() -> String:
	return TranslationServer.get_locale().substr(0, 2)


static func num(value: float, decimals: int = 0) -> String:
	var s := ("%." + str(decimals) + "f") % value
	if is_rtl():
		s = TranslationServer.format_number(s, "ar")
	return s


static func pct(value: float, decimals: int = 1) -> String:
	return num(value, decimals) + TranslationServer.get_percent_sign(lang())


## tr() with {placeholders} filled in; numbers are formatted for the current locale.
static func fmt(key: String, args: Dictionary = {}) -> String:
	var text := TranslationServer.translate(key)
	for k in args:
		var v: Variant = args[k]
		var s: String = num(v) if v is int else (num(v, 1) if v is float else str(v))
		text = text.replace("{" + str(k) + "}", s)
	return text


static func clock(hour: int, minute: int) -> String:
	return num(hour).lpad(2, num(0)) + ":" + num(minute).lpad(2, num(0))
