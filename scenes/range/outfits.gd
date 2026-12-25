class_name Outfits
extends RefCounted
## The wardrobe (the owner, Dec 12: "اللاعب بيلبس وعنده لبس"): what the player's soldier wears
## when no team colours it (the lobby, the battle and the free matches; team matches keep the
## teams' camo so a side is told at a glance). Four slots, each a list of colours for the uniform's
## own cloth, recoloured by outfit.gdshader: nothing new to download, every choice the same
## size. "default" is the uniform as it comes (the grey digital camo, the boots, the helmet).

const SLOTS: Array[String] = ["top", "pants", "shoes", "head", "face", "gun", "chute"]

## Each choice: its name's key and four stops from dark to light (sRGB hex). Camos keep the
## print's contrast; plain colours squeeze it (the weave still shows).
const CLOTH := {
	"default": [],
	"desert": ["5a5040", "70654f", "877a60", "9d9073"],
	"woodland": ["1f2318", "353d26", "525a37", "757650"],
	"night": ["101216", "1d2026", "2c3038", "434852"],
	"olive": ["2c3020", "3d4329", "4c5333", "5d6440"],
	"navy": ["141b2a", "1f2a40", "2b3a55", "3d4e6e"],
	"urban": ["3a3936", "4f4d49", "67645f", "807c76"],
	"sand": ["6b5a43", "8f7a5c", "ad977a", "c4b092"],
	"snow": ["7d8288", "a6abb0", "c9cdd1", "e6e8ea"],
	"maroon": ["2a1414", "421d1d", "5a2828", "713737"],
	# The tactical and civilian clothes (the owner, Dec 14: "نفّذ الاتنين", military by default and
	# the wardrobe's own): plain colours worn over the same cut, a black or charcoal tactical
	# jacket, a brown leather jacket, blue jeans, khaki trousers.
	"black": ["111214", "1c1d20", "2a2c30", "3c3f44"],
	"charcoal": ["232527", "34373a", "474b4f", "5c6166"],
	"leather": ["3a2414", "553621", "704a2e", "8a603f"],
	"jeans": ["1c2535", "2c3a52", "3f5170", "56698a"],
	"khaki": ["4f4632", "6e6246", "8c7f5e", "a99c7a"],
	# The store's (Shop, data/shop.json): kept after the free ones so a free choice's number on
	# the wire never moves. Locked until owned; the free ones above stay free.
	"falcon": ["2a2f36", "3e454f", "56606c", "717c89"],
	"midnight": ["0d1220", "162036", "22304d", "334566"],
	"dune": ["7a6440", "9a8158", "b89e74", "d1ba92"],
	"forest": ["14200f", "1f3318", "2f4a24", "446334"],
	"crimson": ["2e0c0e", "4a1317", "681d22", "86292f"],
	"copper": ["3b2212", "5c361d", "7d4b29", "9c6238"],
	"royal": ["1a1430", "2a2150", "3c3170", "524596"],
	"gold_sand": ["5e4a1c", "86692a", "ad8a3a", "cfae55"],
	"ice": ["5c6670", "7f8a95", "a5afb8", "c9d1d8"],
	# The store's civilian clothes (the owner, Dec 18: "لبس ... مدني"): plain colours over the same
	# cut, a linen shirt, a denim or ash jacket, rust, teal and plum.
	"linen": ["8a8170", "b2a993", "d2cab4", "e8e2d0"],
	"denim": ["223450", "34507a", "4d6d9a", "6d8bb4"],
	"ash": ["4a4c4f", "686b6f", "8b8e92", "adb0b4"],
	"rust": ["3e1c10", "62301b", "86472a", "a6603c"],
	"teal": ["0f2e30", "184749", "236264", "347f80"],
	"plum": ["24142a", "3a2042", "52305c", "6b4476"],
	# And three more camos for the military side.
	"arid": ["6e5a3c", "8c7552", "a9916c", "c2ab86"],
	"jungle": ["18200e", "2a3818", "3f5226", "5a6d3a"],
	"slate": ["24282e", "363c44", "4c535d", "666e79"],
	# The civilian bodies (BODIES), after every choice there was before them (the wire's numbers).
	"civ_tee": ["6e6a62", "a8a49a", "d0ccc2", "e8e4da"],
	"civ_shirt": ["8a8780", "b5b2aa", "d8d5ce", "ecebe6"],
	"civ_blazer": ["3a3530", "5a5148", "7a7064", "968a7c"],
	"civ_track": ["15171a", "24272b", "3a3d42", "50545a"],
	"civ_safari": ["2e3a22", "45542f", "5e6e3e", "788a52"],
	"civ_blue": ["5d7590", "7f98b4", "a5bdd6", "c5d7ea"],
	# The city collection (CityLooks): last of all, so every number already on the wire stays.
	"k_riyadh": ["33241b", "54392a", "7a5a40", "b0916a"],
	"k_jeddah": ["14282a", "234743", "4a716a", "a3ab98"],
	"k_cairo": ["182234", "27425f", "8a5a36", "b5a486"],
	"k_damascus": ["18181a", "34302d", "5f5447", "a19680"],
	"k_dubai": ["121924", "212f41", "6f5a34", "b09660"],
	"k_abudhabi": ["17303c", "8a7642", "aeb9b2", "2d5a6a"],
	"k_amman": ["38262a", "5e4038", "7d5b4c", "9b7c6b"],
	"k_baghdad": ["142238", "244c60", "75613f", "ae9d78"],
	"k_tripoli": ["182d28", "8a7038", "b3aa8c", "35594b"],
	"k_algiers": ["211917", "5c3026", "8f6a32", "b3a282"],
	"k_beirut": ["212536", "5d3833", "8d6d55", "b5a695"],
	"k_khartoum": ["1b252f", "a8823f", "b3aa94", "6d3c2b"],
}
## The civilian bodies (the owner, Dec 18: "لبس ... مدني" for sale): a top that is a whole person
## in his own clothes, a Microsoft Rocketbox man (MIT, assets/characters), not the uniform's cut in
## another colour: a striped T-shirt and shorts, a white shirt and dark trousers, a check jacket
## and jeans, a black jacket and cargo trousers, a green shirt and brown trousers, a light blue
## shirt and jeans. Worn with it his
## helmet and vest as found (SoldierModel._wear_civilian); the trousers and boots are the body's
## own, so the pants and shoes slots are not offered with it.
const BODIES := {"civ_tee": "male_adult_01", "civ_shirt": "male_adult_02", "civ_blazer": "male_adult_03",
	"civ_track": "male_adult_04", "civ_safari": "male_adult_05", "civ_blue": "male_adult_08"}


