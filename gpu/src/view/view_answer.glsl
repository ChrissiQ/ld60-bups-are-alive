// The picked bup's and the found bups' ids, places and lengths (one thread).
#pragma buffers VP VOUT
layout(local_size_x = 64) in;
layout(set = 0, binding = 2, rgba32i) uniform restrict readonly iimage2D PAYTEX;
layout(set = 0, binding = 3, rgba32i) uniform restrict readonly iimage2D IDTEX;
#include "include/view.glsl"

void place(uint k, uint at) {
	if (k == 0xFFFFFFFFu) return;
	uvec4 px = payload_at(k);
	uvec2 id = uvec2(imageLoad(IDTEX, texel_at(k)).xy);
	vec2 drawn = place_at(k, px);
	VOUT[at] = id.x; VOUT[at + 1u] = id.y; VOUT[at + 2u] = floatBitsToUint(drawn.x); VOUT[at + 3u] = floatBitsToUint(drawn.y);
	VOUT[at + 4u] = floatBitsToUint(unpackHalf2x16(px[PL_SHAPE]).x);
}
void main() {
	if (gl_GlobalInvocationID.x != 0u) return;
	place(VOUT[VO_INDEX], VO_PICKED);
	for (uint s = 0u; s < FINDS; s++) place(VOUT[VO_FOUND + s], VO_PLACES + s * VO_PLACE_WORDS);
}
