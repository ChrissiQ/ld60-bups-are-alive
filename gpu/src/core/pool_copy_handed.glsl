// The payload and the places before, for the main device's copy of what the simulation handed over as bytes (ViewRenderer): the same, with no ids
// (the ids texture's id words are 0). `pcs.pc` 0: no places before were handed over, and each bup's is its place in the payload.
#pragma buffers PAYLOAD PREVXY
layout(local_size_x = 64) in;
layout(set = 0, binding = 2, rgba32ui) uniform restrict writeonly uimage2D PAYTEX;
layout(set = 0, binding = 3, rgba32ui) uniform restrict writeonly uimage2D IDS;
#include "include/pool.glsl"

void f(uint k) {
	uint w = uint(pcs.pa);
	ivec2 at = ivec2(int(k % w), int(k / w));
	imageStore(PAYTEX, at, PAYLOAD[k]);
	uvec2 was = pcs.pc > 0.5 ? uvec2(PREVXY[k * PV_WORDS], PREVXY[k * PV_WORDS + 1u]) : uvec2(PAYLOAD[k][PL_X], PAYLOAD[k][PL_Y]);
	imageStore(IDS, at, uvec4(0u, 0u, was));
}
GRID_LOOP(f, uint(pcs.pb))