## The civilian body the outfit `o` wears (BODIES' avatar), "" none.
static func body_of(o: Dictionary) -> String:
	return String(BODIES.get(String(o.get("top", "default")), ""))
const BOOTS := {
	"default": [],
	"black": ["0b0b0c", "17181a", "26282b", "3a3d40"],
	"brown": ["1e130b", "3a2616", "5a3d24", "785437"],
	"tan": ["2b2116", "5c4a34", "8c7454", "ad9572"],
	"olive": ["15170f", "2e321f", "454b2f", "5b6240"],
	"suede": ["4a3a26", "6e5838", "927652", "b2966f"],
	"midnight": ["080b14", "111726", "1c2438", "2b354d"],
	"sneaker": ["8d8f92", "b4b6b8", "d6d7d8", "eeeeee"],
	"grey": ["2a2b2d", "45474a", "62656a", "808388"],
}
const HELMETS := {
	"default": [],
	"desert": ["5a5040", "70654f", "877a60", "9d9073"],
	"woodland": ["1f2318", "353d26", "525a37", "757650"],
	"night": ["101216", "1d2026", "2c3038", "434852"],
	"olive": ["2c3020", "3d4329", "4c5333", "5d6440"],
	"urban": ["3a3936", "4f4d49", "67645f", "807c76"],
	"falcon": ["2a2f36", "3e454f", "56606c", "717c89"],
	"midnight": ["0d1220", "162036", "22304d", "334566"],
	"dune": ["7a6440", "9a8158", "b89e74", "d1ba92"],
	"forest": ["14200f", "1f3318", "2f4a24", "446334"],
	"crimson": ["2e0c0e", "4a1317", "681d22", "86292f"],
	"gold_sand": ["5e4a1c", "86692a", "ad8a3a", "cfae55"],
	"ash": ["4a4c4f", "686b6f", "8b8e92", "adb0b4"],
	"teal": ["0f2e30", "184749", "236264", "347f80"],
	"rust": ["3e1c10", "62301b", "86472a", "a6603c"],
	"arid": ["6e5a3c", "8c7552", "a9916c", "c2ab86"],
	"jungle": ["18200e", "2a3818", "3f5226", "5a6d3a"],
	"slate": ["24282e", "363c44", "4c535d", "666e79"],
	# The city collection (CityLooks): last of all, so every number already on the wire stays.
	"k_riyadh": ["33241b", "54392a", "7a5a40", "b0916a"],
	"k_jeddah": ["14282a", "234743", "4a716a", "a3ab98"],
	"k_cairo": ["182234", "27425f", "8a5a36", "b5a486"],
	"k_damascus": ["18181a", "34302d", "5f5447", "a19680"],
	"k_dubai": ["121924", "212f41", "6f5a34", "b09660"],
	"k_abudhabi": ["17303c", "8a7642", "aeb9b2", "2d5a6a"],
	"k_amman": ["38262a", "5e4038", "7d5b4c", "9b7c6b"],
	"k_baghdad": ["142238", "244c60", "75613f", "ae9d78"],
	"k_tripoli": ["182d28", "8a7038", "b3aa8c", "35594b"],
	"k_algiers": ["211917", "5c3026", "8f6a32", "b3a282"],
	"k_beirut": ["212536", "5d3833", "8d6d55", "b5a695"],
	"k_khartoum": ["1b252f", "a8823f", "b3aa94", "6d3c2b"],
}
## The weapon's paint (the owner, Dec 18: "اشكال اسلحه للبيع"): a colour over the gun's own maps
## (GunPaint), the same gun in the hands of anyone wearing it. The stops are for the store's cards;
## the paint itself is the third (light) stop, lifted by GUN_LIFT.
const GUNS := {
	"default": [],
	"g_black": ["0a0a0b", "141416", "1f2023", "2c2e32"],
	"g_desert": ["6e5a3c", "8c7552", "b39a72", "cdb48c"],
	"g_olive": ["2c3020", "3d4329", "56603a", "6c754c"],
	"g_urban": ["3a3936", "55534f", "77746e", "938f88"],
	"g_midnight": ["0d1220", "162036", "2a3b5e", "3e5280"],
	"g_forest": ["14200f", "1f3318", "34552a", "4a7038"],
	"g_crimson": ["2e0c0e", "4a1317", "7a2128", "9a3038"],
	"g_copper": ["3b2212", "5c361d", "8e5630", "ad6e40"],
	"g_ice": ["5c6670", "7f8a95", "b0bac3", "d2d9df"],
	"g_white": ["8f9194", "b6b8bb", "dcdddf", "f2f2f2"],
	"g_royal": ["1a1430", "2a2150", "463a82", "5e50a8"],
	"g_gold": ["5e4a1c", "86692a", "c09a40", "e0c060"],
	# The city collection (CityLooks): last of all, so every number already on the wire stays; the
	# pattern itself is a picture, GunPaint).
	"gk_riyadh": ["2c1710", "6b3a22", "9c5f38", "ecd3a2"],
	"gk_jeddah": ["10312f", "1f6a62", "7fb5a4", "f0e6d2"],
	"gk_cairo": ["14233f", "1f4f8a", "c8742c", "f1dfb6"],
	"gk_damascus": ["17171a", "4a4038", "a88c66", "ece2cf"],
	"gk_dubai": ["10161f", "23384f", "b98a3a", "f0cf86"],
	"gk_abudhabi": ["0e2a38", "c7a55a", "e8dfc4", "2f7486"],
	"gk_amman": ["3c2420", "8e4a38", "b27f64", "cfa588"],
	"gk_baghdad": ["0e2548", "1a6f8e", "c2955a", "eed9ad"],
	"gk_tripoli": ["0f2b27", "d6a23f", "f3ead2", "2b7560"],
	"gk_algiers": ["2a1a16", "a63d22", "e0a23a", "f2e4c8"],
	"gk_beirut": ["23284a", "9c4338", "c9724f", "efd9bd"],
	"gk_khartoum": ["1b2733", "e7b13f", "f3ecdc", "9c4328"],
}
## The parachute's canopy (the owner, Dec 18: "واشكال برشوت"): its cells in two colours by turns,
## the first stop and the last (dark to light; each twice, for the store's cards). ChuteModel
## builds the canopy in these colours; "default" is the issued olive and sand.
const CHUTES := {
	"default": [],
	"c_night": ["15171c", "15171c", "3a3f48", "3a3f48"],
	"c_desert": ["8a7048", "8a7048", "d2bd8e", "d2bd8e"],
	"c_sky": ["2f6db0", "2f6db0", "e8eef4", "e8eef4"],
	"c_sunset": ["c4471f", "c4471f", "f0a033", "f0a033"],
	"c_forest": ["24401e", "24401e", "6b8a3c", "6b8a3c"],
	"c_crimson": ["7a151c", "7a151c", "e6e0d6", "e6e0d6"],
	"c_teal": ["136b6b", "136b6b", "d8e8e2", "d8e8e2"],
	"c_snow": ["9fb0bf", "9fb0bf", "dfe4e8", "dfe4e8"],
	"c_royal": ["342a78", "342a78", "c8a24a", "c8a24a"],
	"c_falcon": ["4a4c50", "4a4c50", "d9d4c6", "d9d4c6"],
	"c_gold": ["1c1a16", "1c1a16", "d9b04a", "d9b04a"],
	# The city collection (CityLooks): last of all, so every number already on the wire stays; all
	# four colours across the canopy, ChuteModel).
	"ck_riyadh": ["2c1710", "6b3a22", "9c5f38", "ecd3a2"],
	"ck_jeddah": ["10312f", "1f6a62", "7fb5a4", "f0e6d2"],
	"ck_cairo": ["14233f", "1f4f8a", "c8742c", "f1dfb6"],
	"ck_damascus": ["17171a", "4a4038", "a88c66", "ece2cf"],
	"ck_dubai": ["10161f", "23384f", "b98a3a", "f0cf86"],
	"ck_abudhabi": ["0e2a38", "c7a55a", "e8dfc4", "2f7486"],
	"ck_amman": ["3c2420", "8e4a38", "b27f64", "cfa588"],
	"ck_baghdad": ["0e2548", "1a6f8e", "c2955a", "eed9ad"],
	"ck_tripoli": ["0f2b27", "d6a23f", "f3ead2", "2b7560"],
	"ck_algiers": ["2a1a16", "a63d22", "e0a23a", "f2e4c8"],
	"ck_beirut": ["23284a", "9c4338", "c9724f", "efd9bd"],
	"ck_khartoum": ["1b2733", "e7b13f", "f3ecdc", "9c4328"],
}
## How far the paint is lifted over the gun's dark maps (their middle is about a fifth of white).
const GUN_LIFT := 2.6
## What covers the face under the helmet: the issued olive mask, a black or sand one, or a shemagh
## wrapped round it (red and white, or white), its check woven from CityLooks.prints()' last layer. The
## stops: the thread's colour first, the base's last.
const FACES := {
	"default": [],
	"black": ["101113", "1a1b1e", "26282c", "34363b"],
	"sand": ["6b5a43", "8f7a5c", "ad977a", "c4b092"],
	"shemagh_red": ["8e1a1a", "a52222", "e6e0d2", "f2eee6"],
	"shemagh_white": ["aaa59a", "bdb8ad", "e9e5dc", "f6f3ed"],
	"shemagh_black": ["141414", "1f1f1f", "e2ddd0", "efebe2"],
	"shemagh_green": ["1d4a2a", "25603a", "e6e0d2", "f2eee6"],
}
const PATTERNED: Array[String] = ["shemagh_red", "shemagh_white", "shemagh_black", "shemagh_green"]
## The plain colours (NIMR wears them without the print; the others are camos).
const PLAIN: Array[String] = ["olive", "navy", "sand", "maroon", "black", "charcoal", "leather", "jeans", "khaki",
	"crimson", "copper", "royal", "linen", "denim", "ash", "rust", "teal", "plum"]
