// Each dish's lists cut to its own quota of entries (`include/list_cut.glsl`).
#pragma buffers WORLD DSTATE DISHP BINS BINC
layout(local_size_x = 64) in;
#include "include/pool.glsl"
#include "include/list_cut.glsl"

void f(uint d) { DS(d, DS_ENTRIES_CUT) += cut_from(d, true, ENTRIES_PER_CLOUD_MOST * min(DPU(d, DP_CLOUD_QUOTA), 4194304u)); }
GRID_LOOP(f, D_MAX)
