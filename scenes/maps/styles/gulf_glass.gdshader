shader_type spatial;
render_mode cull_back;

// The modern districts' glass towers (GulfStyle.look "glass": Abu Dhabi's corniche and Al-Olaya),
// a curtain wall drawn by the shader alone, no window geometry and no textures (the owner's
// low-end phone, Dec 13: the openings were most of a street view's triangles): a mullion every
// panel_w metres and a transom at every floor, a spandrel panel at each floor's foot, each pane a
// little different, the sky and the ground beyond reflected by the angle seen at (more at a glance
// than face on), the sun's glint. From far off, where the grid would shimmer, its mean colour. At
// night (the global daylight down) some panes are lit rooms behind the glass.

uniform vec4 glass_col : source_color = vec4(0.05, 0.09, 0.11, 1.0);
uniform vec4 spandrel_col : source_color = vec4(0.14, 0.18, 0.2, 1.0);
uniform vec4 frame_col : source_color = vec4(0.42, 0.45, 0.48, 1.0);
uniform vec4 roof_col : source_color = vec4(0.56, 0.55, 0.53, 1.0);
uniform vec4 sky_low : source_color = vec4(0.5, 0.62, 0.72, 1.0);
uniform vec4 sky_high : source_color = vec4(0.22, 0.4, 0.64, 1.0);
uniform vec4 ground_col : source_color = vec4(0.3, 0.29, 0.26, 1.0);
uniform vec4 room_col : source_color = vec4(1.0, 0.82, 0.55, 1.0);
uniform float panel_w = 1.5;
uniform float floor_h = 3.6;
uniform float spandrel = 0.9;
uniform float mullion = 0.08;
uniform float reflect_amt = 0.6;
uniform float lit_share = 0.35;
// (Read by CityMap._wall_mean for the far proxies, not drawn here.)
uniform vec4 far_mean : source_color = vec4(0.2, 0.27, 0.3, 1.0);

global uniform float daylight;
global uniform vec3 sun_toward;

varying vec3 wpos;
varying vec3 wnorm;

void vertex() {
	wpos = (MODEL_MATRIX * vec4(VERTEX, 1.0)).xyz;
	wnorm = normalize((MODEL_MATRIX * vec4(NORMAL, 0.0)).xyz);
}

float hash(vec2 p) {
	return fract(sin(dot(p, vec2(127.1, 311.7))) * 43758.5453);
}

// 1 on a line every whole unit of x, `w` units wide, its edges smoothed over a pixel.
float grid_line(float x, float w) {
	float d = min(fract(x), 1.0 - fract(x));
	float fw = fwidth(x);
	return 1.0 - smoothstep(w * 0.5, w * 0.5 + fw, d);
}

void fragment() {
	vec3 n = normalize(wnorm);
	vec3 tint = COLOR.rgb;
	if (n.y > 0.6 || n.y < -0.6) {
		// (The roofs: plain concrete, their plant behind.)
		ALBEDO = roof_col.rgb * tint;
		ROUGHNESS = 0.9;
	} else {
		vec2 t = normalize(vec2(-n.z, n.x));
		float u = dot(wpos.xz, t) / panel_w;
		float v = wpos.y / floor_h;
		vec2 cell = floor(vec2(u, v));
		float at_span = step(fract(v), spandrel / floor_h);
		float lines = max(grid_line(u, mullion / panel_w), grid_line(v, mullion * 1.5 / floor_h));
		// (Past about 3 panes a pixel the grid is its mean: no shimmer.)
		float far = clamp((max(fwidth(u), fwidth(v) * 2.4) - 0.25) / 0.6, 0.0, 1.0);
		float shade = hash(cell) * 0.12 - 0.06;
		vec3 glass = glass_col.rgb * (1.0 + shade * 2.0) * tint;
		vec3 near_col = mix(glass, spandrel_col.rgb * tint, at_span);
		near_col = mix(near_col, frame_col.rgb, lines);
		vec3 mean_col = mix(mix(glass_col.rgb * tint, spandrel_col.rgb * tint, spandrel / floor_h), frame_col.rgb, 0.1);
		vec3 col = mix(near_col, mean_col, far);
		float pane = mix((1.0 - at_span) * (1.0 - lines), 1.0 - spandrel / floor_h - 0.1, far);
		// The sky (and the ground under the horizon) in the glass, by the angle it is seen at.
		vec3 V = normalize(CAMERA_POSITION_WORLD - wpos);
		vec3 R = reflect(-V, n);
		float fres = 0.25 + 0.75 * pow(1.0 - clamp(dot(V, n), 0.0, 1.0), 4.0);
		vec3 sky = mix(sky_low.rgb, sky_high.rgb, clamp(R.y * 1.6, 0.0, 1.0));
		vec3 seen = mix(ground_col.rgb, sky, smoothstep(-0.05, 0.05, R.y));
		// (And the sun's glint in it, from where the sun is.)
		float glint = pow(clamp(dot(R, normalize(sun_toward)), 0.0, 1.0), 180.0) * 3.0;
		float day = clamp(daylight, 0.0, 1.0);
		float refl = reflect_amt * fres * pane * mix(0.15, 1.0, day);
		ALBEDO = col * (1.0 - refl);
		EMISSION = (seen * day + vec3(0.03, 0.04, 0.06) * (1.0 - day)) * refl + vec3(glint * pane * day);
		// At night: rooms lit behind about a third of the panes, whole floors more often than not.
		float lit = step(1.0 - lit_share, hash(vec2(cell.y, floor(cell.x / 6.0)) + 3.7)) * (1.0 - at_span);
		EMISSION += room_col.rgb * lit * (1.0 - day) * mix(0.8, 0.25, far) * (1.0 - lines);
		// (The engine's own reflection of its pale sky washed the glass white: the reflection is
		// this shader's, the engine's kept to a sheen.)
		ROUGHNESS = mix(0.45, 0.7, at_span + lines);
		SPECULAR = 0.12;
	}
}
