extends Node
## The same views of a city district every time, for before / after pictures and the draw-call
## count from the plane:
##   godot --path . --resolution 1280x720 -- --wow-host --wow-bots=0 --wow-map=baghdad --wow-spot-shots=<dir>[,tag]
## Each view is placed by the map's own data, so it finds the same real place after a map is
## imported again with other bounds: the fighting area's middle ("focus"), a named street (along it)
## or a named building (from the street, at eye height). <tag>_<view>.png in <dir>, and one line per
## view: "SPOT <view> draw_calls=… objects=… primitives=…", then "SPOT build …" with the map's
## build times (ms) and its counts. The graphics tier is fixed (--wow-gfx=N, medium by default).

const Capture = preload("res://tools/match_capture.gd")

## [name, kind, what, from]: kind "plane" (from `from` [back m, up m] off the focus, toward the
## north-west, looking at it), "street" (on the named street, eye height, `from` = share of its
## length, looking along it), "near" (on the named street's piece nearest the focus, eye height,
## looking along it), "building" (the named building, from its nearest street point
## 15-60 m off, eye height).
const VIEWS := {
	# (Where a player lands, at eye height, and the gulf agent's hollow building, Dec 13: the owner
	# saw houses from inside and stutter in Dubai.)
	"dubai": [
		["plane_drop", "plane", "", [160.0, 200.0]],
		["street_a", "point", "", [-8.25, 1.7, 1.01, 35.35, 1.7, -3.98]],
		["street_b", "point", "", [-37.87, 1.7, -31.58, 53.79, 1.7, -36.96]],
		["street_c", "point", "", [46.26, 1.7, 49.26, -26.59, 1.7, 62.65]],
		["street_d", "point", "", [-4.25, 1.7, 29.95, -8.25, 1.7, 1.01]],
		["hollow", "point", "", [-30.0, 1.7, -100.0, 0.0, 1.7, -100.0]],
		["hollow_b", "point", "", [-30.0, 1.7, -100.0, -30.0, 1.7, -70.0]],
	],
	"damascus": [
		["plane_high", "plane", "", [700.0, 600.0]],
		["plane_drop", "plane", "", [160.0, 200.0]],
		["roofs", "plane", "", [90.0, 28.0]],
		["hamidiyya", "street", "Souq al-Hamidiyya", 0.5],
		["midhat", "street", "Souq Medhat Pasha", 0.5],
		["asronieh", "street", "Al-Asronieh Street", 0.5],
		["bein_assourain", "street", "Bein Assourain Lane", 0.5],
		["via_recta", "street", "Souq Madhat - Basha Street - Via Recta", 0.4],
		["qeimarieh", "street", "Al-Qeimarieh Street", 0.5],
		["qurawi", "street", "Al Qurawi Street", 0.5],
		# (The Levant's cover in the longest lanes that had none, styles/damascene.gd street_cover.)
		["cover_hamidiyya", "point", "", [-184.0, 1.7, -70.5, -181.1, 0.7, -64.5]],
		["cover_lane", "point", "", [-404.0, 1.7, 204.8, -401.5, 0.7, 198.7]],
	],
	"beirut": [
		["plane_high", "plane", "", [700.0, 600.0]],
		["plane_drop", "plane", "", [160.0, 200.0]],
		["roofs", "plane", "", [90.0, 28.0]],
		["foch", "street", "Foch", 0.5],
		["emir_bechir", "street", "Emir Béchir", 0.5],
		["capucins", "street", "Capucins", 0.5],
		["syria", "street", "Syria Street", 0.5],
		["abu_nasr", "street", "Souq Abu Nasr", 0.5],
		["banques", "street", "Banques", 0.5],
		["cover_parlement", "point", "", [-258.9, 1.7, 62.1, -265.0, 0.6, 64.5]],
		["open_downtown", "point", "", [12.0, 1.7, 36.0, 26.0, 0.6, 8.0]],
	],
	"amman": [
		["plane_high", "plane", "", [700.0, 600.0]],
		["plane_drop", "plane", "", [160.0, 200.0]],
		["roofs", "plane", "", [90.0, 28.0]],
		["faisal", "street", "King Faisal Street", 0.5],
		["souq", "street", "Souq", 0.5],
		["king_ghazi", "street", "King Ghazi Street", 0.5],
		["hashem_khair", "street", "Hashem Khair Street", 0.5],
		["prince_mohammad", "street", "Prince Mohammad Street", 0.4],
		["hashimi", "street", "Al Hashimi Street", 0.5],
		["mudarraj", "street", "Al-Mudarraj Street", 0.5],
		["cover_plaza", "point", "", [325.0, 1.7, -47.5, 319.2, 0.7, -51.9]],
		["open_lot", "point", "", [-200.0, 1.7, -300.0, -184.0, 0.6, -336.0]],
	],
	"baghdad": [
		["plane_high", "plane", "", [700.0, 600.0]],
		["plane_low", "plane", "", [420.0, 260.0]],
		["plane_drop", "plane", "", [160.0, 200.0]],
		["mutanabbi", "street", "Mutanabbi Street", 0.45],
		["rasheed", "street", "Al Rasheed Street", 0.5],
		["rasheed_a", "street", "Al Rasheed Street", 0.03],
		["rasheed_b", "street", "Al Rasheed Street", 0.11],
		["rasheed_c", "street", "Al Rasheed Street", 0.19],
		["rasheed_shops_l", "facade", "Al Rasheed Street", [0.08, 1.0]],
		["rasheed_shops_r", "facade", "Al Rasheed Street", [0.15, -1.0]],
		["qishla", "building", "مبنى القشلة", 0.0],
		["mustansiriya", "building", "المدرسة المستنصرية", 0.0],
		["khulafa", "building", "جامع الخلفاء", 0.0],
		["mutanabbi_a", "street", "Mutanabbi Street", 0.12],
		["mutanabbi_b", "street", "Mutanabbi Street", 0.6],
		["mutanabbi_books", "facade", "Mutanabbi Street", [0.35, 1.0]],
		["bank_qishla_l", "bank", "مبنى القشلة", [4.0, 1.0]],
		["bank_qishla_r", "bank", "مبنى القشلة", [4.0, -1.0]],
		["bank_mustansiriya", "bank", "المدرسة المستنصرية", [4.0, 1.0]],
		["bank_river", "bank", "مبنى القشلة", [2.0, 0.25]],
		["bridge", "street", "Shuhada Bridge", 0.15],
		["bridge_side", "beside", "Shuhada Bridge", [0.5, 70.0, 5.0]],
		["bridge_top", "beside", "Shuhada Bridge", [0.5, 40.0, 30.0]],
		# (Lanes the house footprints were drawn over, Dec 14: a service lane, a footway, a road.)
		["lane_service", "point", "", [85.0, 1.7, 199.82, 104.84, 1.7, 217.45]],
		["lane_footway", "point", "", [-308.95, 1.7, -205.64, -320.04, 1.7, -224.63]],
		["lane_road", "point", "", [502.31, 1.7, 434.21, 516.41, 1.7, 417.32]],
		# (Phase 3 cover, Dec 14: a checkpoint, a generator, a cart on Al-Rasheed; a bookcase on Mutanabbi.)
		["cover_chk", "point", "", [187.97, 1.7, 48.39, 193.41, 0.9, 55.55]],
		["cover_gen", "point", "", [208.57, 1.7, 71.80, 209.94, 0.9, 78.31]],
		["cover_cart", "point", "", [223.71, 1.7, 84.36, 229.57, 0.9, 87.43]],
		["cover_rack", "point", "", [31.11, 1.7, -8.31, 25.87, 0.9, -2.26]],
		# (Phase 3 interiors, Dec 14: inside open houses by Al-Rasheed and Mutanabbi, from just inside the door.)
		["int_0", "point", "", [-47.82, 1.6, -165.04, -52.20, 0.8, -159.20]],
		["int_1", "point", "", [-177.42, 1.6, -252.64, -180.16, 0.8, -248.87]],
		["int_2", "point", "", [-129.85, 1.6, -222.27, -136.29, 0.8, -217.92]],
		["int_3", "point", "", [19.76, 1.6, 5.55, 14.08, 0.8, -3.33]],
		["int_4", "point", "", [50.92, 1.6, -16.34, 57.21, 0.8, -8.01]],
		["int_2n", "point", "", [-133.80, 1.6, -219.60, -133.80, 0.7, -224.60]],
		["int_2e", "point", "", [-133.80, 1.6, -219.60, -128.80, 0.7, -219.60]],
		["int_2s", "point", "", [-133.80, 1.6, -219.60, -133.80, 0.7, -214.60]],
		["int_2w", "point", "", [-133.80, 1.6, -219.60, -138.80, 0.7, -219.60]],
		["int_4n", "point", "", [55.40, 1.6, -10.40, 55.40, 0.7, -15.40]],
		["int_4e", "point", "", [55.40, 1.6, -10.40, 60.40, 0.7, -10.40]],
		["int_4s", "point", "", [55.40, 1.6, -10.40, 55.40, 0.7, -5.40]],
		["int_4w", "point", "", [55.40, 1.6, -10.40, 50.40, 0.7, -10.40]],
		# Upstairs bedrooms (a bed, a wardrobe, a dressing table).
		["up_0", "point", "", [6.84, 5.0, -85.92, 8.76, 4.1, -88.13]],
		["up_1", "point", "", [-43.38, 5.0, -120.29, -45.61, 4.1, -122.19]],
		["up_2", "point", "", [23.65, 5.0, -21.22, 21.03, 4.1, -19.90]],
		["up_3", "point", "", [-106.90, 5.0, -227.90, -105.35, 4.1, -230.38]],
		["up_4", "point", "", [-6.87, 5.0, 27.95, -8.75, 4.1, 30.19]],
		# Across the roofs (washing, coolers, beds), from one and from above.
		["roof_0", "point", "", [6.84, 8.8, -85.92, 30.0, 7.0, -100.0]],
		["roof_1", "point", "", [-30.0, 14.0, -110.0, -10.0, 7.0, -130.0]],
		["roofs_air", "point", "", [-10.0, 38.0, -60.0, 20.0, 6.0, -100.0]],
		["shop_open_0", "point", "", [225.2, 1.7, 86.2, 228.48, 1.3, 81.49]],
		["shop_open_1", "point", "", [249.5, 1.7, 99.2, 245.7, 1.3, 94.86]],
		["shop_open_2", "point", "", [202.3, 1.7, 59.0, 206.68, 1.3, 55.45]],
	],
	"tripoli": [
		["plane_high", "plane", "", [700.0, 600.0]],
		["plane_low", "plane", "", [420.0, 260.0]],
		["plane_drop", "plane", "", [160.0, 200.0]],
		["roofs", "plane", "", [70.0, 28.0]],
		["decumanus", "street", "الديكومانوس الجنوبي", 0.5],
		["daruj", "street", "شارع جامع الدروج", 0.4],
		["shatt", "street", "طريق الشط", 0.5],
		["castle", "building", "السراي الحمراء", 0.0],
		["arch", "building", "قوس ماركوس أوريليوس", 0.0],
		["arch_up", "orbit", "قوس ماركوس أوريليوس", [250.0, 18.0, 12.0]],
		["arch_thru", "orbit", "قوس ماركوس أوريليوس", [243.0, 20.0, 1.7]],
		["arch_thru2", "orbit", "قوس ماركوس أوريليوس", [153.0, 20.0, 1.7]],
		["castle_far", "orbit", "السراي الحمراء", [200.0, 160.0, 25.0]],
		["karamanli", "building", "جامع أحمد باشا القره مانللي", 0.0],
		["gurgi", "building", "جامع قرجي", 0.0],
		# (The corniche where the medina meets the sea: along Beach Road, and from its land side.)
		["corniche", "street", "Beach Road", 0.72],
		["corniche2", "street", "Beach Road", 0.79],
		["corniche_side", "beside", "Beach Road", [0.705, 24.0, 1.7]],
		["corniche_sea", "beside", "Beach Road", [0.74, -30.0, 1.7]],
		# (On the promenade by the sea wall, along it; from the rocks; the old harbour's quay.)
		["seawall", "point", "", [300.0, 1.7, -684.0, 230.0, 1.7, -766.0]],
		["seawall2", "point", "", [380.0, 1.7, -656.0, 440.0, 1.7, -705.0]],
		["seawall_rocks", "point", "", [262.0, 3.0, -738.0, 300.0, 1.0, -690.0]],
		["seawall_nest", "point", "", [321.68, 1.7, -655.2, 326.5, 0.4, -663.7]],
		# (Martyrs' Square by the castle: the widest open ground in the fighting area.)
		["square_open", "point", "", [300.0, 3.0, -560.0, 360.0, 1.0, -490.0]],
		["square_air", "point", "", [250.0, 70.0, -600.0, 360.0, 0.0, -500.0]],
		["street_fruit", "point", "", [299.5, 1.7, -366.2, 308.5, 0.5, -362.1]],
		["blvd_kiosk", "point", "", [128.9, 1.7, -698.7, 141.5, 1.3, -688.8]],
		["blvd_column", "point", "", [201.4, 1.7, -681.7, 193.6, 1.4, -688.0]],
		["harbour", "point", "", [430.0, 1.7, -560.0, 380.0, 1.7, -505.0]],
		["harbour_boats", "point", "", [468.0, 2.2, -549.0, 505.0, 1.0, -515.0]],
		# (A lane a house stood across till part 17: MaghrebiStyle.clear_roads.)
		["road_a", "point", "", [-90.5, 1.7, -722.3, -56.8, 1.7, -655.4]],
		["medina_lane", "point", "", [21.0, 1.7, -584.6, 34.1, 4.0, -590.8]],
	],
	"algiers": [
		["plane_high", "plane", "", [700.0, 600.0]],
		# (Along two boulevards' pavements, past their planters.)
		["blvd_a", "point", "", [500.4, 1.7, -1.09, 501.6, 1.0, 22.88]],
		["blvd_b", "point", "", [-6.62, 1.7, 142.89, -4.87, 1.0, 166.83]],
		["street_lane", "point", "", [473.0, 1.7, 9.8, 464.2, 0.5, 13.7]],
		["square_open", "point", "", [530.0, 3.0, -110.0, 560.0, 1.0, -80.0]],
		["ramp_slim", "point", "", [129.0, 1.7, -334.2, 117.0, 1.3, -336.9]],
		["car_park", "point", "", [385.0, 30.0, -285.0, 430.0, 0.0, -335.0]],
		# (The round stores in a block of 21 by the harbour, and the round shaft in Martyrs' Square: part 14.)
		["round_block", "point", "", [445.0, 45.0, -170.0, 481.0, 0.0, -221.0]],
		["round_shaft", "point", "", [525.0, 1.7, -30.0, 544.2, 3.0, -45.8]],
		["plane_low", "plane", "", [420.0, 260.0]],
		["plane_drop", "plane", "", [160.0, 200.0]],
		["hamidouche", "street", "نهج سيدي إدريس حميدوش", 0.5],
		["arbadji", "street", "نهج عبد الرحمان عربجي", 0.5],
		["ketchaoua", "building", "جامع كتشاوة", 0.0],
		["ahmed_pacha", "building", "دار أحمد باشا", 0.0],
		# (Across the square at the metro's pavilion: a "building" view stood on its wall's corner.)
		["martyrs", "orbit", "Place des Martyrs", [10.0, 42.0, 1.7]],
		["martyrs2", "orbit", "Place des Martyrs", [100.0, 38.0, 1.7]],
		["martyrs3", "orbit", "Place des Martyrs", [280.0, 38.0, 1.7]],
		# (The boulevards round the Casbah where a player lands too.)
		["victory", "street", "Victory Boulevard", 0.5],
		["rampe", "street", "Rampe Louni Arezki", 0.5],
		["hahad", "street", "Hahad Abderezzak Boulevard", 0.5],
		["bouzrima", "street", "Ahmed Bouzrima Street", 0.5],
		# (Lanes whose houses stand out over them on logs, part 18: MaghrebiStyle.juts.)
		["casbah_lane", "point", "", [94.0, 1.7, 34.1, 114.0, 4.0, 34.1]],
		# (Place des Martyrs from above: its five pieces and the paths between them.)
		["martyrs_air", "point", "", [470.0, 60.0, -190.0, 540.0, 0.0, -60.0]],
	],
	"khartoum": [
		["plane_drop", "plane", "", [160.0, 200.0]],
		["baladiya", "near", "Al Baladiya Avenue", 0.0],
		["mak_nimr", "near", "Al Mak Nimr Street", 0.0],
		["nugumi", "near", "Al Nugumi Street", 0.0],
		["sayed_abdel_rahman", "near", "Sayed Abdel Rahman Avenue", 0.0],
		["atbara", "near", "Atbara Street", 0.0],
		["abu_sin", "near", "Abu Sin Street", 0.0],
		["zubeir_pasha", "near", "Zubeir Pasha Street", 0.0],
	],
	"cairo": [
		["plane_drop", "plane", "", [160.0, 200.0]],
		["muizz", "near", "Al Moez Ldin Allah Al Fatemi Street", 0.0],
		["gamaliya", "near", "Al Gmalya Street", 0.0],
		["beit_al_qady", "near", "Beit Al Qady Street", 0.0],
		["mashhad", "near", "Al Mashhd Al Husseiny Street", 0.0],
		["azhar", "near", "Al Azhr Street", 0.0],
		["port_said", "near", "Port Said Street", 0.0],
		["zwilah", "near", "Zwilah Alley", 0.0],
	],
	"cairo_downtown": [
		["plane_drop", "plane", "", [160.0, 200.0]],
		["merit", "near", "Merit Pasha Street", 0.0],
		["champollion", "near", "Champollion Street", 0.0],
		["kasr_el_nil", "near", "Kasr El Nil Street", 0.0],
		["talaat_harb", "near", "Talaat Harb Street", 0.0],
		["bassiouni", "near", "Mahmoud Bassiouni Street", 0.0],
		["maamari", "near", "Hussain Pasha Al Maamari Street", 0.0],
		["wasem", "near", "Wasem Hassn Street", 0.0],
		["front_talaat", "facade", "Talaat Harb Street", [0.4, 1.0]],
		["front_kasr", "facade", "Kasr El Nil Street", [0.5, 1.0]],
		["front_kasr_r", "facade", "Kasr El Nil Street", [0.35, -1.0]],
		# (Tahrir Square from its east side, over the lawn to the obelisk and the Mogamma: the
		# tester's desert lot, Dec 19.)
		["tahrir", "point", "", [-215.0, 1.7, -60.0, -280.0, 6.0, -75.0]],
		["tahrir_air", "point", "", [-140.0, 60.0, 40.0, -260.0, 0.0, -70.0]],
		["tahrir_lawn", "point", "", [-244.0, 1.7, -36.0, -290.0, 0.5, -95.0]],
	],
	"riyadh": [
		["plane_drop", "plane", "", [160.0, 200.0]],
		["batha_s", "street", "Al Batha", 0.3],
		["batha_m", "street", "Al Batha", 0.55],
		["batha_n", "street", "Al Batha", 0.8],
		["turki", "street", "Imam Turki bin Abdullah Street", 0.5],
		["thahira", "street", "Al Thahira", 0.5],
		["soweilem", "street", "Al Soweilem", 0.5],
	],
	"riyadh_olaya": [
		["lobby_out", "point", "", [-339.5, 1.7, -279.2, -327.7, 1.2, -284.6]],
		["lobby_in", "point", "", [-322.71, 1.6, -286.88, -338.59, 1.4, -279.62]],
		["fight_top", "point", "", [-256.0, 230.0, -117.0, -256.0, 0.0, -116.0]],
		["kingdom", "walk", "kingdom", 0],
		["kingdom_air", "walk", "kingdom_air", 0],
		["plane_high", "plane", "", [700.0, 600.0]],
		["plane_drop", "plane", "", [160.0, 200.0]],
		["street_0", "near", "", 0],
		["street_1", "near", "", 1],
		["street_2", "near", "", 3],
		["plate_0", "thing", "plates", 0],
		["plate_1", "thing", "plates", 5],
		["light_0", "thing", "lights", 0],
	],
	"abudhabi": [
		["lobby_out", "point", "", [-84.9, 1.7, -243.6, -74.8, 1.2, -251.8]],
		["lobby_in", "point", "", [-70.53, 1.6, -255.27, -84.12, 1.4, -244.23]],
		["plaza_0", "walk", "plaza", 10],
		["plaza_1", "walk", "plaza", 60],
		["plaza_air", "walk", "plaza_air", 30],
		["cultural", "walk", "cultural", 0],
		["cultural_air", "walk", "cultural_air", 0],
		["artisans", "walk", "artisans", 0],
		["tower", "walk", "tower", 0],
		["glass_near", "point", "", [420.0, 30.0, 40.0, 565.0, 110.0, -99.0]],
		["pave_0", "point", "", [-63.0, 1.7, -73.0, -73.0, 0.6, -66.7]],
		["corniche_0", "walk", "corniche", 3],
		["corniche_1", "walk", "corniche", 14],
		["corniche_air", "walk", "corniche_air", 6],
		["plane_high", "plane", "", [700.0, 600.0]],
		["plane_drop", "plane", "", [160.0, 200.0]],
		["street_0", "near", "", 0],
		["street_1", "near", "", 1],
		["street_2", "near", "", 3],
		["plate_0", "thing", "plates", 0],
		["plate_1", "thing", "plates", 5],
		["light_0", "thing", "lights", 0],
	],
	"jeddah_hamra": [
		["lobby_out", "point", "", [-379.8, 1.7, -88.7, -391.6, 1.2, -83.3]],
		["lobby_in", "point", "", [-396.59, 1.6, -81.02, -380.71, 1.4, -88.28]],
		["fight_top", "point", "", [-297.0, 230.0, -232.0, -297.0, 0.0, -231.0]],
		["corniche_0", "walk", "corniche", 3],
		["corniche_1", "walk", "corniche", 14],
		["corniche_air", "walk", "corniche_air", 6],
		["plane_high", "plane", "", [700.0, 600.0]],
		["plane_drop", "plane", "", [160.0, 200.0]],
		["street_0", "near", "", 0],
		["street_1", "near", "", 1],
		["street_2", "near", "", 3],
		["plate_0", "thing", "plates", 0],
		["plate_1", "thing", "plates", 5],
		["light_0", "thing", "lights", 0],
	],
}