## The camouflage a city's soldiers wear when their own choice is "as issued" (the shirt, the
## trousers and the helmet): the desert's sand in the Gulf, Najd, the Hijaz, Sudan, Libya and Iraq;
## the city's grey in Cairo, the Levant and Algiers. Elsewhere (the range) the uniform as it comes.
const CITY_CAMO := {"riyadh": "desert", "riyadh_olaya": "desert", "jeddah": "desert", "jeddah_hamra": "desert",
	"dubai": "desert", "deira": "desert", "abudhabi": "desert", "khartoum": "desert", "tripoli": "desert",
	"baghdad": "desert", "cairo": "urban", "cairo_downtown": "urban", "beirut": "urban", "damascus": "urban",
	"amman": "urban", "algiers": "urban"}
## The map being played (Range sets it; empty in the lobby).
static var city := ""
## Whole outfits to pick at once, the city's military first (all as issued, so in its camo).
const SETS := {
	"military": {},
	"tactical": {"top": "black", "pants": "black", "shoes": "black", "head": "night", "face": "black"},
	"urban_ops": {"top": "charcoal", "pants": "urban", "shoes": "black", "head": "urban", "face": "black"},
	"civilian": {"top": "leather", "pants": "jeans", "shoes": "brown", "head": "olive", "face": "black"},
	"street": {"top": "charcoal", "pants": "jeans", "shoes": "black", "head": "olive", "face": "shemagh_white"},
	"shemagh": {"top": "sand", "pants": "khaki", "shoes": "tan", "head": "desert", "face": "shemagh_red"},
	# The store's and the season pass's (Shop): locked until owned.
	"falcon": {"top": "falcon", "pants": "charcoal", "shoes": "black", "head": "falcon", "face": "black"},
	"midnight_ops": {"top": "midnight", "pants": "midnight", "shoes": "midnight", "head": "midnight", "face": "black"},
	"dune_ranger": {"top": "dune", "pants": "khaki", "shoes": "suede", "head": "dune", "face": "shemagh_white"},
	"forest_guard": {"top": "forest", "pants": "forest", "shoes": "olive", "head": "forest", "face": "shemagh_green"},
	"copper_raider": {"top": "copper", "pants": "khaki", "shoes": "brown", "head": "desert", "face": "sand"},
	"crimson_guard": {"top": "crimson", "pants": "black", "shoes": "black", "head": "crimson", "face": "shemagh_red"},
	"royal": {"top": "royal", "pants": "black", "shoes": "black", "head": "night", "face": "shemagh_black"},
	"ice": {"top": "ice", "pants": "urban", "shoes": "black", "head": "urban", "face": "black"},
	"golden_falcon": {"top": "gold_sand", "pants": "dune", "shoes": "suede", "head": "gold_sand", "face": "shemagh_black"},
	# The store's civilian sets (Dec 18) and three more military ones.
	"city_casual": {"top": "linen", "pants": "jeans", "shoes": "sneaker", "head": "ash", "face": "black"},
	"denim_day": {"top": "denim", "pants": "charcoal", "shoes": "sneaker", "head": "ash", "face": "black"},
	"souq_walker": {"top": "rust", "pants": "khaki", "shoes": "brown", "head": "rust", "face": "shemagh_white"},
	"teal_street": {"top": "teal", "pants": "black", "shoes": "sneaker", "head": "teal", "face": "black"},
	"night_out": {"top": "plum", "pants": "black", "shoes": "black", "head": "night", "face": "black"},
	"grey_hood": {"top": "ash", "pants": "jeans", "shoes": "grey", "head": "ash", "face": "black"},
	"arid_scout": {"top": "arid", "pants": "arid", "shoes": "tan", "head": "arid", "face": "sand"},
	"jungle_raider": {"top": "jungle", "pants": "jungle", "shoes": "olive", "head": "jungle", "face": "shemagh_green"},
	"slate_ops": {"top": "slate", "pants": "slate", "shoes": "grey", "head": "slate", "face": "black"},
	# The city collection's (CityLooks): the city's cloth on the shirt and the
	# helmet over plain trousers (its trousers are sold apart); the plain pieces are the free ones.
	"city_riyadh": {"top": "k_riyadh", "pants": "khaki", "shoes": "tan", "head": "k_riyadh", "face": "shemagh_red"},
	"city_jeddah": {"top": "k_jeddah", "pants": "khaki", "shoes": "brown", "head": "k_jeddah", "face": "shemagh_white"},
	"city_cairo": {"top": "k_cairo", "pants": "navy", "shoes": "black", "head": "k_cairo", "face": "sand"},
	"city_damascus": {"top": "k_damascus", "pants": "charcoal", "shoes": "black", "head": "k_damascus", "face": "black"},
	"city_dubai": {"top": "k_dubai", "pants": "black", "shoes": "black", "head": "k_dubai", "face": "black"},
	"city_abudhabi": {"top": "k_abudhabi", "pants": "sand", "shoes": "tan", "head": "k_abudhabi", "face": "shemagh_white"},
	"city_amman": {"top": "k_amman", "pants": "khaki", "shoes": "brown", "head": "k_amman", "face": "shemagh_red"},
	"city_baghdad": {"top": "k_baghdad", "pants": "navy", "shoes": "brown", "head": "k_baghdad", "face": "sand"},
	"city_tripoli": {"top": "k_tripoli", "pants": "olive", "shoes": "olive", "head": "k_tripoli", "face": "shemagh_white"},
	"city_algiers": {"top": "k_algiers", "pants": "black", "shoes": "brown", "head": "k_algiers", "face": "sand"},
	"city_beirut": {"top": "k_beirut", "pants": "navy", "shoes": "brown", "head": "k_beirut", "face": "black"},
	"city_khartoum": {"top": "k_khartoum", "pants": "khaki", "shoes": "tan", "head": "k_khartoum", "face": "shemagh_white"},
}
## The store's colours (Shop): locked in every slot until owned.
const STORE_CHOICES: Array[String] = ["falcon", "midnight", "dune", "forest", "crimson", "copper", "royal",
	"gold_sand", "ice", "suede", "shemagh_black", "shemagh_green", "linen", "denim", "ash", "rust", "teal", "plum",
	"arid", "jungle", "slate", "sneaker", "grey", "g_black", "g_desert", "g_olive", "g_urban", "g_midnight",
	"g_forest", "g_crimson", "g_copper", "g_ice", "g_white", "g_royal", "g_gold", "c_night", "c_desert", "c_sky",
	"c_sunset", "c_forest", "c_crimson", "c_teal", "c_snow", "c_royal", "c_falcon", "c_gold",
	"civ_tee", "civ_shirt", "civ_blazer", "civ_track", "civ_safari", "civ_blue",
	"k_riyadh", "k_jeddah", "k_cairo", "k_damascus", "k_dubai", "k_abudhabi", "k_amman", "k_baghdad", "k_tripoli",
	"k_algiers", "k_beirut", "k_khartoum", "gk_riyadh", "gk_jeddah", "gk_cairo", "gk_damascus", "gk_dubai",
	"gk_abudhabi", "gk_amman", "gk_baghdad", "gk_tripoli", "gk_algiers", "gk_beirut", "gk_khartoum", "ck_riyadh",
	"ck_jeddah", "ck_cairo", "ck_damascus", "ck_dubai", "ck_abudhabi", "ck_amman", "ck_baghdad", "ck_tripoli",
	"ck_algiers", "ck_beirut", "ck_khartoum"]
