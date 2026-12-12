// Vertex colours in this game are written as sRGB (tuned on the compatibility renderer, which
// reads them as they are). Forward+ reads COLOR as linear, which drew every vertex-coloured wall,
// rug and cushion pale (a blue window frame came out sky blue, 2026-12-12): there, converted.
vec3 vcol(vec3 c) {
#if CURRENT_RENDERER == RENDERER_COMPATIBILITY
	return c;
#else
	return mix(pow((c + vec3(0.055)) / 1.055, vec3(2.4)), c / 12.92, vec3(lessThan(c, vec3(0.04045))));
#endif
}
