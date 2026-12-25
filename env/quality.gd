class_name Quality
extends RefCounted
## Graphics tiers (Settings.graphics): what each one turns on, in one table. Low leaves the most
## frame-time headroom (phones); Ultra is for strong PCs. The player's render scale setting
## multiplies the tier's own scale. Costs measured on the reference Mac are in
## docs/PERFORMANCE_AUDIT.md.

const LOW := 0
const MEDIUM := 1
const HIGH := 2
const ULTRA := 3
const NAMES: Array[String] = ["settings.gfx_low", "settings.gfx_medium", "settings.gfx_high", "settings.gfx_ultra"]

## scale: 3D render scale; shadows: sun shadow distance in metres (0: off); splits: 2 or 4
## shadow cascades; atlas: directional shadow map size; msaa; glow; haze: heat shimmer (reads
## the screen); lod: mesh LOD threshold (higher = simpler sooner); far: camera view distance (m);
## ao: samples of the screen-space ambient occlusion (AoOverlay; 0: off).
## (Heat haze off on every tier since 2026-10-29: with glow on, under gl_compatibility, the screen
## copy it reads drew a white patch over the lower right of the view, where the rifle's sight is,
## on High and Highest. Turning off either one cleared it, as `tools/blob_probe.gd` measured. The
## shimmer was barely seen and cost about 0.9 ms.)
## On the desktop renderer (Forward+, `rich()`), the tier also turns on the engine's own light:
## ssao: ambient occlusion (in place of AoOverlay); ssil: light bounced off near walls and sand;
## sdfgi: light bounced through the whole scene (off on every tier: measured 2026-12-12 on the town,
## with it and the sky's light in place of the plain fill, walls out of the sun went nearly black,
## the alley's a black slab; the fill and the stand-in bounce light stay); vfog: haze lit by the sun (volumetric fog);
## ssr: screen-space reflections (wet streets after rain).
const TIERS := [
	{"scale": 0.75, "shadows": 40.0, "splits": 2, "atlas": 2048, "msaa": Viewport.MSAA_DISABLED, "glow": false, "haze": false, "lod": 8.0, "far": 260.0, "ao": 0,
		"ssao": false, "ssil": false, "sdfgi": false, "vfog": false, "ssr": false},
	{"scale": 1.0, "shadows": 60.0, "splits": 2, "atlas": 2048, "msaa": Viewport.MSAA_DISABLED, "glow": false, "haze": false, "lod": 4.0, "far": 400.0, "ao": 0,
		"ssao": true, "ssil": false, "sdfgi": false, "vfog": false, "ssr": false},
	{"scale": 1.0, "shadows": 100.0, "splits": 2, "atlas": 4096, "msaa": Viewport.MSAA_2X, "glow": true, "haze": false, "lod": 1.5, "far": 600.0, "ao": 8,
		"ssao": true, "ssil": true, "sdfgi": false, "vfog": true, "ssr": false},
	# (Two cascades, not four, since 2026-10-29: the four cost 7-8 fps on Riyadh's main street at no
	# difference to be seen, `tools/look_shot.gd` side by side; the view distance 900 → 700 m.)
	{"scale": 1.0, "shadows": 160.0, "splits": 2, "atlas": 4096, "msaa": Viewport.MSAA_4X, "glow": true, "haze": false, "lod": 1.0, "far": 700.0, "ao": 12,
		"ssao": true, "ssil": true, "sdfgi": false, "vfog": true, "ssr": true},
]


## The tier a device starts on, the first time the game runs (no saved choice yet): phones by their
## memory, cores and graphics chip, the desktop on High unless it draws in software. Phones start
## on Medium at most, but for the flagships on Ultra (flagship_chip; AutoQuality only lowers), and a weak phone starts
## on Low instead of finding out in its first match (the brief, 2026-12-14: tiers by hardware).
## `adapter` is RenderingServer.get_video_adapter_name(); `ram_gb` the physical memory (0: unknown).
## `cpu_usec` is cpu_test()'s time (0: not measured): a phone whose processor runs the game's own
## kind of work slower than CPU_SLOW_USEC starts on Low whatever its graphics chip (the owner, Dec 15:
## "ليه ميخليهاش تشتغل اتوماتك حسب الموبايل والبروسور"; his phone was held by the processor, not the
## drawing).
static func start_tier(mobile: bool, adapter: String, ram_gb: float, cores: int, cpu_usec := 0) -> int:
	var chip := adapter.to_lower()
	if chip.contains("llvmpipe") or chip.contains("swiftshader") or chip.contains("software"):
		return LOW
	if not mobile:
		return HIGH
	if (ram_gb > 0.0 and ram_gb < 4.5) or (cores > 0 and cores <= 4):
		return LOW
	if cpu_usec >= CPU_SLOW_USEC:
		return LOW
	# The flagships (the owner, Dec 19: "فائقة" only where the phone can): the newest chips, 8 GB
	# and eight cores, and a processor twice as quick as the slow line. AutoQuality still lowers it
	# within the first match if it cannot hold SLOW_PHONE.
	if flagship_chip(chip) and ram_gb >= 7.5 and cores >= 8 and cpu_usec > 0 and cpu_usec * 2 <= CPU_SLOW_USEC:
		return ULTRA
	return MEDIUM if strong_phone_chip(chip) or (ram_gb >= 7.5 and not weak_phone_chip(chip)) else LOW


