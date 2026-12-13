// The live clouds of each dish at its cadence, counted in CLIVE (see `pool_pmark`).
#pragma buffers WORLD DSTATE PUFF CLIVE
layout(local_size_x = 64) in;
#include "include/pool.glsl"

void f(uint k) {
	if (PUFF[k * 8u + 5u] < 0.5) return;
	uint d = floatBitsToUint(PUFF[k * 8u + 5u]) - PUFF_ROW_BASE;
	if (DS(d, DS_STEP) % 16u == 15u) atomicAdd(CLIVE[d], 1u);
}
GRID_LOOP(f, WORLD[WD_CLOUD_SLOTS])
