// The least squared distance from each place to a live husk within its reach (`include/husk_near.glsl`).
#pragma buffers WORLD HUSK HNQ HNR
layout(local_size_x = 64) in;
#include "include/pool.glsl"
#include "include/husk.glsl"
#include "include/husk_near.glsl"

void f(uint k) {
	uint o, bits;
	if (!husk_of(k, o)) return;
	for (uint q = 0u; q < uint(pcs.pb); q++) if (within(o, q, bits)) atomicMin(HNR[place_of(q) * HN_WORDS], bits);
}
GRID_LOOP(f, WORLD[WD_HUSK_SLOTS])
