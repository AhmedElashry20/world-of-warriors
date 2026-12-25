shader_type spatial;
#include "res://scenes/maps/collapse.gdshaderinc"
#include "res://scenes/maps/vcol.gdshaderinc"
#include "res://scenes/maps/night_light.gdshaderinc"
// Plastered walls of the old town. The texture is projected along the face's main axis (the
// buildings are axis-aligned boxes, so one sample per map is enough, which keeps it cheap on
// phones), with the normal map turned into that frame. On top: each house's own tint (vertex
// colour), a band of dust and grime at the foot of every wall, and sand settled on whatever
// faces up (roof edges, parapet tops, crenellations, sills). Vertex alpha 0 marks the inside of an
// open house (see `bounce`).

uniform sampler2D albedo_tex : source_color, filter_linear_mipmap_anisotropic, repeat_enable;
uniform sampler2D normal_tex : hint_normal, filter_linear_mipmap_anisotropic, repeat_enable;
uniform sampler2D rough_tex : hint_default_white, filter_linear_mipmap_anisotropic, repeat_enable;
uniform sampler2D ao_tex : hint_default_white, filter_linear_mipmap_anisotropic, repeat_enable;
uniform sampler2D sand_tex : source_color, filter_linear_mipmap_anisotropic, repeat_enable;
// Where the plaster has fallen off, the mud bricks under it (a second set: off when `worn` is 0).
// In patches from a slow noise, more of them low on the wall where rain and feet wear it.
uniform sampler2D brick_tex : source_color, filter_linear_mipmap_anisotropic, repeat_enable;
uniform sampler2D brick_normal_tex : hint_normal, filter_linear_mipmap_anisotropic, repeat_enable;
uniform float brick_metres = 3.0;
// How much of the wall the bricks take (the patches' threshold moved up: fewer) and the bricks' own colour.
uniform float patch_shift = 0.0;
uniform vec3 brick_tint = vec3(0.88);
uniform float worn = 0.0;
// A seamless noise, one repeat per `wear_metres` of wall, for where the patches are.
uniform sampler2D wear_tex : hint_default_black, filter_linear, repeat_enable;
uniform float wear_metres = 11.0;
// A second look at the plaster, turned 37 degrees and at 0.73 of the scale, blended in by slow
// patches of the wear noise (how much: 0 off). One sample repeated every `metres` read as
// wallpaper along a long wall (2026-11-27: tile-to-tile correlation 1.0; with 0.8, 0.35-0.43 on
// the town's plasters, tools/tile_repeat.py). The relief (normal map) and AO take it too. Four more
// texture reads.
uniform float second_look = 0.8;
uniform vec4 tint : source_color = vec4(1.0);
// How much of the plaster's colour stays (1 all of it, 0 a grey of the same brightness). A scan of
// Najdi mud is a strong orange-brown; out of the sun, lit by a blue sky, a real wall of it reads as
// beige, and no light colour can turn a 4:2:1 albedo beige (2026-12-04).
uniform float chroma = 1.0;
// The colour of the faces looking up, the roofs' (1: the wall's own). Baghdad's flat roofs are
// grey cement and tar, darker than its yellow brick walls, and from the plane a city of brick roofs
// read white (styles/baghdadi.gd).
uniform vec3 roof_tint = vec3(1.0);
// How much of the sand settles on the faces looking up (1: the patches as they are; Deira's
// whitewashed and concrete roofs all came out the sand's orange from the plane, Dec 21).
uniform float sand_settle = 1.0;
// The same for a face the sun shines on (the sun's side of the wall keeps its warmth; `chroma` is
// for faces turned from the sun, which only the sky and the pale ground light).
uniform float chroma_sun = 1.0;
// Towards the sun (TimeOfDay.apply_weather). Outside faces only (vertex alpha 1): the rooms inside keep their colour.
global uniform vec3 sun_toward;
// Lime wash over the plaster (0 none .. 1 wholly white): Tripoli's and Algiers' old towns.
uniform float whitewash = 0.0;
// Metres per texture repeat.
uniform float metres = 2.2;
// Where the plaster starts (the top of the stone footing) and how high the dust band reaches
// above it (it wanders with the noise).
uniform float ground_y = 0.62;
uniform float grime_height = 1.1;
// How much of the AO map darkens ambient light (all of it makes shaded walls too dark).
uniform float ao_strength = 0.5;
// (A light sandy dust, not soot: at 0.62, 0.5, 0.38 with the contact shadow at 0.35 the band read
// as a near-black stripe along every wall in shade, 2026-11-27: 43 against 65 sRGB above it.)
uniform vec3 grime_color : source_color = vec3(0.82, 0.72, 0.58);
// Inside open houses (vertex alpha 0): light bounced in from the sunlit street and floor, which
// the renderer does not trace, added as a share of the wall's own colour.
uniform float bounce = 0.45;
// Inside open houses: the share of the open sky's light that reaches the walls (through AO, which
// takes only the ambient light). 1 where the renderer has no sky light to speak of indoors; less on
// Forward+, which lit the rooms with the whole sky, as bright and even as the street (InteriorLight).
uniform float inside_sky = 1.0;
// Streaks run down the walls from each floor's sills and the roof's edge, where rain washed the
// dust off the ledges (old Arab towns' walls are striped so): how dark, how far down they run in
// a floor of `floor_height` metres, and how thin.
uniform float streaks = 0.3;
uniform float floor_height = 3.4;
uniform float streak_run = 1.7;
uniform float streak_width = 1.6;
// The wall's foot darker still where it meets the ground (light from the sky reaches it less).
uniform float contact = 0.2;
// How wet the walls are outside (rain: TimeOfDay.apply_weather).
global uniform float wet;
// The low tiers' phones (Quality.apply): the relief and the AO read once, the plaster's colour,
// whose repeat is what shows, still twice. (On every tier only what a wall needs is read: the
// bricks where the plaster is off, the sand on faces looking up, the streaks on faces that stand;
// each wall read 23 textures a pixel whatever it was, Dec 24.)
global uniform float lite_surfaces;

