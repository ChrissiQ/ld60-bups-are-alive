// The clouds and husks of dish row `pcs.pa` leave the pool (its row is about to be another dish's): their slots become empty, and the next compaction
// or cull drops them.
#pragma buffers WORLD PUFF HUSK
layout(local_size_x = 64) in;
#include "include/pool.glsl"

void f(uint k) {
	uint word = PUFF_ROW_BASE + uint(pcs.pa);
	if (k < WORLD[WD_CLOUD_SLOTS] && floatBitsToUint(PUFF[k * 8u + 5u]) == word) PUFF[k * 8u + 5u] = 0.0;
	if (k < WORLD[WD_HUSK_SLOTS] && floatBitsToUint(HUSK[k * 8u + 5u]) == word) { HUSK[k * 8u + 5u] = 0.0; HUSK[k * 8u + 6u] = 0.0; }
}
GRID_LOOP(f, max(WORLD[WD_CLOUD_SLOTS], WORLD[WD_HUSK_SLOTS]))
