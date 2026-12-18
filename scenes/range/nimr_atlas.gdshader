shader_type spatial;
// NIMR's body as one surface on one atlas (NimrModel.ATLAS, tools/nimr_atlas_bake.gd): the eight
// body materials it was (each a draw of its own, and again in every shadow split) in one, the part
// a pixel belongs to read from its cell of the atlas. Everything those materials did lives here:
// how each part takes the light (NimrModel.LOOK), the team's print on the shirt and trousers and
// its tint on the kit, the helmet's and vest's levels (and the parts the kit leaves off: their
// triangles folded away in the vertex stage, nothing drawn), the creation screen's tint, and the
// wardrobe's outfit (outfit.gdshader's print and woven modes, one material per outfit). The team,
// the kit and the tint are each soldier's own (instance uniforms): one material for them all.

uniform sampler2D color_map : source_color, filter_linear_mipmap_anisotropic, repeat_disable;
uniform sampler2D normal_map : hint_normal, filter_linear_mipmap_anisotropic, repeat_disable;
uniform sampler2D orm_map : filter_linear_mipmap, repeat_disable;
uniform sampler2D camo_map : source_color, filter_linear_mipmap_anisotropic, repeat_disable;
uniform sampler2D print_tex : filter_linear_mipmap, repeat_enable;
uniform sampler2D pattern_tex : hint_default_white, filter_linear_mipmap, repeat_enable;

// Per part, in NimrModel.ATLAS_PARTS order (sRGB colours, as a material's albedo_color: see col()).
uniform vec3 tone[8];
// Each part's emission colour (white, the boots' tone), added to its map (EMISSION_OP_ADD).
uniform vec3 glow[8];
uniform float normal_depth[8];
uniform float specular[8];
uniform float rim[8];
uniform float rim_tint[8];
uniform float ao_light[8];
uniform float shade_lift = 0.12;
uniform vec3 team_tint[2];
uniform vec3 camo_tone[2];
uniform vec3 helmet_tint[4];
uniform vec3 vest_tint[4];

// The outfit (outfit.gdshader's modes, per part): 0 as issued, 1 a print, 2 woven; its four
// stops in sRGB (part * 4 + k).
uniform float wear[8];
uniform float print_amount[8];
uniform float print_scale[8];
uniform float lum_mid[8];
uniform vec3 stops[32];
uniform float ao_strength = 0.55;

// Each soldier's own: the team (-1 none, 0, 1); the helmet's and vest's levels (x, y: 0 none .. 3,
// 2 his own); the creation screen's tint over the cloth (linear).
instance uniform float team = -1.0;
instance uniform vec4 kit = vec4(2.0, 2.0, 0.0, 0.0);
// a > 1.5: creation-screen replacement; a < 0: muted city blend, whose bits select top/pants/head.
instance uniform vec4 cloth_tint = vec4(1.0);

varying flat int part;

vec3 to_linear(vec3 c) {
	return mix(c / 12.92, pow((c + 0.055) / 1.055, vec3(2.4)), step(vec3(0.04045), c));
}

// A colour as BaseMaterial3D takes its albedo_color: the Compatibility renderer lights in sRGB,
// as it reads the maps (their source_color left as they are), the others in linear.
vec3 col(vec3 c) {
#if CURRENT_RENDERER == RENDERER_COMPATIBILITY
	return c;
#else
	return to_linear(c);
#endif
}

vec3 to_srgb(vec3 c) {
	return mix(c * 12.92, 1.055 * pow(max(c, vec3(0.0)), vec3(1.0 / 2.4)) - 0.055, step(vec3(0.0031308), c));
}

vec3 band(int b, float p) {
	float x = clamp(p, 0.0, 0.9999) * 4.0;
	float i = floor(x);
	float f = smoothstep(0.88, 1.0, fract(x));
	if (i < 1.0) {
		return mix(stops[b], stops[b + 1], f);
	} else if (i < 2.0) {
		return mix(stops[b + 1], stops[b + 2], f);
	} else if (i < 3.0) {
		return mix(stops[b + 2], stops[b + 3], f);
	}
	return stops[b + 3];
}

