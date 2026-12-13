// What the bups ask of each square (`include/demand.glsl`), zeroed.
#pragma buffers P WORLD SQUAREDISH DISHP DLO DHI RLO RHI ALO AHI
layout(local_size_x = 64) in;
#include "include/pool.glsl"

void f(uint c, uint d, uint l) { DLO[c] = 0u; DHI[c] = 0u; RLO[c] = 0u; RHI[c] = 0u; ALO[c] = 0u; AHI[c] = 0u; }
SQUARE_LOOP(f, WORLD[WD_SQUARES])
