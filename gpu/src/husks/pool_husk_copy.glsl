// The kept husks back from HUSK2 to HUSK (see `pool_husk_mark`), a word a thread.
#pragma buffers WORLD HUSK HUSK2 HAL HKEEP
layout(local_size_x = 64) in;
#include "include/pool.glsl"

void f(uint t) { HUSK[t] = HUSK2[t]; }
GRID_LOOP(f, (WORLD[WD_HUSK_SLOTS] > 0u ? HKEEP[WORLD[WD_HUSK_SLOTS] - 1u] + HAL[WORLD[WD_HUSK_SLOTS] - 1u] : 0u) * 8u)