## The civilian sets (the store's civilian side; every other store set is military).
const CIVILIAN_SETS: Array[String] = ["civilian", "street", "city_casual", "denim_day", "souq_walker", "teal_street",
	"night_out", "grey_hood"]
## The free sets (bots wear these and the store's alike).
const FREE_SETS: Array[String] = ["military", "tactical", "urban_ops", "civilian", "street", "shemagh"]
## NIMR's garments (NimrModel material names) and the slot that dresses each, with the cloth's
## middle brightness in its own map (tools: the maps' median, sRGB).
const NIMR_SLOTS := {"Mark_Kitel_1": ["top", 0.196], "Mark_Pants_1": ["pants", 0.205],
	"Mark_Boots_2": ["shoes", 0.24], "Mark_Helmet1": ["head", 0.191], "Mark_HeadMasked": ["face", 0.294]}
const PRINT := preload("res://assets/characters/nimr/textures/print_blobs.png")
const SHADER := preload("res://scenes/range/outfit.gdshader")
static var _nimr_mats := {}


## NIMR's material `name` in the outfit's choice for its slot, made from `base` (its own
## StandardMaterial3D: the same maps); null when that slot is worn as it comes. Shared by every
## soldier wearing the same.
static func nimr_material(name: String, base: StandardMaterial3D, o: Dictionary) -> Material:
	if not NIMR_SLOTS.has(name):
		return null
	var slot: String = NIMR_SLOTS[name][0]
	var choice := String(o.get(slot, "default"))
	var s := stops(slot, choice)
	if s.is_empty():
		return null
	var key := "%s|%s" % [name, choice]
	if _nimr_mats.has(key):
		return _nimr_mats[key]
	var m := ShaderMaterial.new()
	m.shader = SHADER
	var woven := choice in PATTERNED
	m.set_shader_parameter("mode", 2 if woven else 1)
	m.set_shader_parameter("keep_skin", slot == "face")
	m.set_shader_parameter("albedo_tex", base.albedo_texture)
	if base.normal_texture:
		m.set_shader_parameter("normal_tex", base.normal_texture)
	if base.roughness_texture:
		m.set_shader_parameter("rough_tex", base.roughness_texture)
	m.set_shader_parameter("roughness", base.roughness)
	if base.ao_texture:
		m.set_shader_parameter("ao_tex", base.ao_texture)
	m.set_shader_parameter("normal_depth", base.normal_scale)
	m.set_shader_parameter("specular", base.metallic_specular)
	m.set_shader_parameter("rim", base.rim if base.rim_enabled else 0.0)
	m.set_shader_parameter("rim_tint", base.rim_tint)
	m.set_shader_parameter("ao_light", base.ao_light_affect)
	m.set_shader_parameter("print_tex", PRINT)
	m.set_shader_parameter("city_tex", CityLooks.prints())
	m.set_shader_parameter("city_layer", CityLooks.layer(choice))
	m.set_shader_parameter("lum_mid", float(NIMR_SLOTS[name][1]))
	# Boots and plain colours plain; a helmet's print smaller (its map is the helmet's whole).
	m.set_shader_parameter("print_amount", 0.0 if slot in ["shoes", "face"] or choice in PLAIN else 1.0)
	m.set_shader_parameter("print_scale", print_scale(slot, choice))
	m.set_shader_parameter("shirt", stop_vectors(s))
	m.set_shader_parameter("on", Vector4(1, 0, 0, 0))
	_nimr_mats[key] = m
	return m


