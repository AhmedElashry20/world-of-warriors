shader_type spatial;
render_mode cull_disabled;
// Tripoli's corniche and harbour and the two cities' paved boulevards (styles/maghrebi.gd's seafront):
// one mesh per chunk, every part's colour in its vertices. The vertex alpha says what the part is
// made of, and the surfaces a player walks on and the stone get a scanned set's detail and relief
// over that colour (the owner rated the look 4/10, Dec 13: the corniche was flat colour):
//   0.8 paving (the promenade's tiles, the pavements, the quay): concrete slabs, their seams and pits
//   0.6 masonry (the sea wall, its coping, the quay's face): big sandstone blocks
//   0.4 rock (the broken rocks below the wall)
//   0.2 wood (the benches' seats, the boats' planks)
//   0.3 leaves (the street trees' crowns: a mass of small leaves, not a flat green; Dec 14)
//   1.0 anything else: the colour alone.
// No UVs in the mesh: they are taken from the vertex's place, on the plane its face mostly looks
// along (one sample a set, no triplanar), the tangents with them. One texture set a pixel: two
// samples (colour, relief); roughness from the colour's brightness.

uniform sampler2D paving_tex : source_color, filter_linear_mipmap_anisotropic, repeat_enable;
uniform sampler2D paving_nor : hint_normal, filter_linear_mipmap_anisotropic, repeat_enable;
uniform sampler2D stone_tex : source_color, filter_linear_mipmap_anisotropic, repeat_enable;
uniform sampler2D stone_nor : hint_normal, filter_linear_mipmap_anisotropic, repeat_enable;
uniform sampler2D rock_tex : source_color, filter_linear_mipmap_anisotropic, repeat_enable;
uniform sampler2D rock_nor : hint_normal, filter_linear_mipmap_anisotropic, repeat_enable;
uniform sampler2D wood_tex : source_color, filter_linear_mipmap_anisotropic, repeat_enable;
uniform sampler2D wood_nor : hint_normal, filter_linear_mipmap_anisotropic, repeat_enable;
uniform sampler2D leaves_tex : source_color, filter_linear_mipmap_anisotropic, repeat_enable;
// Metres a repeat, and each set's mean colour (linear), so its detail brightens and darkens the
// part's own colour about it rather than tinting it.
uniform vec4 metres = vec4(1.5, 2.2, 2.0, 1.2);
uniform vec3 paving_mean = vec3(0.266, 0.236, 0.162);
uniform vec3 stone_mean = vec3(0.289, 0.235, 0.139);
uniform vec3 rock_mean = vec3(0.226, 0.141, 0.081);
uniform vec3 wood_mean = vec3(0.121, 0.09, 0.062);
uniform vec3 leaves_mean = vec3(0.06, 0.116, 0.02);
// The leaves' repeat (metres) and contrast.
uniform vec2 leaves_scale = vec2(0.9, 1.4);
// How much of the set's own colour shows through (0: its brightness alone).
uniform float chroma = 0.35;
// How strongly each set's light and dark shows (paving, masonry, rock, wood): the concrete slabs'
// own is faint, a pale even tile from a player's eyes without it.
uniform vec4 contrast = vec4(2.6, 1.3, 1.15, 1.3);
// How much brighter than its vertex colour each set is drawn (paving, masonry, rock, wood). Before
// Dec 14 each set's detail was measured against a mean in linear colour while this software GL hands
// its textures back undecoded: every set came out 2.3 to 2.5 times its colour and flat (M14), and
// that is the look chosen from the cloud pictures. Now the mean is the texture's own and these gains
// keep that brightness, with the detail, on any GPU.
uniform vec4 tone = vec4(2.5, 2.3, 2.45, 2.5);
// How strong the relief is.
uniform float relief = 1.0;
// The relief at all: off on the low tier (a phone's), where the colour's detail alone is read, one
// sample a pixel (MaghrebiStyle.seafront_material sets it by the tier).
uniform bool fine = true;

global uniform float wet;

varying vec2 plane_uv;
// The place and the smooth normal in the world, for the leaves' three-way projection.
varying vec3 leaf_pos;
varying vec3 leaf_nor;
// Worked out per vertex, the same at the three corners (one part, one colour a triangle): the part,
// the colour made linear, the set's repeat and contrast.
varying flat int part;
varying vec3 base;
varying flat vec2 scale;

vec3 to_linear(vec3 c) {
	return mix(c / 12.92, pow((c + 0.055) / 1.055, vec3(2.4)), step(0.04045, c));
}

