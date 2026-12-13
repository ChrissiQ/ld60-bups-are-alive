// What the lone diffusion passes (SimCore.lone_field, for checks) do to leave the pool where the fused pass does: both fields' B buffers hold the
// diffused values.
#pragma buffers P WORLD SQUAREDISH DISHP CONC EFF CONC2 CONC2B
layout(local_size_x = 64) in;
#include "include/pool.glsl"

void f(uint c, uint d, uint l) { EFF[c] = CONC[c]; CONC2B[c] = CONC2[c]; }
SQUARE_LOOP(f, WORLD[WD_SQUARES])