## How many times a print repeats over a garment's own map.
static func print_scale(slot: String, choice: String) -> float:
	if CityLooks.layer(choice) >= 0.0:
		return float(CityLooks.CLOTH_SCALE.get(slot, 2.0))
	return float({"head": 6.0, "face": 5.0}.get(slot, 2.0))


## The vest is the shirt's colour a little darker, as a plate carrier over a combat shirt.
const VEST_SHADE := 0.82


static func choices(slot: String) -> Array:
	match slot:
		"shoes":
			return BOOTS.keys()
		"head":
			return HELMETS.keys()
		"face":
			return FACES.keys()
		"gun":
			return GUNS.keys()
		"chute":
			return CHUTES.keys()
		"pants":
			# (A whole body is a top; the city cloths after BODIES take the trousers' next numbers.)
			return CLOTH.keys().filter(func(k: String) -> bool: return not BODIES.has(k))
	return CLOTH.keys()


static func stops(slot: String, choice: String) -> Array:
	match slot:
		"shoes":
			return BOOTS.get(choice, [])
		"head":
			return HELMETS.get(choice, [])
		"face":
			return FACES.get(choice, [])
		"gun":
			return GUNS.get(choice, [])
		"chute":
			return CHUTES.get(choice, [])
	return CLOTH.get(choice, [])


