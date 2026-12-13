// Before a batch: every dish's births, deaths and moves of the batch start from 0 (before a retarget pass, which counts its moves).
#pragma buffers DSTATE
layout(local_size_x = 64) in;
#include "include/pool.glsl"

void ev_begin(uint d) { DS(d, DS_BIRTHS) = 0u; DS(d, DS_DEATHS) = 0u; DS(d, DS_MOVED_IN) = 0u; DS(d, DS_MOVED_OUT) = 0u; }
GRID_LOOP(ev_begin, D_MAX)