## The top phone chips: Adreno 730 and up, Mali-G715 and up and Immortalis, Apple, Xclipse 920
## and up.
static func flagship_chip(chip: String) -> bool:
	var adreno := _model_number(chip, "adreno")
	if adreno > 0:
		return adreno >= 730
	var mali := _model_number(chip, "mali-g")
	if mali > 0:
		return mali >= 715
	var xclipse := _model_number(chip, "xclipse")
	if xclipse > 0:
		return xclipse >= 920
	return chip.contains("immortalis") or chip.contains("apple")


## cpu_test() on the measuring machine (cloud, 4 cores x86): about 2,300 us; its match tick for 60
## bodies was 4.5 ms. A phone twice as slow would spend 9 ms of a 16.7 ms frame on the match alone at
## 60 ticks, so past CPU_SLOW_USEC it starts on Low (30 ticks, CATCH_UP 2). (Calibrate from the owner's
## PerfScan line "processor test", which shows this number on his phone.)
const CPU_SLOW_USEC := 4600
const CPU_TEST_ROUNDS := 20000


## The time (microseconds) this machine's script engine takes for a fixed piece of the game's kind of
## work (vector sums, a square root, an array and a dictionary), the best of `tries`: the first warms
## up. About 2 ms on a desktop, under 30 ms in all on a slow phone, once, at the first launch.
static func cpu_test(tries := 3) -> int:
	var best := 0
	for t in tries:
		var t0 := Time.get_ticks_usec()
		var acc := 0.0
		var v := Vector3.ZERO
		var arr: Array = []
		var d := {}
		for i in CPU_TEST_ROUNDS:
			v += Vector3(sin(i * 0.01), 1.0, cos(i * 0.02)) * 0.5
			acc += v.length() * 0.001
			if i % 8 == 0:
				arr.append(i)
				d[i % 64] = acc
		var took := Time.get_ticks_usec() - t0
		if acc < 0.0 or arr.is_empty() or d.is_empty():
			took += 1
		best = took if t == 0 else mini(best, took)
	return best


## Graphics chips of recent upper phones: Adreno 640 and up (6x0 from 640, every 7xx/8xx),
## Mali-G7x/G7xx and Immortalis, Apple, Xclipse.
static func strong_phone_chip(chip: String) -> bool:
	var adreno := _model_number(chip, "adreno")
	if adreno > 0:
		return adreno >= 640
	var mali := _model_number(chip, "mali-g")
	if mali > 0:
		return mali >= 76 and mali < 100 or mali >= 710
	return chip.contains("immortalis") or chip.contains("apple") or chip.contains("xclipse")


## Older or entry chips: Adreno below 610, Mali-T and Mali-G5x and below, PowerVR.
static func weak_phone_chip(chip: String) -> bool:
	var adreno := _model_number(chip, "adreno")
	if adreno > 0:
		return adreno < 610
	var mali := _model_number(chip, "mali-g")
	if mali > 0:
		return mali < 60 or (mali >= 100 and mali < 600)
	return chip.contains("mali-t") or chip.contains("powervr")


## The number after `name` in a chip's name ("Adreno (TM) 740" → 740), or 0.
static func _model_number(chip: String, name: String) -> int:
	var at := chip.find(name)
	if at < 0:
		return 0
	var digits := ""
	for ch in chip.substr(at + name.length()):
		if ch >= "0" and ch <= "9":
			digits += ch
		elif digits != "":
			break
		elif not ch in [" ", "(", ")", "t", "m"]:
			break
	return int(digits) if digits != "" else 0


