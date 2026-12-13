// The counts in CLIVE into the dishes' DS_CLOUD_SLOTS and DS_HUSKS (see `pool_pmark`). A thread a dish row (D_MAX of them, most not running).
#pragma buffers DSTATE DISHP CLIVE
layout(local_size_x = 64) in;
#include "include/pool.glsl"

void f(uint d) {
	if (((DPU(d, DP_FLAGS) >> DPF_RUNNING) & 1u) == 0u) return;
	if (DS(d, DS_STEP) % 16u == 15u) { DS(d, DS_CLOUD_SLOTS) = CLIVE[d]; DS(d, DS_HUSKS) = CLIVE[D_MAX + d]; CLIVE[d] = 0u; CLIVE[D_MAX + d] = 0u; }
}
GRID_LOOP(f, D_MAX)
