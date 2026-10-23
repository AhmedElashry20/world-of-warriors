shader_type spatial;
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
uniform vec4 tint : source_color = vec4(1.0);
// Metres per texture repeat.
uniform float metres = 2.2;
// Where the plaster starts (the top of the stone footing) and how high the dust band reaches
// above it (it wanders with the noise).
uniform float ground_y = 0.62;
uniform float grime_height = 1.1;
// How much of the AO map darkens ambient light (all of it makes shaded walls too dark).
uniform float ao_strength = 0.5;
uniform vec3 grime_color : source_color = vec3(0.62, 0.5, 0.38);
// Inside open houses (vertex alpha 0): light bounced in from the sunlit street and floor, which
// the renderer does not trace, added as a share of the wall's own colour.
uniform float bounce = 0.45;

varying vec3 world_pos;
varying vec3 world_normal;

void vertex() {
	world_pos = (MODEL_MATRIX * vec4(VERTEX, 1.0)).xyz;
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
	vec3 col = texture(albedo_tex, uv).rgb * tint.rgb * COLOR.rgb;
	// Large-scale variation from the same texture, for the dust edges and patches.
	float noise = texture(albedo_tex, uv * 0.11 + vec2(0.31, 0.17)).g;
	noise = smoothstep(0.25, 0.75, noise);

	// Dust and grime at the foot of the walls, uneven, fading upwards.
	float wall = 1.0 - smoothstep(0.6, 0.9, a.y);
	float reach = grime_height * (0.6 + 0.8 * noise);
	float base = (1.0 - smoothstep(0.0, reach, world_pos.y - ground_y)) * wall;
	col = mix(col, col * grime_color * 1.1, base * 0.9);

	// Sand settled on faces looking up, in patches.
	float up = smoothstep(0.75, 0.95, world_normal.y);
	vec3 sand = texture(sand_tex, world_pos.xz / 2.5).rgb;
	float settled = up * smoothstep(0.3, 0.7, noise) * 0.75;
	col = mix(col, sand, settled);

	// Normal maps are stored with two channels (compressed); the third is rebuilt here, as
	// Godot does for NORMAL_MAP.
	vec3 nt;
	nt.xy = texture(normal_tex, uv).rg * 2.0 - 1.0;
	nt.z = sqrt(max(1.0 - dot(nt.xy, nt.xy), 0.0));
	vec3 n = normalize(t * nt.x + b * nt.y + world_normal * nt.z);
	n = normalize(mix(n, world_normal, settled * 0.6));
	NORMAL = normalize((VIEW_MATRIX * vec4(n, 0.0)).xyz);
	ALBEDO = col;
	ROUGHNESS = mix(texture(rough_tex, uv).r, 1.0, max(base, settled) * 0.5);
	AO = mix(1.0, texture(ao_tex, uv).r, ao_strength);
	AO_LIGHT_AFFECT = 0.0;
	// Inside: the plaster a little lighter (lime-washed), and the bounce light.
	float inside = 1.0 - COLOR.a;
	ALBEDO = mix(col, col * 1.25 + 0.06, inside);
	EMISSION = ALBEDO * bounce * inside;
}
