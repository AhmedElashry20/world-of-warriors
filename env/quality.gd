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
## Forward+ only: screen-space AO, indirect light and reflections, SDFGI, volumetric fog. The
## renderer is chosen at start-up, so picking it writes RENDERER_OVERRIDE and takes effect on the
## next launch (Settings.set_value). On devices that cannot start Forward+ (the owner's 2015 Mac:
## MoltenVK rejects its Metal 2 GPU) the engine falls back to gl_compatibility, Settings notices on
## boot and goes back to ULTRA.
const CINEMATIC := 4
const NAMES: Array[String] = ["settings.gfx_low", "settings.gfx_medium", "settings.gfx_high", "settings.gfx_ultra", "settings.gfx_cinematic"]
## Read at start-up through project.godot's application/config/project_settings_override.
const RENDERER_OVERRIDE := "user://renderer_override.cfg"

## scale: 3D render scale; shadows: sun shadow distance in metres (0: off); splits: 2 or 4
## shadow cascades; atlas: directional shadow map size; msaa; glow; haze: heat shimmer (reads
## the screen); lod: mesh LOD threshold (higher = simpler sooner); far: camera view distance (m).
## (Heat haze off on every tier since 2026-10-29: with glow on, under gl_compatibility, the screen
## copy it reads drew a white patch over the lower right of the view, where the rifle's sight is,
## on High and Highest. Turning off either one cleared it, as `tools/blob_probe.gd` measured. The
## shimmer was barely seen and cost about 0.9 ms.)
const TIERS := [
	{"scale": 0.75, "shadows": 40.0, "splits": 2, "atlas": 2048, "msaa": Viewport.MSAA_DISABLED, "glow": false, "haze": false, "lod": 8.0, "far": 260.0},
	{"scale": 1.0, "shadows": 60.0, "splits": 2, "atlas": 2048, "msaa": Viewport.MSAA_DISABLED, "glow": false, "haze": false, "lod": 4.0, "far": 400.0},
	{"scale": 1.0, "shadows": 100.0, "splits": 2, "atlas": 4096, "msaa": Viewport.MSAA_2X, "glow": true, "haze": false, "lod": 1.5, "far": 600.0},
	# (Two cascades, not four, since 2026-10-29: the four cost 7-8 fps on Riyadh's main street at no
	# difference to be seen, `tools/look_shot.gd` side by side; the view distance 900 → 700 m.)
	{"scale": 1.0, "shadows": 160.0, "splits": 2, "atlas": 4096, "msaa": Viewport.MSAA_4X, "glow": true, "haze": false, "lod": 1.0, "far": 700.0},
	# Cinematic (Forward+): four cascades out to 220 m, TAA instead of MSAA (it also smooths the
	# SSAO/SSIL noise), the full view distance. The screen-space effects are in apply().
	{"scale": 1.0, "shadows": 220.0, "splits": 4, "atlas": 4096, "msaa": Viewport.MSAA_DISABLED, "taa": true, "glow": true, "haze": false, "lod": 1.0, "far": 900.0},
]


## The renderer actually running (the override may have been refused and fallen back).
static func forward_plus() -> bool:
	return RenderingServer.get_current_rendering_method() == "forward_plus"


## Whether to offer CINEMATIC at all: not on the web, and not on Intel Macs, whose GPUs are the
## ones MoltenVK turns away (Apple Silicon Macs run Forward+ on Metal).
static func cinematic_available() -> bool:
	if OS.has_feature("web"):
		return false
	if OS.get_name() == "macOS" and not OS.get_processor_name().contains("Apple"):
		return false
	return true


## Writes or removes the start-up renderer override for `level`. Returns true when the renderer
## that would start differs from the one running now (a restart is needed).
static func write_renderer_override(level: int) -> bool:
	var want := level >= CINEMATIC and cinematic_available()
	if want:
		var cf := ConfigFile.new()
		cf.set_value("rendering", "renderer/rendering_method", "forward_plus")
		cf.set_value("rendering", "renderer/rendering_method.mobile", "forward_plus")
		cf.save(RENDERER_OVERRIDE)
	elif FileAccess.file_exists(RENDERER_OVERRIDE):
		DirAccess.remove_absolute(ProjectSettings.globalize_path(RENDERER_OVERRIDE))
	return want != forward_plus()


## Phones and tablets: the 3D scene is drawn at about MOBILE_WIDTH pixels across whatever the
## screen (a 2460-pixel phone screen drawn in full held a Tecno Spark 20 Pro to 25 fps); the HUD
## stays sharp. 1 elsewhere.
const MOBILE_WIDTH := 1280.0