static func valid(slot: String, choice: String) -> bool:
	return slot in SLOTS and choice in choices(slot)


## A whole outfit with every slot set, unknown choices back to "default".
static func clean(o: Variant) -> Dictionary:
	var out := {}
	for slot in SLOTS:
		var v: Variant = (o as Dictionary).get(slot, "default") if o is Dictionary else "default"
		var c: String = String(v) if (v is String or v is StringName) else "default"
		out[slot] = c if valid(slot, c) else "default"
	return out


## The name shown for a choice (wardrobe.<choice>).
static func label_key(choice: String) -> String:
	return "wardrobe.c_" + choice


## The colour a choice's swatch shows: its middle tone (the uniform's grey for "default").
static func swatch(slot: String, choice: String) -> Color:
	var s := stops(slot, choice)
	if s.is_empty():
		# NIMR's own: the olive cloth, the dark boots, the grey-green helmet.
		return {"shoes": Color("3a3630"), "head": Color("4d5046"), "face": Color("4b4a3a"), "gun": Color("2a2b2c"), "chute": Color("6b6c4c")}.get(slot, Color("5f6244"))
	var city := CityLooks.city_of(choice)
	if city != "":
		return Color(String(s[int(CityLooks.MAIN[city])]))
	return Color(String(s[1])).lerp(Color(String(s[2])), 0.5)


