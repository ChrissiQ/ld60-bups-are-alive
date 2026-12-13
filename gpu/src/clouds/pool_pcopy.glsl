// The kept clouds back from PUFF2 to PUFF (see `pool_pmark`), half a cloud a thread.
#pragma buffers WORLD PAL PEXC PUFF_V PUFF2_V
layout(local_size_x = 64) in;
#include "include/pool.glsl"

void f(uint t) { PUFF_V[t] = PUFF2_V[t]; }
GRID_LOOP(f, (WORLD[WD_CLOUD_SLOTS] > 0u ? (PEXC[WORLD[WD_CLOUD_SLOTS] - 1u] + PAL[WORLD[WD_CLOUD_SLOTS] - 1u]) * 2u : 0u))
