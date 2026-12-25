// Prints in the sand (TrailView), shared by the two passes that draw them: the picture is a height, and
// the sun is worked out on it, so that a print has its dark side on the right side at any hour. As it wears
// its edges run and it fades. INSTANCE_CUSTOM: the wear when it was made, the kind (its quarter of the
// picture), whose it is, how deep it is.

uniform sampler2D prints : filter_linear_mipmap, repeat_disable;
uniform float wear_now = 0.0;
uniform float life = 120.0;
uniform float far = 34.0;
// Whose prints the tracker follows (their number), and how plainly they are shown to him (0..1).
uniform float followed = -1.0;
uniform float follow = 0.0;
global uniform vec3 sun_toward;

varying flat vec4 mark;
varying vec2 toward;
varying vec3 at;

void vertex() {
	mark = vec4(clamp((wear_now - INSTANCE_CUSTOM.r) / life, 0.0, 1.0), INSTANCE_CUSTOM.g, INSTANCE_CUSTOM.b, INSTANCE_CUSTOM.a);
	at = (MODEL_MATRIX * vec4(VERTEX, 1.0)).xyz;
	float away = distance(at, INV_VIEW_MATRIX[3].xyz);
	mark.w *= 1.0 - smoothstep(far * 0.6, far, away);
	// The sun in the picture's own directions.
	vec2 s = normalize(sun_toward.xz + vec2(0.0001));
	toward = vec2(dot(s, normalize(MODEL_MATRIX[0].xz)), dot(s, normalize(MODEL_MATRIX[2].xz)));
	if (mark.w <= 0.0 || mark.x >= 1.0 || (ONLY_FOLLOWED && (follow <= 0.0 || abs(mark.z - followed) > 0.5))) {
		VERTEX = vec3(0.0);
	} else {
		// Drawn a hair towards the eye, over the ground's own unevenness.
		VERTEX.y += 0.006 + away * 0.0014;
	}
}

float height(vec2 uv, float soft) {
	return texture(prints, vec2((uv.x + mark.y) * 0.25, uv.y), soft).r - 0.5;
}

float edge(vec2 uv) {
	return smoothstep(0.0, 0.06, uv.x) * smoothstep(1.0, 0.94, uv.x);
}
