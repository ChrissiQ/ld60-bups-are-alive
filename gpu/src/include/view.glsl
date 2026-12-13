// A texel's place in the textures, its words, the parameters as floats, and where texel k's bup (its payload words `px`) is drawn: at VW_T 1 its
// place in the picture exactly, else that share of the way from its place before.

ivec2 texel_at(uint k) { return ivec2(int(k % PAYLOAD_TEX_WIDTH), int(k / PAYLOAD_TEX_WIDTH)); }
uvec4 payload_at(uint k) { return uvec4(imageLoad(PAYTEX, texel_at(k))); }
float vpf(uint w) { return uintBitsToFloat(VP[w]); }
vec2 place_at(uint k, uvec4 px) {
	vec2 here = vec2(uintBitsToFloat(px[PL_X]), uintBitsToFloat(px[PL_Y]));
	float t = vpf(VW_T);
	if (t >= 1.0) return here;
	uvec4 q = uvec4(imageLoad(IDTEX, texel_at(k)));
	vec2 was = vec2(uintBitsToFloat(q[IDS_PREV_X]), uintBitsToFloat(q[IDS_PREV_Y]));
	return was * (1.0 - t) + here * t;
}