## A city with no views of its own: from the plane high, at the jump, and low over the roofs.
const DEFAULT_VIEWS := [
	["plane_high", "plane", "", [700.0, 600.0]],
	["plane_drop", "plane", "", [160.0, 200.0]],
	["roofs", "plane", "", [90.0, 28.0]],
]

var _dir := ""
var _tag := "now"


func _ready() -> void:
	var arg := String(GameState.cli.get("spot-shots", "")).split(",")
	_dir = arg[0]
	if arg.size() > 1:
		_tag = arg[1]
	DirAccess.make_dir_recursive_absolute(_dir)
	Settings.auto_graphics = false
	Settings.graphics = clampi(int(GameState.cli.get("gfx", Quality.MEDIUM)), 0, 3)
	Settings.changed.emit()
	_run.call_deferred()


func _run() -> void:
	var r: Node = await Capture.wait_for_play(get_tree())
	if r == null:
		return
	var city := r.map as CityMap
	if city == null:
		print("SPOT: not a city map")
		get_tree().quit(1)
		return
	for layer in r.find_children("*", "CanvasLayer", true, false):
		(layer as CanvasLayer).visible = false
	var total := 0.0
	for k: String in city.build_times:
		total += float(city.build_times[k])
	var kinds := {}
	for b: Dictionary in city.data["buildings"]:
		kinds[b["kind"]] = int(kinds.get(b["kind"], 0)) + 1
	print("SPOT build total_ms=%d buildings=%d streets=%d kinds=%s size=%s" % [total, city.data["buildings"].size(), city.data["streets"].size(), kinds, city.data["size"]])
	var slow: Array = city.build_times.keys()
	slow.sort_custom(func(a: String, b: String) -> bool: return float(city.build_times[a]) > float(city.build_times[b]))
	print("SPOT meta %s" % [city.get_meta_list().map(func(k: StringName) -> String: return "%s=%s" % [k, str(city.get_meta(k)).left(140)])])
	if city.props.has("seafront"):
		print("SPOT seafront %s" % [city.props["seafront"]])
	print("SPOT build slowest %s" % [slow.slice(0, 6).map(func(k: String) -> String: return "%s=%d" % [k, city.build_times[k]])])
	var cam := Camera3D.new()
	cam.far = 4000.0
	add_child(cam)
	var me := r.local_player as Node3D
	# (Its gun in hand kept out of the shots, as the kill camera does.)
	if me and "camera_held" in me:
		me.set("camera_held", true)
	var focus := Vector2(city.data["focus"][0], city.data["focus"][1]) if city.data.has("focus") else Vector2.ZERO
	# (WOW_SPOT_CARS=<n>: n more views, cars_0.., each a few steps from a parked car with others round
	# it; WOW_SPOT_STREET=<n>: street_0.., before the goods and stands that stand solid in the street; WOW_SPOT_SHOPS=<n>: shops_0.., before an open souq shop (OwnWares); WOW_SPOT_POINTS="name:x,y,z,look x,y,z;...": views given by hand.)
	var views: Array = (VIEWS.get(city.city, DEFAULT_VIEWS) as Array) + _car_views(city, focus, int(OS.get_environment("WOW_SPOT_CARS")))
	views += _street_views(city, focus, int(OS.get_environment("WOW_SPOT_STREET")))
	views += _shop_views(city, focus, int(OS.get_environment("WOW_SPOT_SHOPS")))
	views += _door_views(city, focus, int(OS.get_environment("WOW_SPOT_DOORS")))
	views += _own_views(city, focus, int(OS.get_environment("WOW_SPOT_OWN")))
	views += _lamp_views(city, focus, int(OS.get_environment("WOW_SPOT_LAMPS")))
	# (WOW_SPOT_RADIOS=<n>: radio_0.., before the radios by the doors.)
	for i in mini(int(OS.get_environment("WOW_SPOT_RADIOS")), city.radios.places.size()):
		var set_at: Vector3 = city.radios.places[i][0]
		var set_out: Vector2 = city.radios.places[i][1]
		var set_eye := set_at + Vector3(set_out.x, 0.05, set_out.y) * 3.0 + Vector3(-set_out.y, 0, set_out.x) * 1.6
		views.append(["radio_%d" % i, "point", "", [set_eye.x, 1.65, set_eye.z, set_at.x, 1.5, set_at.z]])
	views += _flock_views(r, city, focus, int(OS.get_environment("WOW_SPOT_FLOCKS")))
	for one: String in OS.get_environment("WOW_SPOT_POINTS").split(";", false):
		views.append([one.get_slice(":", 0), "point", "", Array(one.get_slice(":", 1).split_floats(","))])
	for v: Array in views:
		# (WOW_SPOT_ONLY=<text>[,<text>...]: only the views whose names start with one of them.)
		if OS.get_environment("WOW_SPOT_ONLY") != "" and not Array(OS.get_environment("WOW_SPOT_ONLY").split(",")).any(func(o: String) -> bool: return String(v[0]).begins_with(o)):
			continue
		var place := _place(city, v, focus)
		if place.is_empty():
			print("SPOT %s not found" % v[0])
			continue
		var at: Vector3 = place[0]
		var look: Vector3 = place[1]
		cam.near = 2.0 if v[1] == "plane" else 0.05
		cam.global_position = at
		cam.look_at(look)
		cam.current = true
		# (The player out of the view, under the camera: the minimap and the near range follow it.)
		if me:
			me.global_position = Vector3(at.x, 0.1, at.z)
		# (From the plane the air as a player in the plane sees it: Range._clear_air thins the
		# fog there, and these shots' player stands on the ground.)
		var env: Environment = r.get("_env")
		var fog := [env.fog_density, env.fog_height_density, env.ambient_light_energy, env.tonemap_exposure] if env else []
		if env and v[1] == "plane":
			env.fog_density *= float(r.get("AIR_CLEAR"))
			env.fog_height_density *= float(r.get("AIR_CLEAR"))
			# (And the plane's own light, as range._clear_air sets it aboard: the shot had the ground's
			# exposure and shade, brighter than anyone sees it from the plane, Dec 21.)
			env.ambient_light_energy *= float(r.get("AIR_SHADE"))
			env.tonemap_exposure *= float(r.get("AIR_EXPOSURE"))
		# (WOW_SPOT_DOUBLE=<path part>: every shadow caster whose path holds it casts from both sides,
		# to see which single-sided faces leave a shadow short; "all" for every one.)
		var dbl := OS.get_environment("WOW_SPOT_DOUBLE")
		if dbl != "":
			var n_dbl := 0
			for g: Node in get_tree().root.find_children("*", "GeometryInstance3D", true, false):
				var gi := g as GeometryInstance3D
				if gi.cast_shadow == GeometryInstance3D.SHADOW_CASTING_SETTING_ON and (dbl == "all" or str(gi.get_path()).contains(dbl)):
					gi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_DOUBLE_SIDED
					n_dbl += 1
			print("SPOT double-sided casters: %d" % n_dbl)
		# (The player's own camera, made current again when they land or respawn, kept out.)
		var t := 0.0
		while t < 1.5:
			cam.current = true
			# (A flock in the air so many seconds: held there, this machine's frames being slow.)
			if v.size() > 4:
				var fl: Flocks = r.get("flock_play").flocks()
				fl.settle()
				fl.since[v[4]] = v[5]
				if v[5] < Flocks.UP:
					r.get("flock_play").view.rise(v[4])
			await get_tree().process_frame
			t += get_process_delta_time()
		cam.current = true
		await get_tree().process_frame
		# (WOW_SPOT_DUSK=<s>,<s>...: with --wow-time=sunset, the view as night falls on the match (Nightfall), so many
		# seconds in: dusk_<s>.)
		if OS.get_environment("WOW_SPOT_DUSK") != "":
			await _shoot_dusk(r, cam, String(v[0]))
			get_tree().quit()
			return
		var dc := RenderingServer.get_rendering_info(RenderingServer.RENDERING_INFO_TOTAL_DRAW_CALLS_IN_FRAME)
		var ob := RenderingServer.get_rendering_info(RenderingServer.RENDERING_INFO_TOTAL_OBJECTS_IN_FRAME)
		var pr := RenderingServer.get_rendering_info(RenderingServer.RENDERING_INFO_TOTAL_PRIMITIVES_IN_FRAME)
		var img := get_viewport().get_texture().get_image()
		var path := _dir.path_join("%s_%s.png" % [_tag, v[0]])
		if img == null or img.is_empty() or img.save_png(path) != OK:
			push_error("Could not capture " + path)
			get_tree().quit(1)
			return
		print("SPOT %s draw_calls=%d objects=%d primitives=%d at=%s look=%s" % [v[0], dc, ob, pr, at, look])
		# (WOW_SPOT_CASTERS=1: the shadow casters drawn only from some way off, visibility_range_begin
		# over 0, within 60 m: what the far shadow split draws that the near one does not.)
		if OS.get_environment("WOW_SPOT_SUNRAY") == "1":
			var sun: DirectionalLight3D = get_tree().root.find_children("*", "DirectionalLight3D", true, false)[0]
			var to_sun: Vector3 = sun.global_transform.basis.z
			var fwd: Vector3 = (-cam.global_transform.basis.z * Vector3(1, 0, 1)).normalized()
			var right: Vector3 = fwd.cross(Vector3.UP)
			print("SUNRAY to_sun %s elev %.1f" % [str(to_sun), rad_to_deg(asin(to_sun.y))])
			var space: PhysicsDirectSpaceState3D = cam.get_world_3d().direct_space_state
			for dd in [2.0, 4.0, 6.0, 8.0, 10.0, 15.0, 20.0]:
				var line := ""
				for lat in [-20.0, -15.0, -10.0, -5.0, 0.0, 5.0]:
					var gp: Vector3 = cam.global_position * Vector3(1, 0, 1) + fwd * dd + right * lat + Vector3(0, 0.1, 0)
					var h := space.intersect_ray(PhysicsRayQueryParameters3D.create(gp, gp + to_sun * 300.0, 0xFFFFFFFF))
					line += (" %5.0f" % (h["position"] as Vector3).distance_to(gp)) if not h.is_empty() else "     -"
				print("SUNRAY d %.0f:%s" % [dd, line])
		if OS.get_environment("WOW_SPOT_CASTERS") == "1":
			var counts := {}
			for g: Node in get_tree().root.find_children("*", "GeometryInstance3D", true, false):
				var gi := g as GeometryInstance3D
				var aabb := gi.get_aabb()
				var gc: Vector3 = gi.global_transform * aabb.get_center()
				var off: String = OS.get_environment("WOW_SPOT_NOCAST")
				if off != "" and gi.cast_shadow != GeometryInstance3D.SHADOW_CASTING_SETTING_OFF and str(gi.get_path()).contains(off):
					gi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
				if gi.cast_shadow != GeometryInstance3D.SHADOW_CASTING_SETTING_OFF and gi.is_visible_in_tree() and (gi.visibility_range_begin > 0.0 or OS.get_environment("WOW_SPOT_CASTERS_ALL") == "1"):
					var mesh: Mesh = (gi as MultiMeshInstance3D).multimesh.mesh if gi is MultiMeshInstance3D and (gi as MultiMeshInstance3D).multimesh else (gi.get("mesh") as Mesh)
					var key := "%s %s begin %.0f end %.0f mesh %s size %s mat %s" % [gi.get_parent().name, "only" if gi.cast_shadow == GeometryInstance3D.SHADOW_CASTING_SETTING_SHADOWS_ONLY else "", gi.visibility_range_begin, gi.visibility_range_end,
						mesh.resource_name if mesh else "-", str(mesh.get_aabb().size.round()) if mesh else "-", str(gi.material_override.resource_path if gi.material_override else (mesh.surface_get_material(0).resource_name if mesh and mesh.get_surface_count() > 0 and mesh.surface_get_material(0) else "-"))]
					counts[key] = int(counts.get(key, 0)) + 1
			for k: String in counts:
				print("CASTER %s x%d" % [k, counts[k]])
		# (WOW_SPOT_FALL=1: the building in the middle of the view brought down by the shelling
		# (Range.bring_down), frames saved through its fall and after, with their counts.)
		if OS.get_environment("WOW_SPOT_FALL") == "1":
			await _shoot_fall(r, city, cam, v[0])
		# (WOW_SPOT_MS=1: the view's render time, CPU and GPU, averaged over 20 frames: on this
		# machine's software GL a relative number, for before / after on the same machine.)
		if OS.get_environment("WOW_SPOT_MS") == "1":
			var vp := get_viewport().get_viewport_rid()
			RenderingServer.viewport_set_measure_render_time(vp, true)
			var cpu := 0.0
			var gpu := 0.0
			# (The quickest frame too: a busy machine only ever adds to one.)
			var least := INF
			var started := 0
			for f in 24:
				if f == 4:
					started = Time.get_ticks_usec()
				cam.current = true
				await get_tree().process_frame
				if f >= 4:
					cpu += RenderingServer.viewport_get_measured_render_time_cpu(vp)
					gpu += RenderingServer.viewport_get_measured_render_time_gpu(vp)
					least = minf(least, RenderingServer.viewport_get_measured_render_time_gpu(vp))
			var elapsed := Time.get_ticks_usec() - started
			print("SPOT %s wall_fps=%.2f wall_ms=%.2f frames=20 tier=%s" % [v[0], 20000000.0 / maxf(1, elapsed), elapsed / 20000.0, Settings.graphics])
			RenderingServer.viewport_set_measure_render_time(vp, false)
			print("SPOT %s render_ms cpu=%.1f gpu=%.1f least=%.1f" % [v[0], cpu / 20.0, gpu / 20.0, least])
		if OS.get_environment("WOW_SPOT_DEPTH") == "1" and v[0] == "fight_top" and Settings.graphics == Quality.HIGH:
			var saved := await _check_depth(cam, v[0])
			if not saved:
				get_tree().quit(1)
				return
		# (WOW_SPOT_BREAKDOWN=1: which nodes those draw calls come from, roughly: every visible
		# mesh inside the view and its visibility range, its surfaces summed by parent name.)
		if OS.get_environment("WOW_SPOT_BREAKDOWN") == "1":
			_breakdown(cam, String(v[0]))
			for k3: String in _anon_seen:
				print("SPOT anon %s %s" % [k3, _anon_seen[k3]])
			_anon_seen.clear()
		# (WOW_SPOT_ABLATE=1: what each kind of mesh really costs in this view: hidden one kind at a
		# time, the frame's primitives and draw calls measured again.)
		if OS.get_environment("WOW_SPOT_ABLATE") == "1":
			await _ablate(String(v[0]), pr, dc)
		if env:
			env.fog_density = fog[0]
			env.fog_height_density = fog[1]
			env.ambient_light_energy = fog[2]
			env.tonemap_exposure = fog[3]
	print("SPOT done")
	get_tree().quit()


