shader_type spatial;
#include "res://scenes/maps/collapse.gdshaderinc"
#include "res://scenes/maps/vcol.gdshaderinc"
#include "res://scenes/maps/night_light.gdshaderinc"
#include "res://scenes/maps/own_shops.gdshaderinc"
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
// A whole Najdi house door painted on its leaf (najdi_door_planks, part 0.4): one scanned panel laid
// once across the door, so the hand-painted ochre/white triangles and the iron studs are real, not a
// flat brown. The leaf carries no UVs of its own (the facade mesh has none, to save its memory in the
// big cities), so its door coordinates ride in the vertex colour: u across in COLOR.r, v down in
// COLOR.g, the part still in COLOR.a. Clamped (repeat_disable): the panel maps once, edge to edge.
uniform sampler2D door_tex : source_color, filter_linear_mipmap_anisotropic, repeat_disable;
uniform sampler2D door_rough : hint_default_white, filter_linear_mipmap_anisotropic, repeat_disable;
uniform sampler2D door_ao : hint_default_white, filter_linear_mipmap_anisotropic, repeat_disable;
// The window shutters' own scan (najdi_shutter, part 0.44): two carved and painted leaves laid once
// across the pair, the same vertex-colour UV trick as the door (the window was two flat-paint leaves).
uniform sampler2D shutter_tex : source_color, filter_linear_mipmap_anisotropic, repeat_disable;
uniform sampler2D shutter_rough : hint_default_white, filter_linear_mipmap_anisotropic, repeat_disable;
uniform sampler2D shutter_ao : hint_default_white, filter_linear_mipmap_anisotropic, repeat_disable;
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
// Night (CityMap.set_night): the rooms behind the unlit windows go dark.
uniform float night = 0.0;
// How bright a room is by day, seen from the sunlit street (its light, not lit by the sun at the
// glass: drawn as the glass's own light so the sun on the facade does not light the room).
uniform float inside_light = 0.6;
// A shop behind a bay of glass down to the pavement (a pane over 2 m tall) instead of a room:
// shelves of goods along its back and sides, a dimmer ceiling. Set by the cities that want it
// (Bur Dubai and Deira: their shop rows read as empty white houses open to the street, Dec 13).
// (Between 0 and 1: the share of those shops that show goods.)
uniform float shop_goods = 0.0;
// A shop's glass lit by its own lamps over its shelves: at the rooms' dim inside_light the shop
// fronts came out as black slabs down every Dubai street on the phone's renderer (Dec 14). The
// shelves full of goods do not read as an open house as the bare rooms did.
uniform float shop_light = 1.4;
// The height (m) under which a tall pane is a shop's.
const float SHOP_TOP = 4.0;
// The rooms' plaster (four, by the window's number) and floors.
uniform vec3 wall_a : source_color = vec3(0.86, 0.8, 0.68);
uniform vec3 wall_b : source_color = vec3(0.74, 0.8, 0.74);
uniform vec3 wall_c : source_color = vec3(0.82, 0.84, 0.86);
uniform vec3 wall_d : source_color = vec3(0.9, 0.86, 0.8);
uniform vec3 floor_col : source_color = vec3(0.52, 0.42, 0.33);

// The sheet of what hangs on the walls (tools/assets/blender/own/make_details.py), and the awnings'
// two colours by their number.
uniform sampler2D details : source_color, filter_linear_mipmap_anisotropic, repeat_disable;
uniform float own_details = 0.0;
uniform vec3 awning_a[12] : source_color;
uniform vec3 awning_b[12] : source_color;

varying vec3 wpos;
varying vec3 wnor;