void vertex() {
	part = clamp(int(UV.x * 4.0), 0, 3) + 4 * clamp(int(UV.y * 2.0), 0, 1);
	// The helmet (3) with no helmet, the plates (4) with no vest, the pouches (6) under level 2.
	// In civilian clothes (kit.z, SoldierModel._wear_civilian) only the kit is his: the shirt (0),
	// trousers (1), head (2), gloves (5) and boots (7) are the civilian body's under it, and so is
	// the knee: his own knee pad, in the pouches' cell (6) alone in this corner of it (checked
	// against the mesh: every vertex there, and none other, below 65 cm at rest).
	bool knee = part == 6 && UV.x > 0.684 && UV.x < 0.746 && UV.y > 0.826 && UV.y < 0.992;
	if ((part == 3 && kit.x < 0.5) || (part == 4 && kit.y < 0.5) || (part == 6 && kit.y < 1.5)
			|| (kit.z > 0.5 && (part <= 2 || part == 5 || part == 7 || knee))) {
		VERTEX = vec3(0.0);
	}
}

void fragment() {
	vec3 rgb = texture(color_map, UV).rgb;
	vec3 orm = texture(orm_map, UV).rgb;
	vec2 local = UV * vec2(4.0, 2.0) - vec2(float(part % 4), float(part / 4));
	vec3 lin;
	vec3 glow_out;
	float w = wear[part];
	// Only issued pieces have a bit set. The atlas helmet is part 3, mask bit 2.
	int issued = int(-cloth_tint.a);
	bool city_piece = cloth_tint.a < -0.5 && ((part == 0 && (issued & 1) != 0)
			|| (part == 1 && (issued & 2) != 0) || (part == 3 && (issued & 4) != 0));
	bool skin = part == 2 && rgb.r > rgb.g + 0.08 && rgb.r > rgb.b + 0.12;
	if (w > 0.5) {
		// outfit.gdshader reads its map as it is (no source_color).
#if CURRENT_RENDERER != RENDERER_COMPATIBILITY
		rgb = to_srgb(rgb);
#endif
		vec3 outp = rgb;
		if (!skin) {
			// The part's own UV, for the print's scale.
			vec2 own = (local - 0.015625) * (1024.0 / 992.0);
			float lum1 = dot(rgb, vec3(0.299, 0.587, 0.114));
			int b = part * 4;
			vec3 c;
			if (w > 1.5) {
				float thread = 1.0 - texture(pattern_tex, own * print_scale[part]).r;
				c = mix(stops[b + 3], stops[b], thread);
			} else {
				float p = texture(print_tex, own * print_scale[part]).r;
				c = mix(mix(stops[b + 1], stops[b + 2], 0.5), band(b, p), print_amount[part]);
			}
			// Outfits.worn resolves issued clothes to a print. Dye it before restoring folds.
			if (city_piece) {
				c = mix(c, cloth_tint.rgb, 0.30);
			}
			outp = c * clamp(1.0 + (lum1 / lum_mid[part] - 1.0) * 0.85, 0.45, 1.35);
		}
		// In sRGB on the Compatibility renderer, as col() (linear there it went gold and dark).
		lin = col(clamp(outp, 0.0, 1.0));
		glow_out = lin * shade_lift;
		AO = mix(1.0, orm.r, ao_strength);
	} else {
		// As the eight StandardMaterial3Ds did: ALBEDO their albedo_color over the map, and
		// EMISSION (emission + the map) * energy (BaseMaterial3D's EMISSION_OP_ADD).
		int t = int(team + 0.5);
		vec3 tn = col(tone[part]);
		vec3 lit = col(glow[part]);
		bool cloth = part != 2;
		if (team > -0.5 && part < 2) {
			rgb = texture(camo_map, vec2((float(t * 2 + part) + local.x) / 4.0, local.y)).rgb;
			tn = col(camo_tone[t]);
		} else if (team > -0.5 && cloth) {
			tn *= col(team_tint[t]);
			lit = tn;
		}
		if (part == 3) {
			tn *= col(helmet_tint[clamp(int(kit.x + 0.5), 0, 3)]);
		} else if (part == 4 || part == 6) {
			tn *= col(vest_tint[clamp(int(kit.y + 0.5), 0, 3)]);
		}
		if (city_piece) {
			// Keep the camouflage in rgb; move only its tone 30% towards the city's muted dye.
			tn = mix(tn, col(cloth_tint.rgb), 0.30);
		} else if (cloth && cloth_tint.a > 1.5) {
			tn = col(cloth_tint.rgb);
		}
		lin = tn * rgb;
		glow_out = (lit + rgb) * shade_lift;
		AO = orm.r;
	}
	ALBEDO = lin;
	AO_LIGHT_AFFECT = ao_light[part];
	NORMAL_MAP = texture(normal_map, UV).rgb;
	NORMAL_MAP_DEPTH = normal_depth[part];
	SPECULAR = specular[part];
	RIM = rim[part];
	RIM_TINT = rim_tint[part];
	ROUGHNESS = orm.g;
	METALLIC = orm.b;
	EMISSION = glow_out;
}