## WOW_SPOT_DEPTH=1 with fight_top on High. Keep the original street mesh and
## compare the player's 3 cm plane, the spot camera's 5 cm and 30 cm. Repeat
## the first distance so time-dependent effects can be distinguished from
## changes in projected depth. No gameplay camera is changed.
func _check_depth(cam: Camera3D, view: String) -> bool:
	var previous := cam.near
	var was_paused := get_tree().paused
	get_tree().paused = true
	var saved := true
	for trial: String in ["player", "spot", "raised", "repeat"]:
		cam.near = 0.30 if trial == "raised" else (previous if trial == "spot" else 0.03)
		for i in 3:
			await RenderingServer.frame_post_draw
		var start := Time.get_ticks_usec()
		for i in 20:
			await RenderingServer.frame_post_draw
		var elapsed := Time.get_ticks_usec() - start
		var calls := RenderingServer.get_rendering_info(RenderingServer.RENDERING_INFO_TOTAL_DRAW_CALLS_IN_FRAME)
		var objects := RenderingServer.get_rendering_info(RenderingServer.RENDERING_INFO_TOTAL_OBJECTS_IN_FRAME)
		var primitives := RenderingServer.get_rendering_info(RenderingServer.RENDERING_INFO_TOTAL_PRIMITIVES_IN_FRAME)
		var path := _dir.path_join("%s_%s_%s.png" % [_tag, view, trial])
		var image := get_viewport().get_texture().get_image()
		if image == null or image.is_empty() or image.save_png(path) != OK:
			push_error("Could not capture " + path)
			saved = false
			break
		print("SPOT depth " + JSON.stringify({
			"view": view, "trial": trial, "near": snappedf(cam.near, 0.01), "camera": str(cam.global_position),
			"tier": Settings.graphics, "draw_calls": calls, "objects": objects, "primitives": primitives,
			"paused": get_tree().paused, "frames": 20, "elapsed_us": elapsed,
		}))
	cam.near = previous
	get_tree().paused = was_paused
	return saved


