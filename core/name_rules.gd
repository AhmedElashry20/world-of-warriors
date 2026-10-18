class_name NameRules
extends RefCounted
## Character-name validation. Returns a localization key describing the problem, or "" when
## the name is acceptable. Arabic and Latin letters, digits, space, "_" and "-" are allowed.

const MIN_LEN := 3
const MAX_LEN := 16

static var _allowed: RegEx
static var _letter: RegEx


static func normalize(raw: String) -> String:
	return raw.strip_edges()


static func validate(raw: String) -> String:
	var n := normalize(raw)
	if n.length() < MIN_LEN:
		return "create.err_name_short"
	if n.length() > MAX_LEN:
		return "create.err_name_long"
	if _allowed == null:
		# Arabic letters (excluding tatweel and diacritics), Arabic-Indic digits, Latin letters/digits.
		_allowed = RegEx.create_from_string("^[\\x{0621}-\\x{063A}\\x{0641}-\\x{064A}\\x{0660}-\\x{0669}A-Za-z0-9 _-]+$")
		_letter = RegEx.create_from_string("[\\x{0621}-\\x{063A}\\x{0641}-\\x{064A}A-Za-z]")
	if n.contains("  ") or _allowed.search(n) == null or _letter.search(n) == null:
		return "create.err_name_chars"
	return ""
