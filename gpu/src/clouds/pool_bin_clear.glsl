// Every square's list empty and its mark set, before a step's lists are made.
#pragma buffers WORLD BINC BMARK
layout(local_size_x = 64) in;
#include "include/pool.glsl"

// pcs.pa 1: every square is to be listed (the marking passes are left out), 0: none yet
void f(uint b) { BINC[b] = 0u; BMARK[b] = pcs.pa > 0.5 ? 1u : 0u; }
GRID_LOOP(f, WORLD[WD_BINS])
