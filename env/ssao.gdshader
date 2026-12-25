shader_type spatial;
// Ambient occlusion from the depth buffer (screen-space, "SSAO"), for the compatibility renderer,
// which has none of its own: a quad over the whole view (QualityAo) multiplies the picture by how
// open the sky is above each point: where a wall meets the ground, under eaves and parapets, in
// window reveals, between crates and under the grass. Drawn as black at the occlusion's opacity
// over the picture (blend_mul under gl_compatibility did not leave white as no change: it took
// the whole view nearly to black), which multiplies it by the openness whatever the buffer.
render_mode blend_mix, unshaded, depth_test_disabled, depth_draw_never, cull_disabled, fog_disabled, shadows_disabled;

uniform sampler2D depth_tex : hint_depth_texture, filter_nearest, repeat_disable;
// Metres around a point that count (a wall's foot, a doorway), how dark at most, and how many
// samples (8 on High, 12 on Highest).
uniform float radius = 1.1;
uniform float strength = 0.9;
uniform int samples = 12;
// Further than this the view is left as it is (and the weapon in hand, nearer than `near`).
uniform float far_fade = 45.0;
uniform float near = 1.2;

void vertex() {
	POSITION = vec4(VERTEX.xy * 2.0, 0.0, 1.0);
}

vec3 view_at(vec2 uv, mat4 inv_proj) {
	float d = textureLod(depth_tex, uv, 0.0).r;
#if CURRENT_RENDERER == RENDERER_COMPATIBILITY
	vec3 ndc = vec3(uv, d) * 2.0 - 1.0;
#else
	vec3 ndc = vec3(uv * 2.0 - 1.0, d);
#endif
	vec4 v = inv_proj * vec4(ndc, 1.0);
	return v.xyz / v.w;
}

void fragment() {
	vec2 quad = floor(FRAGCOORD.xy);
	float occ_all = 0.0;
	vec3 p = view_at(SCREEN_UV, INV_PROJECTION_MATRIX);
	float dist = -p.z;
	float ao = 1.0;
	if (dist > near && dist < far_fade) {
		// The surface's normal from the depth of the neighbours (the nearer side of each, so a
		// silhouette edge does not tilt it).
		vec2 px = 1.0 / VIEWPORT_SIZE;
		vec3 pr = view_at(SCREEN_UV + vec2(px.x, 0.0), INV_PROJECTION_MATRIX);
		vec3 pl = view_at(SCREEN_UV - vec2(px.x, 0.0), INV_PROJECTION_MATRIX);
		vec3 pu = view_at(SCREEN_UV + vec2(0.0, px.y), INV_PROJECTION_MATRIX);
		vec3 pd = view_at(SCREEN_UV - vec2(0.0, px.y), INV_PROJECTION_MATRIX);
		vec3 dx = abs(pr.z - p.z) < abs(p.z - pl.z) ? pr - p : p - pl;
		vec3 dy = abs(pu.z - p.z) < abs(p.z - pd.z) ? pu - p : p - pd;
		vec3 n = normalize(cross(dx, dy));
		if (dot(n, p) > 0.0) {
			n = -n;
		}
		// A spiral of samples over the half-ball above the surface, none lying flat along it (depth
		// is too coarse there: a flat wall shaded itself in a fine pattern). The spiral is turned a
		// quarter step between the four pixels of each 2x2 block the chip shades together, and the four
		// are averaged below from their differences, so each reads four times the samples: one spiral
		// for all printed copies of a post's outline round its foot, hard blocks on the ground.
		float turn = (mod(quad.x, 2.0) + mod(quad.y, 2.0) * 2.0) * 0.6;
		vec3 t = normalize(abs(n.y) < 0.9 ? cross(n, vec3(0.0, 1.0, 0.0)) : cross(n, vec3(1.0, 0.0, 0.0)));
		vec3 b = cross(n, t);
		float occ = 0.0;
		float r = radius * clamp(dist / 12.0, 0.8, 1.4);
		for (int i = 0; i < samples; i++) {
			float fi = (float(i) + 0.5) / float(samples);
			float a = turn + float(i) * 2.39996;
			float up = mix(0.35, 1.0, sqrt(1.0 - fi));
			float out_r = sqrt(1.0 - up * up);
			vec3 h = (t * cos(a) + b * sin(a)) * out_r + n * up;
			vec3 s = p + h * r * mix(0.25, 1.0, fi);
			vec4 c = PROJECTION_MATRIX * vec4(s, 1.0);
			vec2 suv = c.xy / c.w * 0.5 + 0.5;
			if (suv.x < 0.0 || suv.x > 1.0 || suv.y < 0.0 || suv.y > 1.0) {
				continue;
			}
			float sz = view_at(suv, INV_PROJECTION_MATRIX).z;
			// (The weapon in hand casts no shade on the street behind it.)
			if (-sz < near) {
				continue;
			}
			// Something in front of the sample point (nearer the eye than it) hides it; things far
			// in front (a wall seen past a post) do not count.
			float hide = step(s.z + 0.04 * r + 0.0015 * dist, sz);
			// Only what touches the point counts (within a third of the radius in depth): a nearer
			// house's edge seen across the street darkened the far house along its outline, and a
			// barrel half a metre before a wall printed copies of its outline on the wall.
			float range = 1.0 - smoothstep(0.3 * r, 0.6 * r, abs(p.z - sz));
			occ += hide * range;
		}
		occ_all = occ / float(samples);
	}
	// The block's average (dFdx is the right pixel less the left one). Across an edge in depth each
	// keeps its own.
	float same = 1.0 - smoothstep(0.02, 0.06, fwidth(dist) / max(dist, 0.1));
	float dx_occ = dFdx(occ_all);
	occ_all -= dx_occ * (mod(quad.x, 2.0) - 0.5) * same;
	occ_all -= dFdy(occ_all) * (mod(quad.y, 2.0) - 0.5) * same;
	if (dist > near && dist < far_fade) {
		// Squared: the open stays open, the tight corners go clearly dark (as the eye sees them).
		ao = clamp(1.0 - strength * occ_all, 0.0, 1.0);
		ao *= ao;
		ao = mix(ao, 1.0, smoothstep(far_fade * 0.6, far_fade, dist));
	}
	ALBEDO = vec3(0.0);
	ALPHA = 1.0 - ao;
}