## `n` views of parked cars near the fighting area: from the front corner of a car with the most
## others within 16 m, at eye height, out of the buildings, no two within 60 m.
static func _car_views(city: CityMap, focus: Vector2, n: int) -> Array:
	var found: Array = []
	for c: Array in city.cars:
		var at: Vector2 = c[0]
		if at.distance_to(focus) > 260.0:
			continue
		var near := 0
		for o: Array in city.cars:
			near += 1 if (o[0] as Vector2).distance_to(at) < 16.0 else 0
		found.append([near * 100.0 - at.distance_to(focus) * 0.5, at, c[1]])
	found.sort_custom(func(a: Array, b: Array) -> bool: return a[0] > b[0])
	var out: Array = []
	var taken: Array[Vector2] = []
	for f: Array in found:
		if out.size() >= n:
			break
		var at: Vector2 = f[1]
		if taken.any(func(t: Vector2) -> bool: return t.distance_to(at) < 60.0):
			continue
		var dir: Vector2 = f[2]
		var side := Vector2(dir.y, -dir.x)
		for e: Vector2 in [dir * 4.0 + side * 2.6, dir * 4.0 - side * 2.6, -dir * 4.0 + side * 2.6, -dir * 4.0 - side * 2.6]:
			var eye := at + e
			if city._in_building(eye) or city._in_building(at + e * 0.6) or city._in_a_car(eye, 0.6):
				continue
			taken.append(at)
			out.append(["cars_%d" % out.size(), "point", "", [eye.x, 1.6, eye.y, at.x, 0.7, at.y]])
			break
	return out


