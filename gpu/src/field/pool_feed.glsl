// A step's feed, onto the grid: the dish's (DP_FEED) by each square's weight (WGT).
#pragma buffers P WORLD SQUAREDISH DISHP CONC WGT
layout(local_size_x = 64) in;
#include "include/pool.glsl"

void f(uint c, uint d, uint l) { CONC[c] += DPF(d, DP_FEED) * WGT[c]; }
SQUARE_LOOP(f, WORLD[WD_SQUARES])