## Four stop colours as the shader takes them (sRGB, 0..1), shaded by `k`.
static func stop_vectors(s: Array, k: float = 1.0) -> PackedVector3Array:
	var out := PackedVector3Array()
	for i in 4:
		var c := Color(String(s[i])) if s.size() == 4 else Color.GRAY
		out.append(Vector3(c.r, c.g, c.b) * k)
	return out


## Sets the outfit `o` on a material made from outfit.gdshader: `body` true for the uniform (its
## regions), false for the helmet (the head slot).
static func apply(mat: ShaderMaterial, o: Dictionary, body: bool) -> void:
	var on := Vector4.ZERO
	if body:
		var top := stops("top", String(o.get("top", "default")))
		var pants := stops("pants", String(o.get("pants", "default")))
		var shoes := stops("shoes", String(o.get("shoes", "default")))
		on = Vector4(float(not top.is_empty()), float(not top.is_empty()), float(not pants.is_empty()), float(not shoes.is_empty()))
		mat.set_shader_parameter("shirt", stop_vectors(top))
		mat.set_shader_parameter("vest", stop_vectors(top, VEST_SHADE))
		mat.set_shader_parameter("pants", stop_vectors(pants))
		mat.set_shader_parameter("shoes", stop_vectors(shoes))
	else:
		var head := stops("head", String(o.get("head", "default")))
		on.x = float(not head.is_empty())
		mat.set_shader_parameter("shirt", stop_vectors(head))
	mat.set_shader_parameter("on", on)