func _shoot_dusk(r: Node, cam: Camera3D, view: String) -> void:
	var fall: Nightfall = r.get("nightfall")
	print("SPOT dusk: may fall %s" % fall.may())
	for k in 2:
		var tt := Time.get_ticks_usec()
		fall.told(Nightfall.TURN - 0.1)
		fall._go(0.05)
		var a := Time.get_ticks_usec()
		(r.map as CityMap).set_night(true)
		var b := Time.get_ticks_usec()
		(r.map as CityMap).show_lights()
		var c := Time.get_ticks_usec()
		r.call("set_sky")
		print("SPOT dusk cost: night %.1f lights %.1f sky %.1f ms" % [(b - a) / 1000.0, (c - b) / 1000.0, (Time.get_ticks_usec() - c) / 1000.0])
		fall.back()
	fall.told(0.0)
	for one: String in OS.get_environment("WOW_SPOT_DUSK").split(","):
		var took := Time.get_ticks_usec()
		var worst := 0
		while fall.t < float(one) and fall.t < Nightfall.NIGHT:
			var t0 := Time.get_ticks_usec()
			fall._go(Nightfall.STEP)
			worst = maxi(worst, Time.get_ticks_usec() - t0)
			if fall.turned:
				r.call("_lights_step", Nightfall.STEP)
		for i in 6:
			cam.current = true
			await get_tree().process_frame
		get_viewport().get_texture().get_image().save_png(_dir.path_join("%s_%s_dusk_%s.png" % [_tag, view, one]))
		print("SPOT dusk %s: t %.1f turned %s, the worst step %.1f ms" % [one, fall.t, fall.turned, worst / 1000.0])


## The `n` lit street lamps nearest the fighting area's middle, from 11 m off in the open (WOW_SPOT_LAMPS=<n>: lamp_0, ...).
static func _lamp_views(city: CityMap, focus: Vector2, n: int) -> Array:
	var out: Array = []
	if n <= 0 or city.lights == null:
		return out
	var lamps: Array[Vector2] = []
	for i in city.lights.spots.size():
		if city.lights.kinds[i] == CityLights.STREET:
			lamps.append(Vector2(city.lights.spots[i].x, city.lights.spots[i].z))
	lamps.sort_custom(func(a: Vector2, b: Vector2) -> bool: return focus.distance_to(a) < focus.distance_to(b))
	for at in lamps:
		if out.size() >= n:
			break
		for k in 16:
			var e := at + Vector2.from_angle(TAU * k / 16.0) * 15.0
			if range(-3, 12).all(func(j: int) -> bool: return not city._in_building(at.lerp(e, j / 11.0))) and not lamps.any(func(o: Vector2) -> bool: return o.distance_to(e) < 3.0):
				out.append(["lamp_%d" % out.size(), "point", "", [e.x, 1.6, e.y, at.x, 2.9, at.y]])
				break
	return out


## The `n` flocks (Flocks) nearest the fighting area's middle: feeding, going up, and wheeling over the roofs
## (WOW_SPOT_FLOCKS=<n>: flock_0, flock_0_up, flock_0_air, ...).
static func _flock_views(r: Node, city: CityMap, focus: Vector2, n: int) -> Array:
	var out: Array = []
	var fl: Flocks = r.get("flock_play").flocks() if n > 0 else null
	if fl == null:
		return out
	print("SPOT flocks %d" % fl.places.size())
	var order := range(fl.places.size())
	order.sort_custom(func(a: int, b: int) -> bool: return focus.distance_to(fl.places[a][0]) < focus.distance_to(fl.places[b][0]))
	for i: int in order.slice(0, n):
		var at: Vector2 = fl.places[i][0]
		var eye := at + Vector2(4.5, 0)
		for k in 12:
			var e := at + Vector2.from_angle(TAU * k / 12.0) * 5.0
			if range(1, 6).all(func(j: int) -> bool: return not city._in_building(at.lerp(e, j / 5.0))):
				eye = e
				break
		var tag := "flock_%d" % (out.size() / 3)
		out.append([tag, "point", "", [eye.x, 1.3, eye.y, at.x, 0.2, at.y], i, 1000.0])
		out.append([tag + "_up", "point", "", [eye.x, 1.6, eye.y, at.x, 3.2, at.y], i, 1.5])
		var back := at + (eye - at) * 1.6
		out.append([tag + "_air", "point", "", [back.x, 1.6, back.y, at.x, float(fl.places[i][1]) * 0.8, at.y], i, 9.0])
	return out


## `n` views of the souqs' open shops (OwnWares.Batch.front) nearest the fighting area, each from
## 3.4 m out in the street and a little along it, no two within 25 m.
func _shop_views(city: CityMap, focus: Vector2, n: int) -> Array:
	var found: Array = []
	if n > 0:
		for mi: MeshInstance3D in city.find_children("*", "MeshInstance3D", true, false):
			for s in (mi.mesh.get_surface_count() if mi.mesh else 0):
				var m := mi.get_active_material(s) as ShaderMaterial
				if m == null or m.shader == null or not m.shader.resource_path.ends_with("own_wares.gdshader"):
					continue
				var a := mi.mesh.surface_get_arrays(s)
				for i in (a[Mesh.ARRAY_VERTEX] as PackedVector3Array).size():
					if (a[Mesh.ARRAY_COLOR] as PackedColorArray)[i].a < 0.5 and fract_low(a[Mesh.ARRAY_TEX_UV][i]):
						var v: Vector3 = mi.global_transform * (a[Mesh.ARRAY_VERTEX] as PackedVector3Array)[i]
						found.append([v, (a[Mesh.ARRAY_NORMAL] as PackedVector3Array)[i], (a[Mesh.ARRAY_TEX_UV2] as PackedVector2Array)[i].x, floori((a[Mesh.ARRAY_TEX_UV] as PackedVector2Array)[i].x)])
	print("SPOT open shops %d" % found.size())
	found.sort_custom(func(p: Array, q: Array) -> bool: return Vector2(p[0].x, p[0].z).distance_to(focus) < Vector2(q[0].x, q[0].z).distance_to(focus))
	var out: Array = []
	var taken: Array[Vector3] = []
	for f: Array in found:
		if out.size() >= n:
			break
		var o: Vector3 = f[1]
		var mid: Vector3 = (f[0] as Vector3) + o.cross(Vector3.UP) * float(f[2]) * 0.5
		var eye := mid + o * 3.4 + o.cross(Vector3.UP) * 1.5
		if taken.any(func(t: Vector3) -> bool: return t.distance_to(mid) < 25.0) or city._in_building(Vector2(eye.x, eye.z)):
			continue
		taken.append(mid)
		print("SPOT shops_%d is shop %d POINT shops_%d:%.2f,1.6,%.2f,%.2f,1.1,%.2f;" % [out.size(), f[3], out.size(), eye.x, eye.z, mid.x, mid.z])
		out.append(["shops_%d" % out.size(), "point", "", [eye.x, 1.6, eye.z, mid.x, 1.1, mid.z]])
	return out


## A front's foot on its left: the start of its picture.
static func fract_low(uv: Vector2) -> bool:
	return uv.x - floorf(uv.x) < 0.5 and uv.y < 0.1


var _anon_seen := {}
func _breakdown(cam: Camera3D, view: String) -> void:
	var planes := cam.get_frustum()
	var groups := {}
	# (WOW_SPOT_TRIS=1: the same groups by their triangles, at full detail, multimeshes times their
	# instances: an upper bound on what each sends, to see where the primitives come from.)
	var tris := {}
	var count_tris := OS.get_environment("WOW_SPOT_TRIS") == "1"
	var stack: Array[Node] = [get_tree().root]
	while not stack.is_empty():
		var n: Node = stack.pop_back()
		for c in n.get_children():
			stack.append(c)
		var g := n as GeometryInstance3D
		if g == null or not g.is_visible_in_tree():
			continue
		var box := g.global_transform * g.get_aabb()
		var inside := true
		for pl: Plane in planes:
			var far := box.get_support(-pl.normal)
			if pl.is_point_over(far):
				inside = false
				break
		if not inside:
			continue
		var d := cam.global_position.distance_to(box.get_center())
		if g.visibility_range_end > 0.0 and d > g.visibility_range_end + g.visibility_range_end_margin:
			continue
		if g.visibility_range_begin > 0.0 and d < g.visibility_range_begin:
			continue
		var surf := 1
		if g is MeshInstance3D and (g as MeshInstance3D).mesh:
			surf = (g as MeshInstance3D).mesh.get_surface_count()
		elif g is MultiMeshInstance3D and (g as MultiMeshInstance3D).multimesh and (g as MultiMeshInstance3D).multimesh.mesh:
			surf = (g as MultiMeshInstance3D).multimesh.mesh.get_surface_count()
		var key := "%s/%s" % [n.get_parent().name, String(n.name).rstrip("0123456789")]
		# (The map's own meshes are unnamed, one per chunk and material: told by their material.)
		if String(n.name).begins_with("@") and n.get_parent().name == "Map":
			var mesh: Mesh = (g as MeshInstance3D).mesh if g is MeshInstance3D else ((g as MultiMeshInstance3D).multimesh.mesh if g is MultiMeshInstance3D and (g as MultiMeshInstance3D).multimesh else null)
			for i in (mesh.get_surface_count() if mesh else 0):
				var m: Material = g.material_override
				if m == null and g is MeshInstance3D:
					m = (g as MeshInstance3D).get_active_material(i)
				if m == null:
					m = mesh.surface_get_material(i)
				var k2 := "Map:%s" % _mat_name(m)
				var want := OS.get_environment("WOW_SPOT_LIST")
				if want != "" and want in k2:
					print("SPOT %s list %s size=%s at=%s dist=%d" % [view, k2, box.size.snapped(Vector3.ONE), box.get_center().snapped(Vector3.ONE), int(cam.global_position.distance_to(box.get_center()))])
				groups[k2] = int(groups.get(k2, 0)) + 1
				if count_tris and mesh:
					tris[k2] = int(tris.get(k2, 0)) + _tris(mesh, i) * (((g as MultiMeshInstance3D).multimesh.visible_instance_count if (g as MultiMeshInstance3D).multimesh.visible_instance_count >= 0 else (g as MultiMeshInstance3D).multimesh.instance_count) if g is MultiMeshInstance3D else 1)
			continue
		groups[key] = int(groups.get(key, 0)) + surf
		# (WOW_SPOT_ANON=1: where an unnamed group hangs, its path, its children and its script, once.)
		if OS.get_environment("WOW_SPOT_ANON") == "1" and String(n.get_parent().name).begins_with("@"):
			var p := n.get_parent()
			var k3 := "%s %s %s" % [view, p.get_path(), p.get_script().resource_path if p.get_script() else "-"]
			if not _anon_seen.has(k3):
				_anon_seen[k3] = {}
			var cls := "%s:%s" % [g.get_class(), (g as MeshInstance3D).mesh.get_class() if g is MeshInstance3D and (g as MeshInstance3D).mesh else "-"]
			_anon_seen[k3][cls] = int(_anon_seen[k3].get(cls, 0)) + 1
		if count_tris:
			var mesh2: Mesh = (g as MeshInstance3D).mesh if g is MeshInstance3D else ((g as MultiMeshInstance3D).multimesh.mesh if g is MultiMeshInstance3D and (g as MultiMeshInstance3D).multimesh else null)
			var many := 1
			if g is MultiMeshInstance3D and (g as MultiMeshInstance3D).multimesh:
				var mm := (g as MultiMeshInstance3D).multimesh
				many = mm.visible_instance_count if mm.visible_instance_count >= 0 else mm.instance_count
			for i in (mesh2.get_surface_count() if mesh2 else 0):
				tris[key] = int(tris.get(key, 0)) + _tris(mesh2, i) * many
	var keys := groups.keys()
	keys.sort_custom(func(a, b): return groups[a] > groups[b])
	var parts: Array[String] = []
	for k in keys.slice(0, int(OS.get_environment("WOW_SPOT_BREAKDOWN_N")) if OS.get_environment("WOW_SPOT_BREAKDOWN_N") != "" else 18):
		parts.append("%s=%d" % [k, groups[k]])
	print("SPOT %s breakdown %s" % [view, ", ".join(parts)])
	if count_tris:
		var tk := tris.keys()
		tk.sort_custom(func(a, b): return tris[a] > tris[b])
		var tp: Array[String] = []
		for k in tk.slice(0, 18):
			tp.append("%s=%dk" % [k, int(tris[k]) / 1000])
		print("SPOT %s triangles %s" % [view, ", ".join(tp)])