void vertex() {
	vec3 w = (MODEL_MATRIX * vec4(VERTEX, 1.0)).xyz;
	base = to_linear(COLOR.rgb);
	int tenths = int(round(COLOR.a * 10.0));
	part = tenths == 3 ? 6 : (tenths >= 10 || tenths < 2 ? 5 : tenths / 2);
	scale = part == 6 ? leaves_scale : part == 4 ? vec2(metres.x, contrast.x) : (part == 3 ? vec2(metres.y, contrast.y) : (part == 2 ? vec2(metres.z, contrast.z)
		: vec2(metres.w, contrast.w)));
	vec3 n = abs(NORMAL);
	leaf_pos = w;
	leaf_nor = normalize((MODEL_MATRIX * vec4(NORMAL, 0.0)).xyz);
	if (n.y >= n.x && n.y >= n.z) {
		plane_uv = w.xz;
		TANGENT = vec3(1.0, 0.0, 0.0);
		BINORMAL = vec3(0.0, 0.0, -1.0);
	} else if (n.x >= n.z) {
		plane_uv = vec2(w.z, -w.y);
		TANGENT = vec3(0.0, 0.0, 1.0);
		BINORMAL = vec3(0.0, 1.0, 0.0);
	} else {
		plane_uv = vec2(w.x, -w.y);
		TANGENT = vec3(1.0, 0.0, 0.0);
		BINORMAL = vec3(0.0, 1.0, 0.0);
	}
}

void fragment() {
	float rough = 0.88;
	ALBEDO = base;
	// (The gradients taken here, before any branch, where every pixel of the quad takes them.)
	vec2 uv = plane_uv / scale.x;
	vec2 gx = dFdx(uv);
	vec2 gy = dFdy(uv);
	if (part != 5) {
		float c = scale.y;
		vec3 tex;
		vec3 mean;
		vec3 nm;
		if (part == 4) {
			tex = textureGrad(paving_tex, uv, gx, gy).rgb;
			nm = fine ? textureGrad(paving_nor, uv, gx, gy).rgb : vec3(0.5, 0.5, 1.0);
			mean = textureLod(paving_tex, vec2(0.5), 10.0).rgb;  // (M14: its own 1x1 mip, as the leaves)
			rough = 0.82;
		} else if (part == 3) {
			tex = textureGrad(stone_tex, uv, gx, gy).rgb;
			nm = fine ? textureGrad(stone_nor, uv, gx, gy).rgb : vec3(0.5, 0.5, 1.0);
			mean = textureLod(stone_tex, vec2(0.5), 10.0).rgb;  // (M14: its own 1x1 mip, as the leaves)
			rough = 0.9;
		} else if (part == 2) {
			tex = textureGrad(rock_tex, uv, gx, gy).rgb;
			nm = fine ? textureGrad(rock_nor, uv, gx, gy).rgb : vec3(0.5, 0.5, 1.0);
			mean = textureLod(rock_tex, vec2(0.5), 10.0).rgb;  // (M14: its own 1x1 mip, as the leaves)
			rough = 0.92;
		} else if (part == 6) {
			// (A crown's normals are smooth, each corner its own: one plane a corner smeared the leaves
			// across a triangle. The three planes blended by the normal instead; no relief.)
			vec3 bw = pow(abs(normalize(leaf_nor)), vec3(4.0));
			bw /= bw.x + bw.y + bw.z;
			vec3 lp = leaf_pos / scale.x;
			tex = texture(leaves_tex, lp.zy).rgb * bw.x + texture(leaves_tex, lp.xz).rgb * bw.y
				+ texture(leaves_tex, lp.xy).rgb * bw.z;
			nm = vec3(0.5, 0.5, 1.0);
			// (Its mean from its own 1x1 mip, in whatever space the sampler gives: llvmpipe's GL hands
			// these compressed textures back undecoded, 2-4x the linear mean, a phone's may decode them.)
			mean = textureLod(leaves_tex, vec2(0.5), 10.0).rgb;
			rough = 0.92;
		} else {
			tex = textureGrad(wood_tex, uv, gx, gy).rgb;
			nm = fine ? textureGrad(wood_nor, uv, gx, gy).rgb : vec3(0.5, 0.5, 1.0);
			mean = textureLod(wood_tex, vec2(0.5), 10.0).rgb;  // (M14: its own 1x1 mip, as the leaves)
			rough = 0.8;
		}
		float lum = dot(tex, vec3(0.2126, 0.7152, 0.0722));
		float lum_mean = dot(mean, vec3(0.2126, 0.7152, 0.0722));
		float lit = max(1.0 + (lum / lum_mean - 1.0) * c, 0.15);
		vec3 shade = clamp(mix(vec3(lit), tex / max(mean, vec3(0.01)), chroma), vec3(0.0), vec3(2.5));
		float gain = part == 6 ? 1.0 : (part == 4 ? tone.x : (part == 3 ? tone.y : (part == 2 ? tone.z : tone.w)));
		ALBEDO = clamp(base * shade * gain, vec3(0.0), vec3(1.0));
		// (Darker and deeper in the scan's pits and seams: rougher there.)
		rough = clamp(rough + (lum_mean - lum) * 0.6, 0.55, 1.0);
		NORMAL_MAP = nm;
		NORMAL_MAP_DEPTH = fine ? relief : 0.0;
	}
	// Wet after rain: darker, and the stone shines.
	ALBEDO *= mix(1.0, 0.62, wet);
	ROUGHNESS = mix(rough, rough * 0.35, wet);
}