## Whether the engine's own ambient occlusion, bounced light and lit haze are there: the desktop
## on Forward+ (since 2026-12-12). Phones stay on the compatibility renderer, which has none of
## them, and so does a desktop whose Vulkan failed and that fell back to OpenGL.
static func rich() -> bool:
	return rich_on(RenderingServer.get_current_rendering_method(), OS.has_feature("mobile"))


static func rich_on(rendering_method: String, mobile: bool) -> bool:
	return not mobile and rendering_method == "forward_plus"


## The share of the presets' haze Forward+ draws (apply_rich).
const RICH_HAZE := 0.45
## And the exposure it takes, to bring the sunlit walls back to the other renderer's.
const RICH_EXPOSURE := 1.12


## The engine's lighting effects of a tier on `env`, or all off (`is_rich` false).
## The sun's shadow blur under Forward+, against the compatibility renderer's.
const RICH_SHADOW_BLUR := 0.45


## The Settings autoload by its node, not its name: Quality is loaded by --script tools and tests
## (tests/run_op_tests.gd), where the autoloads are not names a script compiles against; named,
## this whole script failed to compile there and every call into it failed (the bots' far-step
## rate among them).
static func _settings() -> Node:
	var tree := Engine.get_main_loop() as SceneTree
	return tree.root.get_node_or_null("Settings") if tree else null


static func _perf_off() -> PackedStringArray:
	var s := _settings()
	return s.get("perf_off") if s else PackedStringArray()


static func apply_rich(level: int, env: Environment, is_rich: bool) -> void:
	var t := tier(level)
	var off := _perf_off()
	# Forward+ draws the distance and height haze in full (the compatibility renderer drew far less
	# of it, and the presets were tuned there): at the presets' density the town's hills and far
	# walls went pale grey (2026-12-12, side by side). Less of it there.
	# It also lays the haze over the sky (paler: sRGB 73,92,115 against 35,51,90 overhead), and the
	# sunlit walls came out a quarter darker (147 against 192) with the shade lighter: flat. Less haze
	# on the sky, more exposure and contrast there.
	if not env.has_meta("haze_base"):
		env.set_meta("haze_base", [env.fog_density, env.fog_height_density, env.fog_sky_affect, env.tonemap_exposure, env.adjustment_contrast])
	var base: Array = env.get_meta("haze_base")
	env.fog_density = float(base[0]) * (RICH_HAZE if is_rich else 1.0)
	env.fog_height_density = float(base[1]) * (RICH_HAZE if is_rich else 1.0)
	env.fog_sky_affect = float(base[2]) * (0.0 if is_rich else 1.0)
	env.tonemap_exposure = float(base[3]) * (RICH_EXPOSURE if is_rich else 1.0)
	env.adjustment_contrast = float(base[4]) * (1.1 if is_rich else 1.0)
	env.ssao_enabled = is_rich and t["ssao"] and not "ao" in off
	env.ssao_radius = 1.4
	env.ssao_intensity = 1.8
	env.ssao_power = 1.6
	env.ssao_detail = 0.6
	env.ssil_enabled = is_rich and t["ssil"] and not "ssil" in off
	env.ssil_radius = 4.0
	env.ssil_intensity = 0.5
	env.sdfgi_enabled = is_rich and t["sdfgi"] and not "sdfgi" in off
	env.sdfgi_use_occlusion = true
	env.sdfgi_cascades = 4
	env.sdfgi_min_cell_size = 0.25
	env.sdfgi_bounce_feedback = 0.4
	env.sdfgi_energy = 0.9
	env.volumetric_fog_enabled = is_rich and t["vfog"] and not "vfog" in off
	env.volumetric_fog_density = 0.002
	env.volumetric_fog_albedo = env.fog_light_color
	env.volumetric_fog_anisotropy = 0.6
	env.volumetric_fog_length = 140.0
	env.volumetric_fog_sky_affect = 0.0
	env.ssr_enabled = is_rich and t["ssr"] and not "ssr" in off
	env.ssr_max_steps = 48
	env.ssr_fade_out = 1.5


## Phones and tablets: the 3D scene is drawn at about MOBILE_WIDTH pixels across whatever the
## screen (a 2460-pixel phone screen drawn in full held a Tecno Spark 20 Pro to 25 fps); the HUD
## stays sharp. 1 elsewhere.
const MOBILE_WIDTH := 1280.0


