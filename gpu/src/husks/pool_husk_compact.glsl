// The kept husks to their new slots in HUSK2 (see `pool_husk_mark`).
#pragma buffers WORLD HUSK HUSK2 HAL HKEEP
layout(local_size_x = 64) in;
#include "include/pool.glsl"

void f(uint k) {
	if (HAL[k] == 0u) return;
	uint o = k * 8u, q = HKEEP[k] * 8u;
	for (uint w = 0u; w < 8u; w++) HUSK2[q + w] = HUSK[o + w];
}
GRID_LOOP(f, WORLD[WD_HUSK_SLOTS])
