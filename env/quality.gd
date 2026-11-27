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
const TIERS := [
	{"scale": 0.75, "shadows": 40.0, "splits": 2, "atlas": 2048, "msaa": Viewport.MSAA_DISABLED, "glow": false, "haze": false, "lod": 8.0, "far": 260.0, "ao": 0},
	{"scale": 1.0, "shadows": 60.0, "splits": 2, "atlas": 2048, "msaa": Viewport.MSAA_DISABLED, "glow": false, "haze": false, "lod": 4.0, "far": 400.0, "ao": 0},
	{"scale": 1.0, "shadows": 100.0, "splits": 2, "atlas": 4096, "msaa": Viewport.MSAA_2X, "glow": true, "haze": false, "lod": 1.5, "far": 600.0, "ao": 8},
	# (Two cascades, not four, since 2026-10-29: the four cost 7-8 fps on Riyadh's main street at no
	# difference to be seen, `tools/look_shot.gd` side by side; the view distance 900 → 700 m.)
	{"scale": 1.0, "shadows": 160.0, "splits": 2, "atlas": 4096, "msaa": Viewport.MSAA_4X, "glow": true, "haze": false, "lod": 1.0, "far": 700.0, "ao": 12},
]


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
	var t := tier(level)
	# (Settings.perf_off: a part switched off by hand to measure what it costs on a device.)
	var off := Settings.perf_off
	vp.scaling_3d_scale = clampf(float(t["scale"]) * Settings.render_scale * screen_factor() * (0.75 if "scale" in off else 1.0), 0.35, 1.0)
	vp.msaa_3d = Viewport.MSAA_DISABLED if "msaa" in off else t["msaa"]
	vp.mesh_lod_threshold = 8.0 if "lod" in off else t["lod"]
	if sun:
		sun.shadow_enabled = t["shadows"] > 0.0 and Settings.shadows and not "shadows" in off
		sun.directional_shadow_max_distance = maxf(t["shadows"], 1.0)
		sun.directional_shadow_mode = DirectionalLight3D.SHADOW_PARALLEL_4_SPLITS if t["splits"] == 4 else DirectionalLight3D.SHADOW_PARALLEL_2_SPLITS
		sun.directional_shadow_blend_splits = level >= HIGH
		RenderingServer.directional_shadow_atlas_set_size(2048 if "atlas" in off else t["atlas"], true)
		if "soft" in off:
			RenderingServer.directional_soft_shadow_filter_set_quality(RenderingServer.SHADOW_QUALITY_SOFT_VERY_LOW)
	if env:
		env.glow_enabled = t["glow"] and not "glow" in off
	if haze:
		haze.visible = t["haze"] and not "haze" in off
	if cam:
		cam.far = minf(t["far"], 260.0) if "far" in off else t["far"]
		AoOverlay.fit(cam, 0 if "ao" in off else int(t.get("ao", 0)))
