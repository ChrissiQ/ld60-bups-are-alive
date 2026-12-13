// The sums of `pool_view_faint`, zeroed for dish row `pcs.pa`.
#pragma buffers DISHP FAINTLO FAINTHI
layout(local_size_x = 64) in;
#include "include/pool.glsl"

void f(uint l) { FAINTLO[l] = 0u; FAINTHI[l] = 0u; }
GRID_LOOP(f, DPU(uint(pcs.pa), DP_SQUARES) * DPU(uint(pcs.pa), DP_SQUARES))