static func screen_factor() -> float:
	if not OS.has_feature("mobile"):
		return 1.0
	var w := float(DisplayServer.window_get_size().x)
	return clampf(MOBILE_WIDTH / maxf(w, 1.0), 0.35, 1.0) / float(TIERS[LOW]["scale"]) if w > MOBILE_WIDTH else 1.0


## How far another soldier is drawn on tier `level`: past the city's own view distance by 150 m (a
## rooftop sniper still seen over the haze), then not at all. Sixty bodies were all drawn wherever
## they were, the most of a crowded frame (tools/draw_cost.gd "here" after the drop, 2026-12-12).
static func soldier_far(level: int) -> float:
	return float(tier(level)["far"]) + 150.0


## Past this a soldier's kit hangs off him unseen (the backpack, pouches, pads: each its own draw).
const KIT_FAR := 90.0


## On tier `level`, other soldiers farther than this (m) are drawn as FarCrowd's plain figures (all
## in one draw) instead of their own bodies (some 16 draws each), their kit only nearer than
## kit_far, and they cast shadows only nearer than shadow_from. The owner's phone drew 730 calls a
## frame at 10 fps (Dec 14); on a phone's driver each call costs the processor, and the soldiers were
## most of them.
const CROWD_FROM := [35.0, 50.0, 70.0, 70.0]
const KIT_FROM := [20.0, 45.0, KIT_FAR, KIT_FAR]
## The small things a soldier holds or carries (the pistol and its holster, the guns on his back,
## a rifle's magazine and sight: each a draw call or more of its own) only nearer than this on the
## low tiers, 0 for as far as they were (Dec 15: in a Cairo street on low, 19 soldiers 8-98 m off,
## 145 of the frame's 254 draw calls were the soldiers near enough to be drawn in full; a pistol
## 20 m off is a few pixels on a phone).
const GEAR_FROM := [20.0, 30.0, 0.0, 0.0]
const SOLDIER_SHADOW_FROM := [20.0, 30.0, 38.0, 38.0]
## Things lying on the ground (guns, vests, kits) and their rings of light, drawn within this on each
## tier (m): a gun lies a hand across, a few pixels at 35 m on a phone's low tier, yet each was its
## draw calls to 70 m, hundreds of them in a city's houses (Dec 15: 21 of a Cairo landing's 323).
const LOOT_FROM := [35.0, 50.0, 70.0, 70.0]
## Past this another soldier's carbine is its baked one-surface stand-in (SoldierModel.FAR_GUN,
## 1 draw for 7); 0: never (the top tiers keep the real one).
const FAR_GUN_FROM := [8.0, 12.0, 0.0, 0.0]
## Knee pads (2 draws each, a hand across) only nearer than this (m), 0: as far as the rest of the
## kit; and the backpack casts a shadow (2 surfaces in each shadow split: 4 draws a soldier on low)
## only where PACK_SHADOW is true. Dec 16: one near soldier on low was some 31 draws.
const KNEE_FROM := [10.0, 25.0, 0.0, 0.0]
const PACK_SHADOW := [false, true, true, true]
static func knee_far(level: int) -> float:
	return KNEE_FROM[clampi(level, 0, KNEE_FROM.size() - 1)]
static func pack_shadow(level: int) -> bool:
	return PACK_SHADOW[clampi(level, 0, PACK_SHADOW.size() - 1)]
## The lens's soft dark edge always over the view (RangeHud's vignette, at rest), by tier: on Low
## none, so the full-screen pass the screen's edge needs is drawn only while it shows something
## (a hit, low health, the circle, under fire, dead). A shaded rectangle the size of the screen,
## blended over every pixel of every frame, is fill a weak phone's chip pays for in full.
const LENS_EDGE := [0.0, 0.3, 0.3, 0.3]
static func lens_edge(level: int) -> float:
	return LENS_EDGE[clampi(level, 0, LENS_EDGE.size() - 1)]
## The drivable cars (4 draws each, a pickup's gun more) drawn only within this (m) on the low tiers,
## 0: as far as seen. They had no limit: every car on the map, 600 m off behind the town, was its
## draws in every view (Dec 16: some 24 of a Tripoli street's 180 on low).
const CAR_FAR := [300.0, 450.0, 0.0, 0.0]
static func car_far(level: int) -> float:
	return CAR_FAR[clampi(level, 0, CAR_FAR.size() - 1)]
static func far_gun_from(level: int) -> float:
	return FAR_GUN_FROM[clampi(level, 0, FAR_GUN_FROM.size() - 1)]