varying vec3 world_pos;
varying vec3 world_normal;

void vertex() {
	world_pos = (MODEL_MATRIX * vec4(VERTEX, 1.0)).xyz;
	VERTEX += collapse_shift(world_pos, CUSTOM0.r) * mat3(MODEL_MATRIX);
	world_normal = normalize((MODEL_MATRIX * vec4(NORMAL, 0.0)).xyz);
}

void fragment() {
	vec3 a = abs(world_normal);
	vec2 uv;
	vec3 t;
	vec3 b;
	if (a.y >= a.x && a.y >= a.z) {
		uv = world_pos.xz;
		t = vec3(1.0, 0.0, 0.0);
		b = vec3(0.0, 0.0, 1.0);
	} else if (a.x >= a.z) {
		float s = sign(world_normal.x);
		uv = vec2(-world_pos.z * s, -world_pos.y);
		t = vec3(0.0, 0.0, -s);
		b = vec3(0.0, -1.0, 0.0);
	} else {
		float s = sign(world_normal.z);
		uv = vec2(world_pos.x * s, -world_pos.y);
		t = vec3(s, 0.0, 0.0);
		b = vec3(0.0, -1.0, 0.0);
	}
	uv /= metres;
	vec3 plaster = texture(albedo_tex, uv).rgb;
	float relief_light = dot(plaster, vec3(0.3, 0.59, 0.11));
	// (The second look's place and share, for the albedo here and the relief and AO below.)
	vec2 uv2 = mat2(vec2(0.8, 0.6), vec2(-0.6, 0.8)) * uv * 0.73 + vec2(0.37, 0.61);
	float second = 0.0;
	if (second_look > 0.0) {
		second = smoothstep(0.35, 0.65, texture(wear_tex, uv * metres / (wear_metres * 0.6) + vec2(0.52, 0.11)).r) * second_look;
		plaster = mix(plaster, texture(albedo_tex, uv2).rgb, second);
	}
	vec3 col = plaster * tint.rgb * vcol(COLOR.rgb);
	// Whitewash: the plaster's own colour taken out and lifted to lime white, its relief (its light
	// and dark) kept faintly; the house's own tint still shifts it a little.
	if (whitewash > 0.0) {
		float relief = relief_light;
		// (A warm off-white of about 0.8, not 0.9: in the sun Tripoli's walls burned out to pure white,
		// no relief left, 2026-12-13. LIME in city_map.gd's far colour must match.)
		vec3 lime = vec3(0.82, 0.8, 0.76) * (0.86 + 0.28 * relief) * mix(vec3(1.0), vcol(COLOR.rgb), 0.5);
		// Not one flat white (on the phone the walls read as bare untextured boxes): brushed on in
		// coats, lighter and greyer over a few metres, and worn thin in patches where the plaster
		// under it shows through, warmer and darker.
		float coat = texture(wear_tex, uv * metres / (wear_metres * 2.3) + vec2(0.13, 0.57)).r;
		lime *= 0.9 + 0.16 * smoothstep(0.3, 0.7, coat);
		float thin = smoothstep(0.58, 0.74, texture(wear_tex, uv * metres / (wear_metres * 0.8) + vec2(0.71, 0.29)).r);
		lime = mix(lime, lime * vec3(0.86, 0.8, 0.7), thin * 0.42);
		// Never above 0.86 (the brightest coat on the lightest relief reached 0.95).
		lime = min(lime, vec3(0.86, 0.84, 0.8));
		col = mix(col, lime, whitewash);
	}
	// Large-scale variation from the same texture, for the dust edges and patches.
	float noise = texture(albedo_tex, uv * 0.11 + vec2(0.31, 0.17)).g;
	noise = smoothstep(0.25, 0.75, noise);

	// Plaster fallen off in patches: the bricks show, a little darker and set back.
	float wall = 1.0 - smoothstep(0.6, 0.9, a.y);
	vec2 buv = uv * metres / brick_metres;
	// Each house its own patches: the wear noise read from a place set by the house's own tint (the
	// same noise at the same world place put the same patches on every house, again every
	// `wear_metres` along a street).
	vec2 house = vec2(COLOR.r * 13.7 + COLOR.b * 5.3, COLOR.g * 11.9 - COLOR.b * 7.1);
	buv += house * 3.0;
	float slow = worn > 0.0 ? texture(wear_tex, uv * metres / wear_metres + house).r : 0.0;
	float low = 1.0 - smoothstep(0.3, 3.0, world_pos.y);
	float w = slow + low * 0.25 + noise * 0.06;
	// (Outside only: inside the open houses the rooms are plastered and lime-washed, and the
	// street's fallen-plaster patches showed on every room's walls, the bricks and all; 2026-11-27.)
	float bare = smoothstep(0.675 + patch_shift, 0.715 + patch_shift, w) * worn * wall * COLOR.a;
	// The plaster's broken edge: a soft shade round each patch (its shadow on the bricks). (A thin
	// dark rim of 0.22 read as lines drawn round the patches, like a map's contours.)
	float rim = (smoothstep(0.64 + patch_shift, 0.69 + patch_shift, w) - smoothstep(0.69 + patch_shift, 0.73 + patch_shift, w)) * worn * wall * COLOR.a;
	// (The bricks repeat every `brick_metres`, as the plaster did: a second look, turned and at
	// another scale, blended in by slow patches of the wear noise, as `second_look` does.)
	vec2 buv2 = mat2(vec2(0.8, 0.6), vec2(-0.6, 0.8)) * buv * 0.77 + vec2(0.29, 0.47);
	float bsecond = 0.0;
	vec2 bdx = dFdx(buv);
	vec2 bdy = dFdy(buv);
	vec2 bdx2 = dFdx(buv2);
	vec2 bdy2 = dFdy(buv2);
	if (bare > 0.0) {
		bsecond = smoothstep(0.35, 0.65, textureLod(wear_tex, uv * metres / (wear_metres * 0.45) + vec2(0.23, 0.71), 0.0).r) * 0.7;
		vec3 brick = mix(textureGrad(brick_tex, buv, bdx, bdy).rgb, textureGrad(brick_tex, buv2, bdx2, bdy2).rgb, bsecond);
		col = mix(col, brick * tint.rgb * vcol(COLOR.rgb) * brick_tint, bare);
	}
	col *= 1.0 - rim * 0.09;
	float lit = smoothstep(0.0, 0.5, dot(world_normal, sun_toward));
	col = mix(vec3(dot(col, vec3(0.3, 0.59, 0.11))), col, mix(1.0, mix(chroma, chroma_sun, lit), COLOR.a));

	// Streaks from the ledge above, in each floor: thin, uneven runs (the wall texture's own green
	// channel stretched down the wall), darkest under the ledge, fading as they run, and only here
	// and there along it (the slow noise).
	float along = (abs(world_normal.x) > abs(world_normal.z)) ? world_pos.z : world_pos.x;
	// (From the seamless noise, centred on a half whatever the wall: the wall texture's own green was
	// below the threshold on brown plaster, and no streak showed.)
	// (The noise has no mipmaps, so it can be read by level inside a branch.)
	if (wall > 0.0 && COLOR.a > 0.0 && streaks > 0.0) {
		float runs = textureLod(wear_tex, vec2(along / streak_width, world_pos.y * 0.05) * 0.37, 0.0).r;
		runs = smoothstep(0.6, 0.78, runs);
		// Each streak its own length (a second look at the noise along the wall): all the same length,
		// they read as a row of dashes under every ledge, like a bar code.
		if (runs > 0.0) {
			float length_here = streak_run * (0.25 + 1.1 * textureLod(wear_tex, vec2(along / streak_width * 0.37 + 0.43, 0.17), 0.0).r);
			// How far below the next ledge up this point is (metres): darkest just under it.
			float under = (1.0 - fract((world_pos.y - 0.9) / floor_height)) * floor_height;
			float below_ledge = 1.0 - smoothstep(0.0, length_here, under);
			float where = smoothstep(0.2, 0.5, textureLod(wear_tex, vec2(along, floor((world_pos.y - 0.9) / floor_height) * 3.7) / wear_metres, 0.0).r);
			float streak = runs * below_ledge * where * wall * step(ground_y + 0.6, world_pos.y) * COLOR.a;
			col *= 1.0 - streak * streaks;
		}
	}

	// A whitewashed town's painted skirting: on some houses the wall's lowest metre is painted blue
	// or green (the Maghreb's old towns; which houses, and which paint, by the house's own tint),
	// a little worn, its top edge not quite straight. Outside faces only.
	if (whitewash > 0.0) {
		float pick = clamp((COLOR.r / max(COLOR.g, 0.001) - 1.0) / 0.08 + 0.5, 0.0, 1.0);
		float painted = (1.0 - smoothstep(1.08, 1.11, world_pos.y + (noise - 0.5) * 0.03)) * wall * COLOR.a * step(pick, 0.42);
		vec3 paint = mix(vec3(0.2, 0.42, 0.68), vec3(0.16, 0.5, 0.42), step(0.27, pick));
		col = mix(col, paint * (0.8 + 0.3 * noise), painted * whitewash * 0.88);
	}
	// Dust and grime at the foot of the walls, uneven, fading upwards (on whitewash, renewed every
	// year, much less and lower: at full strength it read as a flood's line).
	float reach = grime_height * (0.6 + 0.8 * noise) * (1.0 - 0.45 * whitewash);
	float base = (1.0 - smoothstep(0.0, reach, world_pos.y - ground_y)) * wall;
	col = mix(col, col * grime_color * 1.1, base * 0.9 * (1.0 - 0.55 * whitewash));
	// On lime-washed walls a faint age gradient over the lowest metre and a half or so: splashes and
	// the street's dust soaked into the lime, warm grey, uneven along the wall (the wear noise), above
	// the painted skirting and the dust band. (Same pass, no extra draw.)
	if (whitewash > 0.0) {
		float age_reach = 1.3 + 0.9 * texture(wear_tex, vec2(along * 0.09, 0.31)).r + 0.4 * noise;
		float age = 1.0 - smoothstep(0.0, age_reach, world_pos.y - ground_y);
		col = mix(col, col * vec3(0.86, 0.82, 0.76), age * age * 0.55 * whitewash * wall * COLOR.a);
	}
	// And a soft contact shadow in the last half metre.
	col *= 1.0 - (1.0 - smoothstep(0.0, 0.5, world_pos.y)) * contact * wall * COLOR.a;

	// Sand settled on faces looking up, in patches.
	float up = smoothstep(0.75, 0.95, world_normal.y);
	col *= mix(vec3(1.0), roof_tint, up);
	float settled = up * smoothstep(0.3, 0.7, noise) * 0.75 * sand_settle;
	vec2 sdx = dFdx(world_pos.xz) / 2.5;
	vec2 sdy = dFdy(world_pos.xz) / 2.5;
	if (settled > 0.0) {
		col = mix(col, textureGrad(sand_tex, world_pos.xz / 2.5, sdx, sdy).rgb, settled);
	}

	// Normal maps are stored with two channels (compressed); the third is rebuilt here, as
	// Godot does for NORMAL_MAP.
	vec3 nt;
	// The plaster's relief takes the second look too (its light and dark repeated every `metres`
	// as plainly as the colour did): read turned, so its slopes are turned back (the transpose).
	vec2 relief = texture(normal_tex, uv).rg * 2.0 - 1.0;
	if (second_look > 0.0 && lite_surfaces < 0.5) {
		vec2 relief2 = mat2(vec2(0.8, -0.6), vec2(0.6, 0.8)) * (texture(normal_tex, uv2).rg * 2.0 - 1.0);
		relief = mix(relief, relief2, second);
	}
	if (bare > 0.0) {
		vec2 brelief = textureGrad(brick_normal_tex, buv, bdx, bdy).rg * 2.0 - 1.0;
		if (lite_surfaces < 0.5) {
			brelief = mix(brelief, mat2(vec2(0.8, -0.6), vec2(0.6, 0.8)) * (textureGrad(brick_normal_tex, buv2, bdx2, bdy2).rg * 2.0 - 1.0), bsecond);
		}
		relief = mix(relief, brelief, bare);
	}
	nt.xy = relief;
	nt.z = sqrt(max(1.0 - dot(nt.xy, nt.xy), 0.0));
	vec3 n = normalize(t * nt.x + b * nt.y + world_normal * nt.z);
	n = normalize(mix(n, world_normal, settled * 0.6));
	NORMAL = normalize((VIEW_MATRIX * vec4(n, 0.0)).xyz);
	// Rain: the walls outside darker and a little glossier where it soaks them (faces looking up
	// and the wall's foot, splashed, the most); the rooms inside dry.
	float soak = wet * COLOR.a * mix(0.75, 1.0, max(up, 1.0 - smoothstep(0.0, 1.2, world_pos.y)));
	col *= mix(1.0, 0.74, soak);
	ALBEDO = col;
	ROUGHNESS = mix(texture(rough_tex, uv).r, 1.0, max(base, settled) * 0.5) * mix(1.0, 0.62, soak);
	float ao_here = texture(ao_tex, uv).r;
	if (second_look > 0.0 && lite_surfaces < 0.5) {
		ao_here = mix(ao_here, texture(ao_tex, uv2).r, second);
	}
	AO = mix(1.0, ao_here, ao_strength);
	AO_LIGHT_AFFECT = 0.0;
	// Inside: the plaster a little lighter (lime-washed), and the bounce light.
	float inside = 1.0 - COLOR.a;
	AO *= mix(1.0, inside_sky, inside);
	ALBEDO = mix(col, col * 1.25 + 0.06, inside);
	EMISSION = ALBEDO * (bounce * inside + night_light(world_pos, world_normal) * COLOR.a);
}
