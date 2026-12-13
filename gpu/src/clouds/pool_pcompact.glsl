// The kept clouds to their new slots in PUFF2 (see `pool_pmark`), half a cloud a thread.
#pragma buffers WORLD PAL PEXC PUFF_V PUFF2_V
layout(local_size_x = 64) in;
#include "include/pool.glsl"

void f(uint t) {
	uint k = t / 2u, part = t % 2u;
	if (PAL[k] == 1u) PUFF2_V[PEXC[k] * 2u + part] = PUFF_V[k * 2u + part];
}
GRID_LOOP(f, WORLD[WD_CLOUD_SLOTS] * 2u)
