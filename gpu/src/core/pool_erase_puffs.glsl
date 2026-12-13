// The eraser's share of the clouds (see `pool_erase_squares`).
#pragma buffers WORLD PUFF EDA
layout(local_size_x = 64) in;
#include "include/pool.glsl"

void f(uint k) {
	uint o = k * 8u;
	if (floatBitsToUint(PUFF[o + 5u]) != PUFF_ROW_BASE + uint(pcs.pa)) return;
	float r = EDA[0], s = EDA[1];
	float dist = sqrt((PUFF[o] - pcs.pb) * (PUFF[o] - pcs.pb) + (PUFF[o + 1u] - pcs.pc) * (PUFF[o + 1u] - pcs.pc));
	if (dist < r) PUFF[o + 2u] -= PUFF[o + 2u] * s * (1.0 - dist / r);
}
GRID_LOOP(f, WORLD[WD_CLOUD_SLOTS])