static func crowd_from(level: int) -> float:
	return CROWD_FROM[clampi(level, 0, CROWD_FROM.size() - 1)]
static func kit_far(level: int) -> float:
	return KIT_FROM[clampi(level, 0, KIT_FROM.size() - 1)]
static func gear_far(level: int) -> float:
	return GEAR_FROM[clampi(level, 0, GEAR_FROM.size() - 1)]
## The physics steps a frame may run to catch up with the clock, by tier (the engine's own is 8).
## A phone that took longer than a step's 16.7 ms over a step ran 8 of them every frame to catch
## up, each as dear as the last: the owner's phone, Dec 15, showed 133 ms frames (8 x 16.7) at
## 8 fps whatever was drawn or not. With fewer, a slow phone's match runs a little slower than the
## clock for a moment instead of falling to a few frames a second.
const CATCH_UP := [2, 3, 4, 4]
## `cpu_usec`: the phone's processor test (Settings.cpu_test_usec; 0 on a computer): a slow one keeps
## Low's catch-up whatever tier it draws (slow_cpu).
static func catch_up(level: int, cpu_usec := 0) -> int:
	if slow_cpu(cpu_usec):
		return CATCH_UP[LOW]
	return CATCH_UP[clampi(level, 0, CATCH_UP.size() - 1)]


## A phone whose processor test took CPU_SLOW_USEC or more is held by its processor, not by its
## drawing: its world steps and catch-up are Low's whatever tier it draws. (The owner's v26, Dec 17,
## on Ultra by his own choice: 15 fps, and turning off the shadows, the far city, the soldiers or the
## HUD each moved the frame by 0.3 ms or less; the world ran 4 steps a frame, 60 a second; its
## processor test 6.5 ms against 2.3 here.)
static func slow_cpu(cpu_usec: int) -> bool:
	return cpu_usec >= CPU_SLOW_USEC
## A match hosted on a phone (its bots, their bodies and shots, the circle) steps its world this
## many times a second on each tier, its players' bodies drawn between steps as ever: half the
## processor's work of 60 on the low tier, where a phone's processor is the limit. (Clients that
## join take the host's rate, Range._rpc_welcome; computers and dedicated servers keep 60.)
const PHONE_HOST_TICKS := [30, 60, 60, 60]
static func phone_host_ticks(level: int, cpu_usec := 0) -> int:
	if slow_cpu(cpu_usec):
		return PHONE_HOST_TICKS[LOW]
	return PHONE_HOST_TICKS[clampi(level, 0, PHONE_HOST_TICKS.size() - 1)]
static func loot_far(level: int) -> float:
	return LOOT_FROM[clampi(level, 0, LOOT_FROM.size() - 1)]
static func soldier_shadow_from(level: int) -> float:
	return SOLDIER_SHADOW_FROM[clampi(level, 0, SOLDIER_SHADOW_FROM.size() - 1)]


## The soldier body's level-of-detail bias on tier `level` (NimrModel.LOD_BIAS on the top tiers):
## lower picks its simpler levels sooner. The body is 82k triangles up close; on the owner's phone
## (Dec 14: 10 fps, 730 draw calls) the soldiers were most of the frame's triangles. Up close the
## full body is still drawn (the level is picked by its size on the screen).
const BODY_LOD_BIAS := [0.003, 0.006, 0.01, 0.01]
static func body_lod_bias(level: int) -> float:
	return BODY_LOD_BIAS[clampi(level, 0, BODY_LOD_BIAS.size() - 1)]


static func tier(level: int) -> Dictionary:
	var l := clampi(level, 0, TIERS.size() - 1)
	if l == ULTRA and is_phone():
		return PHONE_ULTRA
	return TIERS[l]


## "فائقة" on a phone (the owner, Dec 19: the strong phones' own tier, with the night's tricks of
## his reference video: UltraNight): High's view, its glow and 2x MSAA (cheap on a phone's tiled
## chip), the sun's shadows further and sharper (4096, 120 m), the ambient occlusion on, the
## buildings' and soldiers' full detail a little further. The desktop's Ultra (4x MSAA, 700 m, the
## Forward+ extras) is too much for any phone's compatibility renderer.
const PHONE_ULTRA := {"scale": 1.0, "shadows": 120.0, "splits": 2, "atlas": 4096, "msaa": Viewport.MSAA_2X, "glow": true, "haze": false,
	"lod": 1.25, "far": 600.0, "ao": 8, "ssao": false, "ssil": false, "sdfgi": false, "vfog": false, "ssr": false}


