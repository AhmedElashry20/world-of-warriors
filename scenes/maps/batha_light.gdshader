shader_type spatial;
render_mode unshaded, blend_add, depth_draw_never, cull_disabled, shadows_disabled, fog_disabled, world_vertex_coords;
#include "res://scenes/maps/vcol.gdshaderinc"
#include "res://scenes/maps/collapse.gdshaderinc"

// Layer and distance from the shop to the curb in UV2. Position and normal
// come from the same front as the lettering. No screen texture or extra lights.
uniform sampler2D grain : filter_linear, repeat_enable;
varying vec2 ground;
varying float fade;
varying float peak;
varying float curb;

void vertex() {
	// The shutter glow follows its wall. Disconnect its reflected light and
	// sidewalk spill together, even outside the footprint of that wall.
	float power = 1.0;
	if (collapse_on > 0.5 && CUSTOM0.r > 0.5) {
		int id = int(CUSTOM0.r + 0.5) - 1;
		int w = textureSize(collapse_tex, 0).x;
		float fall = texelFetch(collapse_tex, ivec2(id % w, id / w), 0).r;
		power = 1.0 - smoothstep(0.0, 0.18, fall);
		if (UV2.x == 1.0) {
			VERTEX += collapse_shift(VERTEX, CUSTOM0.r);
		}
	}
	vec3 ray = CAMERA_POSITION_WORLD - VERTEX;
	float d = length(ray);
	float layer = UV2.x;
	fade = power * (1.0 - smoothstep(45.0, layer > 2.5 ? 125.0 : 85.0, d));
	peak = 0.0;
	curb = 0.0;
	if (layer > 2.5) {
		// At the real lamp head. A wall or tree in front still occludes it.
		float span = (4.6 + d * 0.038) * fade;
		VERTEX += INV_VIEW_MATRIX[0].xyz * ((UV.x - 0.5) * span);
		VERTEX += INV_VIEW_MATRIX[1].xyz * ((UV.y - 0.5) * span);
		VERTEX += ray / max(d, 0.01) * 0.27;
	} else if (layer < 0.5) {
		// Mirror the sign below the asphalt. The ray to that virtual light
		// crosses the road h/(h+eye height) of the way from its foot to us.
		float r = max(length(ray.xz), 0.01);
		vec2 axis = ray.xz / r;
		float h = VERTEX.y - 0.044;
		float reach = r * h / (h + max(ray.y + h, 0.25));
		float span = clamp(1.30 * reach, 0.9, 52.0);
		peak = reach / span;
		fade *= smoothstep(0.0, 0.31, dot(axis, NORMAL.xz));
		fade *= smoothstep(0.4, 2.0, r) * (1.0 - smoothstep(0.86, 1.14, peak));
		vec2 side = vec2(-axis.y, axis.x);
		vec2 to = axis * (span * UV.y) + side * ((3.2 + span * 0.055) * (UV.x - 0.5));
		curb = dot(to, NORMAL.xz) + 0.21 - UV2.y;
		VERTEX.xz += to * step(0.0001, fade);
		VERTEX.y = 0.044;
	}
	ground = VERTEX.xz;
}

void fragment() {
	vec2 p = UV * 2.0 - 1.0;
	vec3 hue = vcol(COLOR.rgb);
	vec3 warm = vcol(vec3(1.0, 0.63, 0.29));
	float layer = UV2.x;
	vec3 radiance;
	if (layer > 2.5) {
		float r2 = dot(p, p);
		float halo = (1.0 - smoothstep(0.15, 1.0, r2)) / (1.0 + 17.0 * r2);
		float beam = (1.0 - smoothstep(0.0, 0.036, abs(p.y))) * (1.0 - abs(p.x));
		radiance = hue * (0.61 * halo + 0.14 * beam + 0.7 * exp(-260.0 * r2));
	} else if (layer > 1.5) {
		// On the sidewalk, a fan of warm under-light and a broken column
		// of coloured light on the wet pavers. Its width grows from the wall.
		float cone = 1.0 - smoothstep(0.30, 0.62 + 0.38 * UV.y, abs(p.x));
		float falloff = 1.0 - smoothstep(0.08, 1.0, UV.y);
		float grain_value = texture(grain, ground * 0.67).r;
		float sheen = exp(-12.0 * p.x * p.x) * smoothstep(0.19, 0.73, grain_value);
		radiance = (warm * cone * (0.19 + 0.18 * grain_value) + hue * sheen * 0.39) * falloff;
	} else if (layer > 0.5) {
		// Neon tube spill above the sign and a warm recessed strip below it.
		vec2 m = vec2(p.x * 2.85, p.y * 2.15 + 0.53);
		vec2 edge = max(abs(m) - vec2(1.60, 0.40), vec2(0.0));
		float halo = exp(-dot(edge, edge) * 3.0);
		float under = smoothstep(0.39, 0.50, m.y) * (1.0 - smoothstep(0.52, 2.70, m.y));
		float cone = 1.0 - smoothstep(0.93, 1.8 + 0.32 * m.y, abs(m.x));
		float strip = 1.0 - smoothstep(0.012, 0.046, abs(m.y - 0.46));
		float spread = 0.54 + 0.46 * cos(5.1 * m.x);
		radiance = hue * halo * 0.30 + warm * cone * (under * (0.18 + 0.12 * spread) + strip * 0.9);
	} else {
		// Keep roughness fixed in the world as the streak moves with the eye.
		// Fade out sub-pixel breakup in the distance to avoid scintillation.
		float detail = 1.0 - smoothstep(0.04, 0.24, length(fwidth(ground)));
		float ripple = texture(grain, ground * 1.7).r - 0.5;
		float pools = texture(grain, ground * 0.28).r;
		float x = p.x + ripple * 0.50 * detail + (pools - 0.5) * 0.28;
		float y = (UV.y - peak) * 2.65;
		float envelope = smoothstep(0.0, 0.65, curb) * (1.0 - smoothstep(0.83, 1.0, UV.y));
		float flash = mix(0.52, smoothstep(0.24, 0.76, pools + ripple * 0.86), detail);
		float core = exp(-x * x * 22.0 - y * y * 1.35);
		float broad = exp(-x * x * 5.5 - y * y * 0.6);
		radiance = hue * (core * (0.14 + flash) + broad * 0.24) * envelope * 0.84;
	}
	ALBEDO = radiance * fade;
}
