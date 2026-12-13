// The live husks of each dish at its cadence (see `pool_cloud_live`), in CLIVE from D_MAX.
#pragma buffers WORLD DSTATE HUSK CLIVE
layout(local_size_x = 64) in;
#include "include/pool.glsl"
#include "include/husk.glsl"

void f(uint k) {
	uint o = k * 8u;
	if (HUSK[o + 6u] < 0.5 || int(HUSK[o + 4u]) >= int(HUSK_PIECES)) return;
	uint d = floatBitsToUint(HUSK[o + 5u]) - PUFF_ROW_BASE;
	if (DS(d, DS_STEP) % 16u == 15u) atomicAdd(CLIVE[D_MAX + d], 1u);
}
GRID_LOOP(f, WORLD[WD_HUSK_SLOTS])