void vertex() {
	wpos = (MODEL_MATRIX * vec4(VERTEX, 1.0)).xyz;
	VERTEX += collapse_shift(wpos, CUSTOM0.r) * mat3(MODEL_MATRIX);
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

// The room behind a pane `w` x `h` metres (the point on it: `u` across, `v` up, 0..1), seen along
// `d` (world, from the eye into the wall; `t` the pane's across, `n` its outward normal): the ray
// is followed into a box a little wider than the window, its floor under the sill and its back
// wall 3 to 5 m in, and the face it meets is drawn: plaster walls (a skirting, a sofa or a bed's
// back and a picture on the back wall, by the window's number), a tiled floor, a white ceiling,
// darker away from the window and in the corners. The trick ("interior mapping") the big city
// games draw their windows with: a room that moves as you walk past, at the cost of a few lines.
// A shop's inside where room_seen met `q` (its back wall when `back`, the floor or ceiling when
// `flat`, else a side wall; `c` what the room had there): shelves from knee to head height, a
// dark plank every 0.45 m, goods on them in blocks of a few colours by the shop's number
// (bolts of cloth, boxes, tins), a little gap above each row; the ceiling greyer.
float goods_hash(vec2 p) {
	return fract(sin(dot(p, vec2(12.9898, 78.233))) * 43758.5453);
}
vec3 shop_seen(float id, vec3 c, vec3 q, vec3 lo, vec3 hi, bool is_back, bool is_flat) {
	if (is_flat) {
		return q.y > 0.0 ? c * 0.4 : c * 0.7;
	}
	float along = is_back ? q.x : q.z;
	float fy = q.y - lo.y;
	if (fy < 0.35 || fy > 2.35) {
		return c * (fy < 0.35 ? 0.35 : 0.5);
	}
	float row = floor((fy - 0.35) / 0.45);
	float in_row = fract((fy - 0.35) / 0.45);
	if (in_row < 0.08) {
		return vec3(0.18, 0.12, 0.08);
	}
	float wide = mix(0.18, 0.4, fract(id * 0.53));
	float cell = floor(along / wide);
	float r = goods_hash(vec2(cell + id * 7.0, row + (is_back ? 0.0 : 31.0)));
	// The shop's own few colours (a cloth seller's, a grocer's, a hardware shop's).
	float kind = fract(id * 0.37);
	vec3 a = kind < 0.33 ? vec3(0.55, 0.18, 0.14) : (kind < 0.66 ? vec3(0.62, 0.5, 0.22) : vec3(0.3, 0.34, 0.38));
	vec3 b = kind < 0.33 ? vec3(0.2, 0.28, 0.45) : (kind < 0.66 ? vec3(0.32, 0.42, 0.2) : vec3(0.52, 0.48, 0.42));
	vec3 g = mix(a, b, step(0.5, r)) * mix(0.55, 1.0, fract(r * 13.0));
	// A gap above the goods, and now and then an empty space on the shelf.
	float top = mix(0.55, 0.92, fract(r * 7.0));
	if (in_row > top || r > 0.9) {
		return c * 0.2;
	}
	// The edges between the blocks a little darker.
	float e = fract(along / wide);
	return g * (e < 0.06 || e > 0.94 ? 0.6 : 1.0);
}

// (Our own shops' rooms, own_shops.gdshaderinc, in place of the shelves drawn above when own_rooms is 1.)
uniform float own_rooms = 0.0;

vec3 room_seen(float id, float u, float v, float w, float h, vec3 d, vec3 t, vec3 n, bool as_shop, float foot) {
	vec3 p = vec3(u * w, v * h, 0.0);
	vec3 r = vec3(dot(d, t), d.y, max(dot(d, -n), 0.001));
	float sill = h > 2.0 ? 0.15 : 0.9;
	float rw = max(w + 1.6, 3.0) + 1.5 * fract(id * 0.73);
	float depth = 3.2 + 1.8 * fract(id * 0.61);
	vec3 lo = vec3(0.5 * (w - rw), -sill, 0.0);
	vec3 hi = vec3(0.5 * (w + rw), max(h + 0.35, 2.7 - sill), depth);
	float tx = ((r.x > 0.0 ? hi.x : lo.x) - p.x) / (abs(r.x) > 0.0001 ? r.x : 0.0001);
	float ty = ((r.y > 0.0 ? hi.y : lo.y) - p.y) / (abs(r.y) > 0.0001 ? r.y : 0.0001);
	float tz = (hi.z - p.z) / r.z;
	float k = min(min(tx, ty), tz);
	vec3 q = p + r * k;
	if (as_shop && own_rooms > 0.5) {
		// (Pictured by its own lamps already: shop_light would burn it out at noon.)
		return own_shop(id, p, q, lo, hi, foot) * 0.55;
	}
	float m = mod(id, 4.0);
	vec3 wall = m < 1.0 ? wall_a : (m < 2.0 ? wall_b : (m < 3.0 ? wall_c : wall_d));
	vec3 c;
	float edge;
	if (k == tz) {
		// The back wall: a skirting, a sofa's or a bed's back along part of it, a picture above.
		c = wall;
		float fy = q.y - lo.y;
		c *= fy < 0.12 ? 0.55 : 1.0;
		float a0 = lo.x + rw * mix(0.15, 0.45, fract(id * 0.29));
		float a1 = a0 + rw * 0.4;
		if (fy < 0.8 && q.x > a0 && q.x < a1) {
			vec3 cloth = fract(id * 0.41) < 0.5 ? vec3(0.42, 0.3, 0.24) : vec3(0.3, 0.33, 0.4);
			c = cloth * (fy > 0.7 ? 0.8 : 0.6);
		}
		float pc = 0.5 * (a0 + a1);
		if (fy > 1.35 && fy < 1.95 && abs(q.x - pc) < 0.4) {
			c = (fy < 1.4 || fy > 1.9 || abs(q.x - pc) > 0.35) ? vec3(0.25, 0.2, 0.15) : vec3(0.55, 0.5, 0.36);
		}
		edge = min(min(q.x - lo.x, hi.x - q.x), min(fy, hi.y - q.y));
	} else if (k == ty) {
		if (r.y < 0.0) {
			// The floor: big tiles.
			vec2 tile = floor(vec2(q.x, q.z) / 0.6);
			c = floor_col * (0.88 + 0.12 * mod(tile.x + tile.y, 2.0));
		} else {
			// The ceiling, a round lamp in the middle of it.
			c = vec3(0.92, 0.91, 0.88);
			vec2 lamp = vec2(q.x - 0.5 * (lo.x + hi.x), q.z - 0.5 * depth);
			float lr = length(lamp);
			c = lr < 0.16 ? vec3(1.0, 0.98, 0.92) * 1.15 : (lr < 0.2 ? vec3(0.55, 0.5, 0.42) : c);
		}
		edge = min(min(q.x - lo.x, hi.x - q.x), hi.z - q.z);
	} else {
		c = wall * 0.85;
		edge = min(min(q.y - lo.y, hi.y - q.y), hi.z - q.z);
	}
	if (as_shop) {
		c = shop_seen(id, c, q, lo, hi, k == tz, k == ty);
	}
	// Light from the window, falling off into the room; the corners darker.
	float light = mix(1.0, 0.38, clamp(q.z / depth, 0.0, 1.0));
	float ao = mix(0.55, 1.0, smoothstep(0.0, 0.4, edge));
	return c * light * ao;
}

void fragment() {
	float part = COLOR.a;
	float foot = max(length(dFdx(wpos)), length(dFdy(wpos))) * 0.7;
	vec3 col = vcol(COLOR.rgb);
	float rough = 0.35;
	float spec = 0.7;
	if (part < 0.37) {
		// Glass: a room behind it that moves as you walk past (room_seen), the sky in the glass
		// (the renderer's reflections off a smooth surface), and a curtain to one side in most. The
		// window's own number is its UV's whole part, the position across it the fraction.
		float id = floor(UV.x);
		float u = fract(UV.x);
		float has = step(6.0, mod(id * 7.0, 16.0));
		float x = mod(id, 2.0) > 0.5 ? u : 1.0 - u;
		float cover = mix(0.3, 0.6, fract(id * 0.37));
		// Its folds, catching the light and in shade by turns.
		float folds = 0.7 + 0.3 * sin(x * 64.0);
		vec3 cc = id < 4.0 ? curtain_a : (id < 8.0 ? curtain_b : (id < 12.0 ? curtain_c : curtain_d));
		float on = has * step(x, cover);
		// Tinted glass (the towers' bands) tints the room behind it.
		vec3 tint = mix(vec3(1.0), col / max(max(col.r, col.g), max(col.b, 0.001)), 0.5);
		// The pane's size in metres is its UV2 (CityMap._opening_at); UV.x grows along
		// cross(normal, up), UV.y downwards.
		vec3 n = normalize(vec3(wnor.x, 0.0, wnor.z));
		vec3 t = vec3(-n.z, 0.0, n.x);
		float w = clamp(UV2.x, 0.3, 12.0);
		float h = clamp(UV2.y, 0.3, 8.0);
		// (A shop's glass has no curtain.)
		// (On the ground floor only: a tower's tall bands of glass are offices, not shops.)
		float shop = step(0.5, shop_goods) * step(2.0, h) * step(wpos.y, SHOP_TOP);
		// (Some kept as they were, curtained or bare, by their number: every shop open with the same
		// shelves read as one street of one shop, QA, Dec 21.)
		shop *= step(fract(id * 0.618 + 0.11), shop_goods);
		on *= 1.0 - shop;
		// (And the shop untinted: the modern cities' dark blue shop glass tinted their insides a
		// dark teal, empty-looking from the street, the QA look review, Dec 21.)
		tint = mix(tint, vec3(1.0), shop * 0.8);
		vec3 d = normalize(wpos - CAMERA_POSITION_WORLD);
		vec3 inside = room_seen(id, u, 1.0 - UV.y, w, h, d, t, n, shop > 0.5, foot) * tint;
		// Lit by the day through its own window; at night the lit ones are the glow's (lit_windows).
		float day = 1.0 - night;
		ALBEDO = mix(room * 0.4, cc * 0.6 * folds, on);
		// (By night the shops still open, most of them, by their own lamps, and here and there a room
		// whose curtain is not drawn: every shop front was a black slab, Dec 25.)
		float open = max(shop * step(fract(id * 0.383 + 0.07), 0.72), (1.0 - shop) * step(0.8, fract(id * 0.707 + 0.31)));
		// (A shop shut for the night still shows what stands in it, by the street's light.)
		open = max(open, shop * own_rooms * 0.14);
		vec3 lamp = mix(vec3(1.25, 0.78, 0.42), vec3(1.3, 1.12, 0.86), shop);
		EMISSION = inside * mix(inside_light, shop_light, shop) * (day + night * open * night_current(wpos.xz) * lamp) * (1.0 - on);
		// (Dark glass by night is not black: the sky's last blue in it and the street's lamps, more
		// along it than straight in.)
		float graze = 0.5 + 0.5 * pow(1.0 - abs(dot(d, n)), 2.0);
		EMISSION += night * (1.0 - on) * graze * (vec3(0.022, 0.030, 0.050) + night_light(wpos, wnor) * 0.22);
		rough = mix(0.03, 0.55, on);
		spec = mix(0.5, 0.3, on);
	} else if (part < 0.42) {
		// A painted Najdi door leaf: the whole panel laid once across it (its UV in the vertex
		// colour), its carved grooves and studs sunk by the baked occlusion.
		vec2 duv = vec2(col.r, col.g);
		vec3 d = texture(door_tex, duv).rgb;
		float dr = texture(door_rough, duv).r;
		float dao = texture(door_ao, duv).r;
		ALBEDO = d * mix(0.65, 1.0, dao) * mix(1.0, 0.78, wet);
		rough = clamp(dr, 0.35, 1.0) * mix(1.0, 0.6, wet);
		spec = 0.3;
	} else if (part < 0.47) {
		// Painted Najdi window shutters: the scanned pair laid once across the two leaves (its UV
		// in the vertex colour), the same as the door.
		vec2 suv = vec2(col.r, col.g);
		vec3 s = texture(shutter_tex, suv).rgb;
		float sr = texture(shutter_rough, suv).r;
		float sao = texture(shutter_ao, suv).r;
		ALBEDO = s * mix(0.65, 1.0, sao) * mix(1.0, 0.78, wet);
		rough = clamp(sr, 0.35, 1.0) * mix(1.0, 0.6, wet);
		spec = 0.3;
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
			// (Flakes along the grain, a hand long and a finger wide: in round patches of half a metre
			// the paint read as a camouflage print, Dec 24.)
			float across = abs(wnor.x) > abs(wnor.z) ? wpos.z : wpos.x;
			float wear = texture(noise_tex, vec2(across / 0.55, wpos.y / 2.1) + vec2(0.17, 0.61)).r;
			float chip = smoothstep(0.62, 0.68, wear + (1.0 - g) * 0.16);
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
	} else if (part < 0.96 && own_details > 0.5) {
		// Our own fittings (make_details.py; the face carries its place on its tile in COLOR.rg and
		// which it is in COLOR.b): 0 an air conditioner's front, 1 its sides, 2.. awnings by their cloth.
		float which = floor(COLOR.b * 15.0 + 0.5);
		vec2 q = clamp(COLOR.rg, 0.01, 0.99);
		if (which < 1.5) {
			ALBEDO = texture(details, which < 0.5 ? q * vec2(0.5, 0.6875) : vec2(0.5 + q.x * 0.171875, q.y * 0.6875)).rgb;
			rough = 0.6;
			spec = 0.35;
		} else {
			vec3 cloth = texture(details, vec2(0.671875 + q.x * 0.328125, q.y * 0.6875)).rgb;
			int k = clamp(int(which) - 2, 0, 11);
			ALBEDO = mix(awning_a[k], awning_b[k], cloth.g) * cloth.r;
			rough = 0.9;
			spec = 0.2;
		}
	} else {
		ALBEDO = col;
	}
	if (part >= 0.37) {
		EMISSION = ALBEDO * night_light(wpos, wnor);
	}
	ROUGHNESS = rough;
	SPECULAR = spec;
}
