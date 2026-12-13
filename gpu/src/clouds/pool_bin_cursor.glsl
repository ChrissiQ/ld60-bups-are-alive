// Where the scatter writes each square's next entry (BCUR): the start of its list, to begin with.
#pragma buffers WORLD BINS BCUR
layout(local_size_x = 64) in;
#include "include/pool.glsl"

void f(uint b) { BCUR[b] = BINS[b]; }
GRID_LOOP(f, WORLD[WD_BINS])