## A phone, or a computer told to look as one (--wow-phone-look: phone_look, for measuring and
## pictures of the phones' tiers here).
static var phone_look := false
static func is_phone() -> bool:
	return phone_look or OS.has_feature("mobile")


## The share of the tier's 3D resolution a phone runs at now (DynRes: lowered while it runs slow).
static var dyn_scale := 1.0
static var _base_scale := 1.0


## The viewport's 3D resolution again, after DynRes changed dyn_scale.
static func rescale(vp: Viewport) -> void:
	if vp:
		vp.scaling_3d_scale = clampf(_base_scale * dyn_scale, 0.35, 1.0)


## Whether the walls and the ground read their relief once a pixel, not twice (building.gdshader,
## ground.gdshader): Low, and a phone's Medium.
static func lite_surfaces(level: int, mobile: bool) -> bool:
	return level == LOW or (mobile and level == MEDIUM)


## See apply: metres toward the sun.
const SHADOW_TOWARD_SUN := 150.0


## Applies the tier to a viewport, its sun, environment and camera. `haze` may be null.
static func apply(level: int, vp: Viewport, sun: DirectionalLight3D, env: Environment, haze: Node3D, cam: Camera3D) -> void:
	var t := tier(level)
	# (Settings.perf_off: a part switched off by hand to measure what it costs on a device.)
	var off := _perf_off()
	_base_scale = float(t["scale"]) * float(_settings().get("render_scale")) * screen_factor() * (0.75 if "scale" in off else 1.0)
	vp.scaling_3d_scale = clampf(_base_scale * dyn_scale, 0.35, 1.0)
	vp.msaa_3d = Viewport.MSAA_DISABLED if "msaa" in off else t["msaa"]
	vp.mesh_lod_threshold = 8.0 if "lod" in off else t["lod"]
	RenderingServer.global_shader_parameter_set("lite_surfaces", 1.0 if lite_surfaces(level, OS.has_feature("mobile")) else 0.0)
	if sun:
		sun.shadow_enabled = t["shadows"] > 0.0 and bool(_settings().get("shadows")) and not "shadows" in off
		sun.directional_shadow_max_distance = maxf(t["shadows"], 1.0)
		sun.directional_shadow_mode = DirectionalLight3D.SHADOW_PARALLEL_4_SPLITS if t["splits"] == 4 else DirectionalLight3D.SHADOW_PARALLEL_2_SPLITS
		sun.directional_shadow_blend_splits = level >= HIGH
		# How far toward the sun a split still draws what throws a shadow into it, each at its own depth. With
		# the engine's 20 m, a tall building 50-60 m off was flattened onto the shadow camera's near plane and
		# its shadow stretched over the street (Dec 21); with none, the near split saw only what stood in
		# it, and every building's shadow was cut off along a straight line 9 m ahead of the player,
		# walking with them (Dec 25: Riyadh, Dubai, Cairo, at any low sun).
		sun.directional_shadow_pancake_size = SHADOW_TOWARD_SUN
		RenderingServer.directional_shadow_atlas_set_size(2048 if "atlas" in off else t["atlas"], true)
		if "soft" in off:
			RenderingServer.directional_soft_shadow_filter_set_quality(RenderingServer.SHADOW_QUALITY_SOFT_VERY_LOW)
	var is_rich := rich()
	if sun:
		# Forward+ widens a blurred shadow edge by its shadow texel and filters it softly besides
		# (soft_shadow_filter_quality 3): the bars of sun under the souq's mats came out as faint grey
		# smears there, sharp in the compatibility renderer (2026-12-12, side by side). Half the blur.
		if not sun.has_meta("blur_base"):
			sun.set_meta("blur_base", sun.shadow_blur)
		sun.shadow_blur = float(sun.get_meta("blur_base")) * (RICH_SHADOW_BLUR if is_rich else 1.0)
	if env:
		Grade.give_room(env, false)
		# (Forward+ blooms from Medium up: its glow costs little there.)
		env.glow_enabled = (t["glow"] or (is_rich and level >= MEDIUM)) and not "glow" in off
		apply_rich(level, env, is_rich)
	if haze:
		haze.visible = t["haze"] and not "haze" in off
	if cam:
		cam.far = minf(t["far"], 260.0) if "far" in off else t["far"]
		# Forward+ has its own ambient occlusion (apply_rich); the overlay is for the other renderer.
		AoOverlay.fit(cam, 0 if "ao" in off or is_rich else int(t.get("ao", 0)))