## A bot's outfit, the same on every machine (from its id): two in five in the city's
## military (as issued), the rest in one of the other whole outfits, a third of those with a top
## of their own, so a field of bots is not one squad of clones nor a clash of odd pieces.
static func for_seed(seed: int) -> Dictionary:
	var rng := RandomNumberGenerator.new()
	rng.seed = hash(seed * 4099 + 17)
	if rng.randf() < 0.4:
		return clean({})
	# (Not the city collection: what a player earned or bought is told at a glance from a bot's.)
	var names := SETS.keys().slice(1).filter(func(n: String) -> bool: return not n.begins_with("city_") or n == "city_casual")
	var o: Dictionary = (SETS[names[rng.randi() % names.size()]] as Dictionary).duplicate()
	if rng.randf() < 0.33:
		# (Not a civilian body: those are the store's, and each costs a bot two draws more.)
		var tops := CLOTH.keys().slice(1).filter(func(k: String) -> bool: return not BODIES.has(k) and CityLooks.layer(k) < 0.0)
		o["top"] = tops[rng.randi() % tops.size()]
	return clean(o)


## `o` as it is worn in the city being played: its "as issued" shirt, trousers and helmet in the
## city's camouflage (CITY_CAMO), the rest as chosen.
static func worn(o: Dictionary) -> Dictionary:
	var camo := String(CITY_CAMO.get(city, ""))
	if camo == "":
		return o
	var out := o.duplicate()
	for slot: String in ["top", "pants", "head"]:
		if String(out.get(slot, "default")) == "default":
			out[slot] = camo
	return out


## The whole outfit `name` (SETS), every slot set.
static func of_set(name: String) -> Dictionary:
	return clean(SETS.get(name, {}))


## `o` dressed in set `name`: its clothes, the weapon's paint and the parachute kept (a set is
## clothes only).
static func with_set(o: Dictionary, name: String) -> Dictionary:
	var out := of_set(name)
	for slot: String in ["gun", "chute"]:
		out[slot] = String(o.get(slot, "default"))
	return clean(out)


## The outfit as ints for the wire: [top, pants, shoes, head, face, gun, chute] as indices in
## choices().
static func pack(o: Dictionary) -> PackedInt32Array:
	var out := PackedInt32Array()
	for slot in SLOTS:
		out.append(maxi(choices(slot).find(String(o.get(slot, "default"))), 0))
	return out


static func unpack(a: Variant) -> Dictionary:
	var o := {}
	# (Five from a build before the weapon's paint, six from one before the parachute: what they
	# lack as it comes.)
	if typeof(a) != TYPE_PACKED_INT32_ARRAY or not (a as PackedInt32Array).size() in [SLOTS.size() - 2, SLOTS.size() - 1, SLOTS.size()]:
		return clean({})
	for i in SLOTS.size():
		var c := choices(SLOTS[i])
		var k: int = (a as PackedInt32Array)[i] if i < (a as PackedInt32Array).size() else 0
		o[SLOTS[i]] = c[k] if k >= 0 and k < c.size() else "default"
	return o


static func is_default(o: Dictionary) -> bool:
	for slot in SLOTS:
		if String(o.get(slot, "default")) != "default":
			return false
	return true