func _ablate(view: String, pr0: int, dc0: int) -> void:
	var kinds := {}
	var stack: Array[Node] = [get_tree().root]
	while not stack.is_empty():
		var n: Node = stack.pop_back()
		for c in n.get_children():
			stack.append(c)
		var g := n as GeometryInstance3D
		if g == null or not g.visible:
			continue
		var key := String(n.name).rstrip("0123456789-_")
		if String(n.name).begins_with("@") and n.get_parent().name == "Map":
			var mesh: Mesh = (g as MeshInstance3D).mesh if g is MeshInstance3D else ((g as MultiMeshInstance3D).multimesh.mesh if g is MultiMeshInstance3D and (g as MultiMeshInstance3D).multimesh else null)
			var m: Material = g.material_override
			if m == null and mesh and mesh.get_surface_count() > 0:
				m = (g as MeshInstance3D).get_active_material(0) if g is MeshInstance3D else mesh.surface_get_material(0)
			key = "Map:%s" % _mat_name(m)
		elif n.get_parent().name != "Map":
			key = "%s/%s" % [n.get_parent().name.rstrip("0123456789-_"), key]
		if not kinds.has(key):
			kinds[key] = []
		(kinds[key] as Array).append(g)
	var rows: Array = []
	for key: String in kinds:
		for g: GeometryInstance3D in kinds[key]:
			g.visible = false
		for f in 3:
			await RenderingServer.frame_post_draw
		var pr := RenderingServer.get_rendering_info(RenderingServer.RENDERING_INFO_TOTAL_PRIMITIVES_IN_FRAME)
		var dc := RenderingServer.get_rendering_info(RenderingServer.RENDERING_INFO_TOTAL_DRAW_CALLS_IN_FRAME)
		for g: GeometryInstance3D in kinds[key]:
			g.visible = true
		if pr0 - pr > 5000 or dc0 - dc > 3:
			rows.append([key, pr0 - pr, dc0 - dc])
	rows.sort_custom(func(a, b): return a[1] > b[1])
	var parts: Array[String] = []
	for r in rows.slice(0, 22):
		parts.append("%s=%dk/%d" % [r[0], int(r[1]) / 1000, r[2]])
	print("SPOT %s ablate (primitives k/draw calls) %s" % [view, ", ".join(parts)])


func _tris(mesh: Mesh, i: int) -> int:
	if mesh is ArrayMesh:
		var am := mesh as ArrayMesh
		var n := am.surface_get_array_index_len(i)
		return (n if n > 0 else am.surface_get_array_len(i)) / 3
	var a := mesh.surface_get_arrays(i)
	var idx: PackedInt32Array = a[Mesh.ARRAY_INDEX] if a[Mesh.ARRAY_INDEX] != null else PackedInt32Array()
	return (idx.size() if idx.size() > 0 else (a[Mesh.ARRAY_VERTEX] as PackedVector3Array).size()) / 3


func _mat_name(m: Material) -> String:
	if m == null:
		return "none"
	if m.resource_name != "":
		return m.resource_name
	if m is StandardMaterial3D:
		var t := (m as StandardMaterial3D).albedo_texture
		return "std:" + (t.resource_path.get_file() if t else (m as StandardMaterial3D).albedo_color.to_html(false))
	if m is ShaderMaterial:
		var sm := m as ShaderMaterial
		var nm := sm.shader.resource_path.get_file() if sm.shader else "shader"
		for pn in ["albedo_tex", "albedo", "tex", "wall_tex"]:
			var t = sm.get_shader_parameter(pn)
			if t is Texture2D:
				return nm + ":" + (t as Texture2D).resource_path.get_file()
		return nm
	return m.get_class()


