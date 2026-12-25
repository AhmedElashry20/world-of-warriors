shader_type spatial;
#include "res://scenes/maps/night_light.gdshaderinc"
// The ground and the streets: a Poly Haven set laid flat in world space, its repeat broken up (the
// owner: the paving's repeat showed). The set is sampled twice, the second time turned and at
// another scale, and a slow noise chooses between them. A second, slower noise darkens and warms
// broad patches. Sand drifts over the paving in patches and along its joints. Dark stains are
// scattered (oil on the asphalt, damp on the paving). Flat faces only (the ground and the streets
// are), so the normal map is turned into world space with a fixed frame and needs no tangents.
// Rain (the globals `wet` and `rain`, TimeOfDay.apply_weather): wet ground is darker and shines (the
// water in its pores), the sand on it the least; standing water lies in its hollows and in broad low
// patches (puddles), dark and smooth as a mirror, rings spreading on them where the drops fall.

uniform sampler2D albedo_tex : source_color, filter_linear_mipmap_anisotropic, repeat_enable;
uniform sampler2D normal_tex : hint_normal, filter_linear_mipmap_anisotropic, repeat_enable;
uniform sampler2D rough_tex : hint_default_white, filter_linear_mipmap_anisotropic, repeat_enable;
uniform sampler2D sand_tex : source_color, filter_linear_mipmap_anisotropic, repeat_enable;
// A seamless soft noise (MapKit.wear_noise): which of the two samples, and where sand and stains lie.
uniform sampler2D noise_tex : hint_default_black, filter_linear, repeat_enable;
uniform vec4 tint : source_color = vec4(1.0);
// Metres per texture repeat.
uniform float metres = 2.0;
// How much sand lies on it (0 on sand itself), and how dark and how many the stains are.
uniform float sand_amount = 0.0;
uniform float stain_amount = 0.0;
uniform vec3 stain_color : source_color = vec3(0.32, 0.29, 0.26);

// Old paving (0 on asphalt and sand, 1 on the old town's stones): every stone its own shade, stones
// missing here and there (a hollow of sand and dirt with a dark rim), cracks in some stretches, sand
// blown into long drifts, and trodden lanes worn smooth (the owner: the paving looked one tile repeated).
uniform float variety = 0.0;

// Open desert (0 on everything else): bare sand is one flat pale sheet in the noon sun, so it is
// given what the eye finds on real ground: stretches of darker gravel, combed ripples where the
// wind has laid clean sand, stones, and a deeper colour than the scan has under this sun.
uniform float desert = 0.0;

// Puddles: how much of the wet ground lies under standing water, and their rings' size (m).
uniform float puddles = 1.0;
const float RING_CELL = 0.55;

// The low tiers' phones (Quality.apply): the relief and the gloss read once a pixel, not twice and
// blended; the colour, whose repeat is what shows, still twice. (Every read this shader does not
// need is skipped on every tier: the ground fills half the screen, and it read up to 24 textures a
// pixel, sand where there was none and puddles in the dry, Dec 24.)
global uniform float lite_surfaces;

// By day the ground looks straight up at the whole sky, which a phone's flat shade fill (the same on
// every face) leaves out: a shadow on Jeddah's paving was sRGB 47,37,31 beside 140 in the sun, near
// black on a phone held outdoors (Dec 24). The sky's own light on it, the preset's (TimeOfDay.
// ground_sky_of): noon only, nothing at night or in the rain.
global uniform vec3 ground_sky;

global uniform float wet;
global uniform float rain;
// The foot of the walls (CityMap.make_contact_map): the buildings' outlines in a grey map over the
// district, blurred by its mipmaps; contact_rect = (x0, z0, 1/width, 1/depth), z 0 with none.
global uniform sampler2D contact_map : filter_linear_mipmap, repeat_disable;
global uniform vec4 contact_rect;

// How smooth it is under the lamps by night (asphalt; 0: it mirrors nothing).
uniform float gloss = 0.0;
varying vec3 world_pos;

