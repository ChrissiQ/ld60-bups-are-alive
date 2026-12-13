// The highest slot at that least distance, plus one (`include/husk_near.glsl`).
#pragma buffers WORLD HUSK HNQ HNR
layout(local_size_x = 64) in;
#include "include/pool.glsl"
#include "include/husk.glsl"
#include "include/husk_near.glsl"

void f(uint k) {
	uint o, bits;
	if (!husk_of(k, o)) return;
	for (uint q = 0u; q < uint(pcs.pb); q++) if (within(o, q, bits) && bits == HNR[place_of(q) * HN_WORDS]) atomicMax(HNR[place_of(q) * HN_WORDS + 1u], k + 1u);
}
GRID_LOOP(f, WORLD[WD_HUSK_SLOTS])