func _place(city: CityMap, v: Array, focus: Vector2) -> Array:
	match String(v[1]):
		# (kind "point": `from` [x, y, z, look x, y, z] as it stands.)
		"point":
			var p: Array = v[3]
			return [Vector3(p[0], p[1], p[2]), Vector3(p[3], p[4], p[5])]
		"plane":
			var off: Array = v[3]
			var back := Vector2(-1.0, 1.0).normalized() * float(off[0])
			return [Vector3(focus.x + back.x, float(off[1]), focus.y + back.y), Vector3(focus.x, 0.0, focus.y)]
		"street":
			var pts: Array = []
			for st: Dictionary in city.data["streets"]:
				if String(st["name"]) == v[2] or String(st["name_ar"]) == v[2]:
					if pts.is_empty() or (st["pts"] as Array).size() > pts.size():
						pts = st["pts"]
			if pts.size() < 2:
				return []
			var i := clampi(int(float(v[3]) * (pts.size() - 1)), 0, pts.size() - 2)
			var a := Vector2(pts[i][0], pts[i][1])
			var b := Vector2(pts[i + 1][0], pts[i + 1][1])
			return [Vector3(a.x, 1.7, a.y), Vector3(b.x, 1.9, b.y) + Vector3(b.x - a.x, 0, b.y - a.y).normalized() * 30.0]
		# On the named street where it comes nearest the fighting area's middle, eye height, looking
		# along it (where a player lands; "street" takes the longest piece of that name, often
		# outside the fighting area).
		# Or, with no name (`from` an index), where a player lands: the `from`-th widest street
		# within 220 m of the play centre, from its point nearest the centre.
		"near":
			if String(v[2]) != "":
				var best: Array = []
				var best_d := INF
				for st: Dictionary in city.data["streets"]:
					if String(st["name"]) != v[2] and String(st["name_ar"]) != v[2]:
						continue
					var sp: Array = st["pts"]
					for k in sp.size() - 1:
						var a := Vector2(sp[k][0], sp[k][1])
						var b := Vector2(sp[k + 1][0], sp[k + 1][1])
						if a.distance_to(b) < 12.0:
							continue
						var d := a.lerp(b, 0.5).distance_to(focus)
						if d < best_d:
							best_d = d
							best = [a, b]
				if best.is_empty():
					return []
				var a: Vector2 = best[0]
				var b: Vector2 = best[1]
				return [Vector3(a.x, 1.7, a.y), Vector3(b.x, 1.9, b.y) + Vector3(b.x - a.x, 0, b.y - a.y).normalized() * 30.0]
			else:
				var pc := city.play_centre()
				var found: Array = []
				for st: Dictionary in city.data["streets"]:
					var sp: Array = st["pts"]
					var best := -1
					var bd := INF
					for j in sp.size() - 1:
						var d := Vector2(sp[j][0], sp[j][1]).distance_to(pc)
						if d < bd:
							bd = d
							best = j
					if best >= 0 and bd < 220.0:
						found.append([float(st.get("width", 7.0)), bd, sp, best])
				found.sort_custom(func(x: Array, y: Array) -> bool: return x[0] > y[0] or (x[0] == y[0] and x[1] < y[1]))
				var k := int(v[3])
				if k >= found.size():
					return []
				var sp2: Array = found[k][2]
				var j2: int = found[k][3]
				var a := Vector2(sp2[j2][0], sp2[j2][1])
				var b := Vector2(sp2[j2 + 1][0], sp2[j2 + 1][1])
				var side := (b - a).normalized().orthogonal() * float(found[k][0]) * 0.35
				return [Vector3(a.x + side.x, 1.7, a.y + side.y), Vector3(b.x, 1.9, b.y) + Vector3(b.x - a.x, 0, b.y - a.y).normalized() * 30.0]
		# By one of the things the map noted (`what` "plates" or "lights" of its "street_spots",
		# styles/gulf_street.gd: [where, the street's way]), the `from`-th, from 7 m up the street.
		"thing":
			var all: Dictionary = city.get_meta("street_spots", {})
			var list: Array = all.get(v[2], [])
			if int(v[3]) >= list.size():
				return []
			var p: Vector2 = list[int(v[3])][0]
			var d: Vector2 = list[int(v[3])][1]
			var eye := p - d * 7.0 - d.orthogonal() * 1.5
			if (list[int(v[3])] as Array).size() > 2:
				# (From the street it stands by: up it 6 m, halfway out from its middle.)
				var c: Vector2 = list[int(v[3])][2]
				eye = c - d * 6.0 + (p - c) * 0.5
			return [Vector3(eye.x, 1.7, eye.y), Vector3(p.x, 2.4, p.y)]
		# Along one of the map's noted walks (its "walk_spots" `what` list of [where, way, sea]: the
		# corniche's promenade, styles/gulf_corniche.gd), the `from`-th: down it at eye height, or
		# (`what` ending "_air") from 70 m up behind the road, out over it to the sea.
		"walk":
			var all: Dictionary = city.get_meta("walk_spots", {})
			var air := String(v[2]).ends_with("_air")
			var list: Array = all.get(String(v[2]).trim_suffix("_air"), [])
			if list.is_empty():
				return []
			var e: Array = list[clampi(int(v[3]), 0, list.size() - 1)]
			var p: Vector2 = e[0]
			var d: Vector2 = e[1]
			var sea: Vector2 = e[2]
			if air:
				var eye := p - sea * 130.0 - d * 60.0
				var at := p + sea * 40.0 + d * 40.0
				return [Vector3(eye.x, 75.0, eye.y), Vector3(at.x, 0.0, at.y)]
			var to := p + d * 30.0 + sea * 2.0
			# (A tall landmark's view looks up at it: its fourth, the height looked at 30 m out.)
			var up := float(e[3]) if e.size() > 3 else 1.6
			return [Vector3(p.x, 1.7, p.y), Vector3(to.x, up, to.y)]
		# Off to one side of a named street's point (`from` [share, metres aside, metres up]),
		# looking back at it: a bridge from the river bank.
		"beside":
			var pts: Array = []
			for st: Dictionary in city.data["streets"]:
				if String(st["name"]) == v[2] and (pts.is_empty() or (st["pts"] as Array).size() > pts.size()):
					pts = st["pts"]
			if pts.size() < 2:
				return []
			var arg: Array = v[3]
			var at := float(arg[0]) * (pts.size() - 1)
			var i := clampi(int(at), 0, pts.size() - 2)
			var a := Vector2(pts[i][0], pts[i][1])
			var b := Vector2(pts[i + 1][0], pts[i + 1][1])
			var m := a.lerp(b, at - i)
			var side := (b - a).normalized().orthogonal() * float(arg[1])
			return [Vector3(m.x + side.x, float(arg[2]), m.y + side.y), Vector3(m.x, 0.0, m.y)]
		# From the middle of a named street (`from` [share, side +1 / -1]), at eye height, looking
		# across at the fronts on that side half-way along: a street's shops.
		"facade":
			var pts: Array = []
			for st: Dictionary in city.data["streets"]:
				if String(st["name"]) == v[2] and (pts.is_empty() or (st["pts"] as Array).size() > pts.size()):
					pts = st["pts"]
			if pts.size() < 2:
				return []
			var arg: Array = v[3]
			var at := float(arg[0]) * (pts.size() - 1)
			var i := clampi(int(at), 0, pts.size() - 2)
			var a := Vector2(pts[i][0], pts[i][1])
			var b := Vector2(pts[i + 1][0], pts[i + 1][1])
			var m := a.lerp(b, at - i)
			var dir := (b - a).normalized()
			var look := m + dir.orthogonal() * float(arg[1]) * 12.0 + dir * 6.0
			var from := m - dir.orthogonal() * float(arg[1]) * 2.0 - dir * 6.0
			return [Vector3(from.x, 1.7, from.y), Vector3(look.x, 2.6, look.y)]
		# On the river bank nearest a named building (`from` [metres in from the water, along +1 /
		# -1]), at eye height, looking along the bank.
		"bank":
			for bd: Dictionary in city.data["buildings"]:
				if String(bd["name"]) != v[2] and String(bd["name_ar"]) != v[2]:
					continue
				var c := CityMap._centroid(CityMap._poly(bd["poly"]))
				var q := Vector2.INF
				for wd: Dictionary in city.data.get("water", []):
					var wp := CityMap._poly(wd["poly"])
					for k in wp.size():
						var e := Geometry2D.get_closest_point_to_segment(c, wp[k], wp[(k + 1) % wp.size()])
						if q == Vector2.INF or e.distance_to(c) < q.distance_to(c):
							q = e
				if q == Vector2.INF:
					return []
				var arg: Array = v[3]
				var inland := (c - q).normalized()
				var eye := q + inland * float(arg[0])
				var along := inland.orthogonal() * float(arg[1])
				var look := eye + along * 30.0 - inland * 4.0
				return [Vector3(eye.x, 1.7, eye.y), Vector3(look.x, 1.2, look.y)]
			return []
		# From a point of the map ([x, z, metres up, look x, look z]), looking at another at 1.5 m:
		# a place no street or building names (a bank of the sea).
		"point":
			var arg: Array = v[3]
			return [Vector3(float(arg[0]), float(arg[2]), float(arg[1])), Vector3(float(arg[3]), 1.5, float(arg[4]))]
		# Round a named building ([degrees round, metres off, metres up]), looking at its middle.
		"orbit":
			for bd: Dictionary in city.data["buildings"]:
				if String(bd["name"]) != v[2] and String(bd["name_ar"]) != v[2]:
					continue
				var c := CityMap._centroid(CityMap._poly(bd["poly"]))
				var arg: Array = v[3]
				var off := Vector2.from_angle(deg_to_rad(float(arg[0]))) * float(arg[1])
				return [Vector3(c.x + off.x, float(arg[2]), c.y + off.y), Vector3(c.x, 4.0, c.y)]
			return []
		"building":
			for bd: Dictionary in city.data["buildings"]:
				if String(bd["name"]) != v[2] and String(bd["name_ar"]) != v[2]:
					continue
				var c := CityMap._centroid(CityMap._poly(bd["poly"]))
				var best := Vector2.INF
				for st: Dictionary in city.data["streets"]:
					for q: Array in st["pts"]:
						var p := Vector2(q[0], q[1])
						var d := p.distance_to(c)
						if d > 15.0 and d < 80.0 and (best == Vector2.INF or d < best.distance_to(c)):
							best = p
				if best == Vector2.INF:
					return []
				return [Vector3(best.x, 1.7, best.y), Vector3(c.x, 5.0, c.y)]
	return []


func _wait(s: float) -> void:
	await get_tree().create_timer(s).timeout


