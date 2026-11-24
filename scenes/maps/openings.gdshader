shader_type spatial;
// The windows, doors, shutters and wooden bays on the walls (CityMap._facade). Their vertex colour's
// alpha tells the part (CityMap.PART_*), the colour itself its stain or paint:
//   wood (0.75): the grain of a scanned set of old planks (Poly Haven's Old Planks 02, laid in world
//     space), its colour the wood's stain, duller and rougher where the grain is darker;
//   painted wood (0.5): the paint worn through to grey old wood in patches (a slow noise), and
//     faded where the sun has had it;
//   glass (0.25): smooth, so the sky is in it (the renderer's reflections), dark inside and darker
//     low down; behind most a curtain drawn to one side, each window its own (its UV's whole part
//     carries its number 0..15, the fraction across the pane);
//   anything else (1): its colour as it was, a soft gloss.
// The owner on his phone, Nov 24: "the game's level is still 5%": these were all one flat brown,
// the glass black.

uniform sampler2D wood_tex : source_color, filter_linear_mipmap_anisotropic, repeat_enable;
uniform sampler2D wood_rough : hint_default_white, filter_linear_mipmap_anisotropic, repeat_enable;
uniform sampler2D noise_tex : hint_default_black, filter_linear, repeat_enable;
// Metres a tile of the planks covers.
uniform float wood_metres = 1.1;
// The grey of wood the paint has come off (weathered), and of old varnish.
uniform vec3 bare_wood : source_color = vec3(0.46, 0.4, 0.33);
// What a room looks like through the glass, and the curtains' colours.
uniform vec3 room : source_color = vec3(0.05, 0.045, 0.04);
uniform vec3 curtain_a : source_color = vec3(0.78, 0.72, 0.6);
uniform vec3 curtain_b : source_color = vec3(0.5, 0.16, 0.14);
uniform vec3 curtain_c : source_color = vec3(0.3, 0.38, 0.3);
uniform vec3 curtain_d : source_color = vec3(0.6, 0.62, 0.68);
global uniform float wet;

varying vec3 wpos;
varying vec3 wnor;

void vertex() {
	wpos = (MODEL_MATRIX * vec4(VERTEX, 1.0)).xyz;
	wnor = normalize((MODEL_MATRIX * vec4(NORMAL, 0.0)).xyz);
}

// The planks seen on a face of normal `n`: the two world axes across it (grain upright on walls).
vec2 plank_uv(vec3 p, vec3 n) {
	vec3 a = abs(n);
	if (a.y > a.x && a.y > a.z) {
		return p.xz / wood_metres;
	}
	// On a wall: along the wall and up (the grain runs up the frames and doors).
	float along = a.x > a.z ? p.z : p.x;
	return vec2(along, p.y) / wood_metres;
}

void fragment() {
	float part = COLOR.a;
	vec3 col = COLOR.rgb;
	float rough = 0.35;
	float spec = 0.7;
	if (part < 0.37) {
		// Glass: the room behind it, darker low down; a curtain to one side in most. The window's
		// own number is its UV's whole part, the position across it the fraction.
		float id = floor(UV.x);
		float u = fract(UV.x);
		vec3 inside = room * mix(1.2, 0.7, UV.y);
		float has = step(6.0, mod(id * 7.0, 16.0));
		float x = mod(id, 2.0) > 0.5 ? u : 1.0 - u;
		float cover = mix(0.3, 0.6, fract(id * 0.37));
		// Its folds, catching the light and in shade by turns.
		float folds = 0.7 + 0.3 * sin(x * 64.0);
		vec3 cc = id < 4.0 ? curtain_a : (id < 8.0 ? curtain_b : (id < 12.0 ? curtain_c : curtain_d));
		float on = has * step(x, cover);
		ALBEDO = mix(inside, cc * 0.6 * folds, on);
		rough = mix(0.04, 0.55, on);
		spec = mix(0.5, 0.3, on);
	} else if (part < 0.87) {
		vec2 uv = plank_uv(wpos, wnor);
		vec3 grain = texture(wood_tex, uv).rgb;
		// How light the planks are here against their own mean (their smallest mipmap): the same
		// on every device whatever colour space the texture is read in (on the owner's phone the
		// grain against a fixed mean came out bright orange).
		vec3 mean = textureLod(wood_tex, uv, 10.0).rgb;
		float g = clamp(dot(grain, vec3(0.299, 0.587, 0.114)) / max(dot(mean, vec3(0.299, 0.587, 0.114)), 0.001), 0.5, 1.4);
		float grough = texture(wood_rough, uv).r;
		// The stain over the grain, a little dulled and greyed by the sun as old wood is.
		vec3 wood = mix(col * g * 0.85, bare_wood * g * 0.55, 0.22);
		if (part < 0.62) {
			// Painted: worn through in patches to old grey wood, the paint a little faded.
			float wear = texture(noise_tex, wpos.xz / 1.7 + wpos.y / 2.3 + vec2(0.17, 0.61)).r;
			float chip = smoothstep(0.58, 0.64, wear + (1.0 - g) * 0.12);
			vec3 paint = mix(col, col * 1.12 + 0.03, 0.4) * mix(0.92, 1.05, g);
			ALBEDO = mix(paint, bare_wood * g * 0.55, chip);
			rough = mix(0.55, grough, chip);
		} else {
			ALBEDO = wood;
			rough = mix(0.55, 0.9, grough);
		}
		spec = 0.35;
		ALBEDO *= mix(1.0, 0.78, wet);
		rough *= mix(1.0, 0.6, wet);
	} else {
		ALBEDO = col;
	}
	ROUGHNESS = rough;
	SPECULAR = spec;
}