// One layer of rain rings: in each RING_CELL square a drop lands at its own time and its ring
// spreads and fades; the push it gives the surface's normal (in the ground's x, z).
vec2 rain_rings(vec2 p, float t, float seed) {
	vec2 cell = floor(p / RING_CELL);
	vec2 f = fract(p / RING_CELL) - 0.5;
	float h = fract(sin(dot(cell + seed, vec2(12.9898, 78.233))) * 43758.5453);
	vec2 c = vec2(fract(h * 7.13), fract(h * 3.71)) * 0.4 - 0.2;
	float age = fract(t * 1.1 + h);
	vec2 d = f - c;
	float r = length(d);
	float front = age * 0.42;
	float ring = sin((r - front) * 48.0) * smoothstep(0.09, 0.0, abs(r - front)) * (1.0 - age);
	return r > 0.001 ? d / r * ring : vec2(0.0);
}

void vertex() {
	world_pos = (MODEL_MATRIX * vec4(VERTEX, 1.0)).xyz;
}

void fragment() {
	vec2 p = world_pos.xz;
	vec2 uv1 = p / metres;
	// The second sample: turned 37 degrees, 1.37 times larger, shifted.
	const float ca = 0.7986;
	const float sa = 0.6018;
	vec2 uv2 = mat2(vec2(ca, sa), vec2(-sa, ca)) * (p / (metres * 1.37)) + vec2(0.31, 0.77);
	// Which: patches some 12 m across, with a soft edge between them.
	float pick = smoothstep(0.4, 0.6, texture(noise_tex, p / 23.0).r);
	vec3 col = mix(texture(albedo_tex, uv1).rgb, texture(albedo_tex, uv2).rgb, pick);
	vec2 nxy = texture(normal_tex, uv1).rg;
	float rough = texture(rough_tex, uv1).r;
	if (lite_surfaces < 0.5) {
		nxy = mix(nxy, texture(normal_tex, uv2).rg, pick);
		rough = mix(rough, texture(rough_tex, uv2).r, pick);
	}
	col *= tint.rgb;

	// Broad patches a little darker or warmer (sun-bleached here, trodden there).
	float broad = texture(noise_tex, p / 61.0 + vec2(0.5, 0.2)).r;
	col *= mix(0.88, 1.08, broad);
	col = mix(col, col * vec3(1.05, 1.0, 0.92), smoothstep(0.55, 0.8, broad) * 0.6);

	vec2 ripple = vec2(0.0);
	if (desert > 0.0) {
		col *= mix(vec3(1.0), vec3(0.84, 0.73, 0.605), desert);
		// Gravel lies where the sand has been blown away, clean sand where it has settled.
		float swept = texture(noise_tex, p / 29.0 + vec2(0.64, 0.38)).r;
		float gravel = smoothstep(0.5, 0.36, swept) * desert;
		float dune = smoothstep(0.5, 0.64, swept) * desert;
		col = mix(col, col * vec3(0.76, 0.78, 0.82), gravel);
		float reach = distance(world_pos, INV_VIEW_MATRIX[3].xyz);
		float near = 1.0 - smoothstep(16.0, 42.0, reach);
		if (near > 0.0) {
			float fine = textureLod(noise_tex, p / 1.9 + vec2(0.31, 0.07), 0.0).r;
			// Stones: dark ones, each with its lit upper edge, thick on the gravel.
			float grain = textureLod(noise_tex, p / 0.62 + vec2(0.83, 0.59), 0.0).r;
			float edge = textureLod(noise_tex, (p + vec2(0.012, 0.018)) / 0.62 + vec2(0.83, 0.59), 0.0).r;
			float bar = mix(0.79, 0.655, gravel);
			float stone = smoothstep(bar, bar + 0.03, grain);
			col = mix(col, col * mix(0.5, 1.25, clamp((grain - edge) * 9.0 + 0.4, 0.0, 1.0)), stone * near);
			// Ripples a hand apart, bending with the ground, only where the sand is clean.
			float phase = (p.x * 0.52 + p.y * 0.86) * 34.0 + fine * 11.0;
			float comb = dune * near * (0.35 + 0.65 * smoothstep(0.35, 0.6, fine)) * (1.0 - smoothstep(9.0, 26.0, reach));
			col *= 1.0 + sin(phase) * 0.13 * comb;
			ripple = vec2(0.52, 0.86) * cos(phase) * 0.35 * comb;
		}
	}

	// Sand: in patches, and first in the low parts of the surface (its joints and hollows, which the
	// set's own brightness gives: darker texels are lower).
	float lum = dot(col, vec3(0.299, 0.587, 0.114)) / max(dot(tint.rgb, vec3(0.299, 0.587, 0.114)), 0.01);
	float sand = 0.0;
	vec3 sand_col = vec3(0.0);
	if (sand_amount > 0.0 || variety > 0.0) {
		sand_col = texture(sand_tex, p / 2.5).rgb;
	}
	if (sand_amount > 0.0) {
		float drift = texture(noise_tex, p / 17.0 + vec2(0.13, 0.61)).r;
		sand = smoothstep(0.45, 0.75, drift + (0.5 - lum) * 0.6) * sand_amount;
		col = mix(col, sand_col, sand);
	}

	// Old paving. The finest effects fade out with distance (the noise has no mipmaps: they would
	// shimmer far off, where a single stone is under a pixel anyway).
	float gap = 0.0;
	float worn = 0.0;
	if (variety > 0.0) {
		float near = 1.0 - smoothstep(22.0, 55.0, distance(world_pos, INV_VIEW_MATRIX[3].xyz));
		// Joints are the set's darkest texels: the stones' shade changes, the joints stay.
		float stone = smoothstep(0.38, 0.62, lum);
		// (The noise has no mipmaps, so it can be read by level inside a branch.)
		if (near > 0.0) {
			float tone = textureLod(noise_tex, p / 0.43 + vec2(0.17, 0.83), 0.0).r;
			float tone2 = textureLod(noise_tex, p / 0.19 + vec2(0.59, 0.07), 0.0).r;
			float shade = mix(0.74, 1.2, tone) * mix(0.9, 1.08, tone2);
			vec3 toned = col * shade;
			toned = mix(toned, toned * vec3(1.06, 0.99, 0.9), smoothstep(0.55, 0.75, tone2) * 0.7);
			toned = mix(toned, toned * vec3(0.94, 0.97, 1.02), smoothstep(0.45, 0.25, tone) * 0.5);
			col = mix(col, toned, stone * near * variety);
		}
		// Trodden lanes: lighter, less colour, smoother.
		worn = smoothstep(0.58, 0.78, texture(noise_tex, p / 13.0 + vec2(0.41, 0.93)).r) * variety;
		float g = dot(col, vec3(0.299, 0.587, 0.114));
		col = mix(col, vec3(g) * vec3(1.08, 1.04, 0.98), worn * 0.3);
		// Wind-blown sand: long drifts across the paving (stretched along x), filling the joints first.
		float streak = texture(noise_tex, vec2(p.x / 38.0, p.y / 6.5) + vec2(0.23, 0.47)).r;
		float drift2 = smoothstep(0.64, 0.86, streak + (0.5 - lum) * 0.5) * 0.55 * variety;
		sand = max(sand, drift2);
		col = mix(col, sand_col, drift2);
		// Cracks: thin lines where a noise crosses its middle, only in some stretches.
		if (near > 0.0) {
			float cn = abs(textureLod(noise_tex, p / 1.7 + vec2(0.77, 0.21), 0.0).r - 0.5);
			float crack = (1.0 - smoothstep(0.004, 0.014, cn)) * smoothstep(0.55, 0.72, textureLod(noise_tex, p / 7.3 + vec2(0.05, 0.66), 0.0).r);
			col = mix(col, col * 0.5, crack * stone * near * variety);
		}
		// Missing stones: a hollow of sand and dirt, its rim in the stones' shadow.
		float hole = texture(noise_tex, p / 2.9 + vec2(0.88, 0.34)).r + (texture(noise_tex, p / 0.6 + vec2(0.3, 0.9)).r - 0.5) * 0.3;
		gap = smoothstep(0.805, 0.83, hole) * variety;
		float rim = smoothstep(0.77, 0.805, hole) * variety - gap;
		col = mix(col, col * 0.62, rim * 0.8);
		// The hollow: packed dirt, greyer and darker than the drifted sand (not an orange stain).
		vec2 dx = dFdx(p) / 1.9;
		vec2 dy = dFdy(p) / 1.9;
		if (gap > 0.0) {
			vec3 dirt = textureGrad(sand_tex, p / 1.9 + vec2(0.5), dx, dy).rgb;
			dirt = mix(dirt, vec3(dot(dirt, vec3(0.299, 0.587, 0.114))), 0.45) * 0.66;
			col = mix(col, dirt, gap);
		}
	}

	// Stains: small dark blots where a finer noise peaks.
	float stain = 0.0;
	if (stain_amount > 0.0) {
		float blot = texture(noise_tex, p / 5.3 + vec2(0.71, 0.29)).r;
		// (Soft-edged: hard ones read as a camouflage print from above.)
		stain = smoothstep(0.64, 0.8, blot) * stain_amount;
		col = mix(col, col * stain_color * 1.6, stain);
	}

	// The lightest texels held back (Beirut's open squares came out near-white at noon, Dec 14:
	// sun and the phone's flat shade fill on top of each other). Above KNEE the colour rises at
	// half rate, so pale stones keep their shading and the joints are untouched.
	float KNEE = mix(0.3, 0.2, max(desert, variety * 0.6));
	float la = dot(col, vec3(0.299, 0.587, 0.114));
	if (la > KNEE) {
		col *= (KNEE + (la - KNEE) * 0.5) / la;
	}

	// The shade along the foot of each wall: dark close in (a metre or two), a softer falloff out
	// to some six metres.
	if (contact_rect.z > 0.0) {
		vec2 cuv = (p - contact_rect.xy) * contact_rect.zw;
		if (cuv.x > 0.0 && cuv.y > 0.0 && cuv.x < 1.0 && cuv.y < 1.0) {
			float c = clamp(textureLod(contact_map, cuv, 1.5).r * 2.6 + textureLod(contact_map, cuv, 3.4).r * 5.5, 0.0, 1.0);
			col *= 1.0 - 0.5 * c * c * (3.0 - 2.0 * c);
		}
	}

	// Wet: darker, smoother; puddles where the ground is low (a broad noise and the set's own dark
	// texels), darker still and flat, ringed by the rain near the eye.
	float soak = wet * (1.0 - sand * 0.6);
	float pool = 0.0;
	if (wet > 0.0) {
		pool = smoothstep(0.6, 0.7, texture(noise_tex, p / 9.0 + vec2(0.37, 0.11)).r + (0.5 - lum) * 0.35) * soak * puddles;
		col *= mix(1.0, 0.58, soak);
		col = mix(col, col * 0.7, pool);
	}

	vec3 nt;
	nt.xy = nxy * 2.0 - 1.0;
	nt.xy *= 1.0 - sand * 0.7;
	nt.xy *= 1.0 - max(gap * 0.8, worn * 0.45);
	nt.xy *= 1.0 - pool;
	if (rain > 0.0 && pool > 0.01) {
		float near = 1.0 - smoothstep(8.0, 22.0, distance(world_pos, INV_VIEW_MATRIX[3].xyz));
		vec2 rings = rain_rings(p, TIME, 0.0) + rain_rings(p + vec2(0.27, 0.19), TIME * 0.93, 17.0);
		// (Ground x, z into the map's frame: u along +x, v against +z.)
		nt.xy += vec2(rings.x, -rings.y) * 0.45 * pool * rain * near;
	}
	nt.xy += vec2(ripple.x, -ripple.y);
	nt.z = sqrt(max(1.0 - dot(nt.xy, nt.xy), 0.0));
	// World frame of a face looking up: u along +x, the OpenGL map's green against +z.
	vec3 n = normalize(vec3(1.0, 0.0, 0.0) * nt.x + vec3(0.0, 0.0, -1.0) * nt.y + vec3(0.0, 1.0, 0.0) * nt.z);
	NORMAL = normalize((VIEW_MATRIX * vec4(n, 0.0)).xyz);
	ALBEDO = col;
	EMISSION = col * (ground_sky + night_light(world_pos, vec3(0.0)));
	if (night_rect.z > 0.0 && gloss + wet > 0.0) {
		// Asphalt worn smooth by the wheels, oily here and dull there; under the rain all of it.
		float shine = max(gloss * smoothstep(0.62, 0.36, textureLod(noise_tex, p / 11.0 + vec2(0.44, 0.27), 0.0).r + (lum - 0.5) * 0.25), wet * 0.8);
		vec3 mirror = night_mirror(world_pos, world_pos - INV_VIEW_MATRIX[3].xyz, clamp(nt.xy * 2.0, -1.0, 1.0), 1.0 - lite_surfaces);
		EMISSION += mirror * shine * (1.0 - sand);
	}
	float dry_rough = clamp(mix(mix(rough, 1.0, sand), 1.0, gap) - stain * 0.25 - worn * 0.18, 0.0, 1.0);
	ROUGHNESS = mix(mix(dry_rough, dry_rough * 0.38, soak), 0.04, pool);
}