func _shoot_fall(r: Node, city: CityMap, cam: Camera3D, view: String) -> void:
	# (The tallest that can fall 25 to 90 m off, within 20 degrees of the view's middle.)
	var from := Vector2(cam.global_position.x, cam.global_position.z)
	var ahead := Vector2(-cam.global_basis.z.x, -cam.global_basis.z.z).normalized()
	var id := -1
	for k in city.falls.size():
		var c: Vector2 = city.falls[k][4]
		var d := from.distance_to(c)
		if d < 25.0 or d > 90.0 or absf(ahead.angle_to(c - from)) > deg_to_rad(20.0):
			continue
		if id < 0 or float(city.falls[k][1]) > float(city.falls[id][1]):
			id = k
	print("SPOT %s fall building=%d height=%.1f" % [view, id, float(city.falls[id][1]) if id >= 0 else 0.0])
	# (With WOW_SPOT_FALL_NEAR the building is searched for below, wherever the view looks.)
	if id < 0 and OS.get_environment("WOW_SPOT_FALL_NEAR") == "":
		return
	if id >= 0:
		print("SPOT %s fall centre=%s from=%s" % [view, city.falls[id][4], from])
	# (WOW_SPOT_FALL_NEAR=<m>: the tallest building within 150 m that a street point about that far
	# from it sees whole (a ray from a player's eye at it meets its own wall first), the camera
	# there looking at it.)
	var near := float(OS.get_environment("WOW_SPOT_FALL_NEAR")) if OS.get_environment("WOW_SPOT_FALL_NEAR") != "" else 0.0
	if near > 0.0:
		var space := cam.get_world_3d().direct_space_state
		var best := -1
		var eye := Vector3.ZERO
		for k in city.falls.size():
			var c: Vector2 = city.falls[k][4]
			if city.falls[k][7] or from.distance_to(c) > 150.0 or (best >= 0 and float(city.falls[k][1]) <= float(city.falls[best][1])):
				continue
			var grown := Geometry2D.offset_polygon(city.falls[k][0], 0.6)
			if grown.is_empty():
				continue
			for w: Vector3 in city.waypoints:
				var d := Vector2(w.x, w.z).distance_to(c)
				if d < near * 0.8 or d > near * 1.25:
					continue
				var e := Vector3(w.x, 1.7, w.z)
				var q := PhysicsRayQueryParameters3D.create(e, Vector3(c.x, float(city.falls[k][1]) * 0.5, c.y))
				var hit := space.intersect_ray(q)
				if not hit.is_empty() and Geometry2D.is_point_in_polygon(Vector2(hit["position"].x, hit["position"].z), grown[0]):
					best = k
					eye = e
					break
		if best >= 0:
			id = best
			var c2: Vector2 = city.falls[id][4]
			# (WOW_SPOT_FALL_UP=<m>: that much higher, looking down at it.)
			cam.global_position = eye + Vector3.UP * float(OS.get_environment("WOW_SPOT_FALL_UP") if OS.get_environment("WOW_SPOT_FALL_UP") != "" else "0")
			cam.look_at(Vector3(c2.x, float(city.falls[id][1]) * 0.4, c2.y))
		if id < 0:
			print("SPOT %s fall none to see" % view)
			return
		print("SPOT %s fall seen building=%d height=%.1f eye=%s" % [view, id, float(city.falls[id][1]), eye])
		var settle := 0.0
		while settle < 1.5:
			cam.current = true
			await get_tree().process_frame
			settle += get_process_delta_time()
		get_viewport().get_texture().get_image().save_png(_dir.path_join("%s_%s_fall_00.png" % [_tag, view]))
	var tagged := 0
	for mi in city.find_children("*", "MeshInstance3D", false, false):
		var m := (mi as MeshInstance3D).mesh
		if m is ArrayMesh and m.get_surface_count() > 0 and ((m as ArrayMesh).surface_get_format(0) & Mesh.ARRAY_FORMAT_CUSTOM0) != 0:
			tagged += 1
	print("SPOT %s fall tagged meshes=%d" % [view, tagged])
	if OS.get_environment("WOW_SPOT_FALL_ALL") == "1":
		for k in city.falls.size():
			if from.distance_to(city.falls[k][4]) < 120.0:
				city.collapse(k, 0.7)
	else:
		# (And what it cost: the first collapse in a match, the next ones after it, WOW_SPOT_FALL_COST=N more.)
		var t0 := Time.get_ticks_usec()
		if r.has_method("bring_down"):
			r.call("bring_down", id)
		else:
			city.collapse(id, 0.7)
		print("SPOT %s fall cost first=%.1f ms" % [view, (Time.get_ticks_usec() - t0) / 1000.0])
		var more := int(OS.get_environment("WOW_SPOT_FALL_COST")) if OS.get_environment("WOW_SPOT_FALL_COST") != "" else 0
		var costs: Array[float] = []
		for k in city.falls.size():
			if costs.size() >= more:
				break
			if k == id or city.falls[k][7] or from.distance_to(city.falls[k][4]) > 300.0:
				continue
			var t1 := Time.get_ticks_usec()
			if r.has_method("bring_down"):
				r.call("bring_down", k)
			else:
				city.collapse(k, 0.7)
			costs.append((Time.get_ticks_usec() - t1) / 1000.0)
		if not costs.is_empty():
			costs.sort()
			print("SPOT %s fall cost next n=%d median=%.1f ms worst=%.1f ms" % [view, costs.size(), costs[costs.size() / 2], costs[costs.size() - 1]])
	if OS.get_environment("WOW_SPOT_FALL_DEBUG") == "1":
		var bb := Rect2((city.falls[id][0] as PackedVector2Array)[0], Vector2.ZERO)
		for q: Vector2 in city.falls[id][0]:
			bb = bb.expand(q)
		print("SPOT fall box %s" % bb)
		for k in city.falls.size():
			var b2 := Rect2((city.falls[k][0] as PackedVector2Array)[0], Vector2.ZERO)
			for q: Vector2 in city.falls[k][0]:
				b2 = b2.expand(q)
			if b2.grow(2.0).intersects(bb):
				print("SPOT fall near %d h=%.1f canopy=%s box=%s falling=%s" % [k, city.falls[k][1], city.falls[k][7], b2, city._falling.has(k)])
		for b: Dictionary in city.data["buildings"]:
			var poly := PackedVector2Array()
			for q: Array in b["poly"]:
				poly.append(Vector2(q[0], q[1]))
			var b3 := Rect2(poly[0], Vector2.ZERO)
			for q in poly:
				b3 = b3.expand(q)
			if b3.intersects(bb.grow(15.0)) and b3.size.length() > 25.0:
				print("SPOT data near kind=%s h=%s box=%s" % [b["kind"], b["height"], b3])
		# What is drawn over the falling building that does not come down with it.
		var still := {}
		var stack: Array[Node] = [city]
		while not stack.is_empty():
			var n: Node = stack.pop_back()
			stack.append_array(n.get_children())
			if not n is GeometryInstance3D or not (n as Node3D).is_visible_in_tree():
				continue
			var box := (n as GeometryInstance3D).global_transform * (n as GeometryInstance3D).get_aabb()
			if box.end.y < 3.0 or not Rect2(box.position.x, box.position.z, box.size.x, box.size.z).intersects(bb):
				continue
			var mesh: Mesh = null
			if n is MeshInstance3D:
				mesh = (n as MeshInstance3D).mesh
			elif n is MultiMeshInstance3D and (n as MultiMeshInstance3D).multimesh:
				mesh = (n as MultiMeshInstance3D).multimesh.mesh
			var has_tag := mesh is ArrayMesh and (mesh as ArrayMesh).get_surface_count() > 0 \
					and ((mesh as ArrayMesh).surface_get_format(0) & Mesh.ARRAY_FORMAT_CUSTOM0) != 0
			if not has_tag:
				var nm := String(n.name).rstrip("0123456789_-")
				still[nm + " (" + n.get_class() + ")"] = int(still.get(nm + " (" + n.get_class() + ")", 0)) + 1
		print("SPOT fall untagged over it %s" % still)
	var shown := 0.0
	for at: float in [0.4, 1.2, 2.0, 2.8, 3.6, 4.6, 7.0]:
		while shown < at:
			cam.current = true
			await get_tree().process_frame
			shown += get_process_delta_time()
		var dc := RenderingServer.get_rendering_info(RenderingServer.RENDERING_INFO_TOTAL_DRAW_CALLS_IN_FRAME)
		var pr := RenderingServer.get_rendering_info(RenderingServer.RENDERING_INFO_TOTAL_PRIMITIVES_IN_FRAME)
		var img := get_viewport().get_texture().get_image()
		img.save_png(_dir.path_join("%s_%s_fall_%02d.png" % [_tag, view, int(at * 10.0)]))
		print("SPOT %s fall t=%.1f draw_calls=%d primitives=%d" % [view, at, dc, pr])


## `n` views of what stands solid out in the street (Cairo's and Khartoum's goods, stands and bins),
## each from 3.6 m before it, no two within 22 m.
## (WOW_SPOT_OWN=<n>: own_<piece>_0.., n views of each of our own trees, stalls and roof pieces that
## stand in multimeshes, from a few steps off and a little over their own height.)
## (And WOW_SPOT_DOORS=<n>: door_0.., before houses' doors, from 4.5 m off, the first floor in view.)
static func _door_views(city: CityMap, focus: Vector2, n: int) -> Array:
	var found: Array = []
	for b: Dictionary in city.data["buildings"] if n > 0 else []:
		var poly := CityMap._poly(b["poly"])
		if poly.size() < 3 or poly[0].distance_to(focus) > 260.0 or String(b["kind"]) in ["roof", "landmark"]:
			continue
		if Geometry2D.is_polygon_clockwise(poly):
			poly.reverse()
		var best := 0.0
		var mid := Vector2.ZERO
		var out2 := Vector2.ZERO
		for i in poly.size():
			var q := poly[(i + 1) % poly.size()] - poly[i]
			if q.length() > best:
				best = q.length()
				mid = poly[i] + q * 0.5
				out2 = Vector2(q.y, -q.x).normalized()
		var eye := mid + out2 * 4.5 + out2.orthogonal() * 1.5
		if city._in_building(eye) or city._in_building(mid + out2 * 1.2) or city._in_building(mid + out2 * 2.6) or city._in_a_car(eye, 0.8):
			continue
		found.append([poly[0].distance_to(focus), eye, mid])
	found.sort_custom(func(p: Array, q: Array) -> bool: return p[0] < q[0])
	var out: Array = []
	for k in mini(n, found.size()):
		var f: Array = found[k * maxi(1, mini(4, found.size() / maxi(1, n)))]
		out.append(["door_%d" % k, "point", "", [f[1].x, 1.6, f[1].y, f[2].x, 1.7, f[2].y]])
	return out


static func _own_views(city: CityMap, focus: Vector2, n: int) -> Array:
	var out: Array = []
	if n <= 0:
		return out
	var kinds := {}
	for t in ["ficus_0", "ficus_1", "neem", "shrub"]:
		kinds[t] = OwnWares.tree(t)
	for m: String in OwnWares.STREET_PIECES:
		for k in int(OwnWares.STREET_PIECES[m][1]):
			kinds[m + ("_%d" % k if k > 0 else "")] = OwnWares.street_mesh(m, k)
	for kind: String in kinds:
		var mesh: Mesh = kinds[kind]
		var found: Array[Transform3D] = []
		for mi: MultiMeshInstance3D in city.find_children("*", "MultiMeshInstance3D", true, false):
			if mesh != null and mi.multimesh and mi.multimesh.mesh == mesh:
				for i in mi.multimesh.instance_count:
					found.append(mi.multimesh.get_instance_transform(i))
		if found.is_empty():
			continue
		found.sort_custom(func(p: Transform3D, q: Transform3D) -> bool: return Vector2(p.origin.x, p.origin.z).distance_to(focus) < Vector2(q.origin.x, q.origin.z).distance_to(focus))
		print("SPOT own ", kind, " x", found.size())
		var tree := kind.begins_with("ficus") or kind == "neem"
		var taken := 0
		for t: Transform3D in found:
			if taken >= n:
				break
			var at := t.origin
			for turn in 8:
				var a := TAU * turn / 8.0 + 0.3
				var off := Vector3(cos(a), 0.0, sin(a)) * (11.0 if tree else 3.4)
				var eye := at + off + Vector3.UP * (1.7 if at.y < 1.0 else 0.9)
				if at.y < 1.0 and (city._in_building(Vector2(eye.x, eye.z)) or city._in_building(Vector2(at.x + off.x * 0.5, at.z + off.z * 0.5)) or city._in_a_car(Vector2(eye.x, eye.z), 0.8)):
					continue
				out.append(["own_%s_%d" % [kind, taken], "point", "", [eye.x, eye.y, eye.z, at.x, at.y + (3.0 if tree else 0.7), at.z]])
				taken += 1
				break
	return out


static func _street_views(city: CityMap, focus: Vector2, n: int) -> Array:
	var found: Array[Transform3D] = []
	for body: String in ["CaireneStreetLife", "CaireneLaneCover"]:
		var b := city.get_node_or_null(body)
		if b:
			for c: CollisionShape3D in b.find_children("*", "CollisionShape3D", true, false):
				found.append(c.global_transform)
	found.sort_custom(func(p: Transform3D, q: Transform3D) -> bool: return Vector2(p.origin.x, p.origin.z).distance_to(focus) < Vector2(q.origin.x, q.origin.z).distance_to(focus))
	var out: Array = []
	var taken: Array[Vector3] = []
	for t: Transform3D in found:
		if out.size() >= n:
			break
		var at := t.origin
		var eye := at + t.basis.z * 3.6 + t.basis.x * 1.6
		if taken.any(func(o: Vector3) -> bool: return o.distance_to(at) < 22.0) or city._in_building(Vector2(eye.x, eye.z)) or city._in_a_car(Vector2(eye.x, eye.z), 0.8):
			continue
		taken.append(at)
		out.append(["street_%d" % out.size(), "point", "", [eye.x, 1.6, eye.z, at.x, 0.8, at.z]])
	return out
