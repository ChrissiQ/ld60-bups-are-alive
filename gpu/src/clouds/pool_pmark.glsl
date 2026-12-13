// The compaction of the pool's clouds, a stable one (every dish's order is kept): mark, scan (pf), copy the kept to PUFF2, copy back, set the top.
// The host runs it every 16 world steps. Every step, after the deaths' clouds and the husks' pieces and before the dishes' steps are counted
// (`pool_setcount`), `pool_cloud_live` (and `pool_husk_live`) count in CLIVE (zero between steps: a dish's clouds at CLIVE[row],
// its husks at CLIVE[D_MAX + row]) the live clouds and husks of each dish whose own step is at its cadence (DS_STEP % 16 == 15: after its steps 15,
// 31, ..., counted from its load), and `pool_cloud_cadence` makes them the dish's virtual counters DS_CLOUD_SLOTS and DS_HUSKS. So when a compaction
// or a cull frees the pool's slots never changes what a dish does.
#pragma buffers WORLD PUFF PAL
layout(local_size_x = 64) in;
#include "include/pool.glsl"

void f(uint k) { PAL[k] = PUFF[k * 8u + 5u] > 0.5 ? 1u : 0u; }
GRID_LOOP(f, WORLD[WD_CLOUD_SLOTS])