static func screen_factor() -> float:
	if not OS.has_feature("mobile"):
		return 1.0
	var w := float(DisplayServer.window_get_size().x)
	return clampf(MOBILE_WIDTH / maxf(w, 1.0), 0.35, 1.0) / float(TIERS[LOW]["scale"]) if w > MOBILE_WIDTH else 1.0


static func tier(level: int) -> Dictionary:
	return TIERS[clampi(level, 0, TIERS.size() - 1)]


## Applies the tier to a viewport, its sun, environment and camera. `haze` may be null.
static func apply(level: int, vp: Viewport, sun: DirectionalLight3D, env: Environment, haze: Node3D, cam: Camera3D) -> void:
	# Cinematic under gl_compatibility (before the restart, or a device that fell back) is Ultra:
	# its own row turns MSAA off for TAA, which only Forward+ has.
	if level >= CINEMATIC and not forward_plus():
		level = ULTRA
	var t := tier(level)
	# (Settings.perf_off: a part switched off by hand to measure what it costs on a device.)
	var off := Settings.perf_off
	vp.scaling_3d_scale = clampf(float(t["scale"]) * Settings.render_scale * screen_factor() * (0.75 if "scale" in off else 1.0), 0.35, 1.0)
	vp.msaa_3d = Viewport.MSAA_DISABLED if "msaa" in off else t["msaa"]
	var fp := forward_plus()
	vp.use_taa = fp and t.get("taa", false) and not "taa" in off
	vp.mesh_lod_threshold = 8.0 if "lod" in off else t["lod"]
	if sun:
		sun.shadow_enabled = t["shadows"] > 0.0 and Settings.shadows and not "shadows" in off
		sun.directional_shadow_max_distance = maxf(t["shadows"], 1.0)
		sun.directional_shadow_mode = DirectionalLight3D.SHADOW_PARALLEL_4_SPLITS if t["splits"] == 4 else DirectionalLight3D.SHADOW_PARALLEL_2_SPLITS
		sun.directional_shadow_blend_splits = level >= HIGH
		RenderingServer.directional_shadow_atlas_set_size(2048 if "atlas" in off else t["atlas"], true)
		if "soft" in off:
			RenderingServer.directional_soft_shadow_filter_set_quality(RenderingServer.SHADOW_QUALITY_SOFT_VERY_LOW)
	if sun and fp:
		# Softer shadow edges the farther the caster, as the sun's disc gives (PCSS, Forward+ only).
		sun.light_angular_distance = 0.6 if level >= CINEMATIC else 0.0
	if env:
		env.glow_enabled = t["glow"] and not "glow" in off
		# Forward+ only (gl_compatibility has none of these, and the flags are ignored there):
		# High gets ambient occlusion in corners and under eaves; Ultra adds bounced light and
		# reflections; Cinematic adds SDFGI (sunlight bounced off the sand and walls into shaded
		# lanes) and volumetric fog (light shafts in dusty air).
		env.ssao_enabled = fp and level >= HIGH and not "ssao" in off
		env.ssao_radius = 1.2
		env.ssao_intensity = 2.2
		env.ssao_detail = 0.6
		env.ssil_enabled = fp and level >= ULTRA and not "ssil" in off
		env.ssil_radius = 4.0
		env.ssil_intensity = 0.9
		env.ssr_enabled = fp and level >= ULTRA and not "ssr" in off
		env.ssr_max_steps = 48
		env.ssr_fade_out = 2.0
		env.sdfgi_enabled = fp and level >= CINEMATIC and not "sdfgi" in off
		env.sdfgi_use_occlusion = true
		env.sdfgi_cascades = 4
		env.sdfgi_min_cell_size = 0.25
		env.sdfgi_energy = 0.9
		env.volumetric_fog_enabled = fp and level >= CINEMATIC and not "volfog" in off
		if env.volumetric_fog_enabled:
			env.volumetric_fog_density = clampf(env.fog_density * 4.0, 0.002, 0.02)
			env.volumetric_fog_albedo = env.fog_light_color
			env.volumetric_fog_anisotropy = 0.6
			env.volumetric_fog_length = 96.0
			env.volumetric_fog_ambient_inject = 0.3
	if haze:
		haze.visible = t["haze"] and not "haze" in off
	if cam:
		cam.far = minf(t["far"], 260.0) if "far" in off else t["far"]
