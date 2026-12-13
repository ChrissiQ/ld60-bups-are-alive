// The lists cut to the pool's physical entries, which raises the overflow flag, and what they asked for recorded for the host
// (`include/list_cut.glsl`).
#pragma buffers WORLD DSTATE DISHP BINS BINC
layout(local_size_x = 64) in;
#include "include/pool.glsl"
#include "include/list_cut.glsl"

void f(uint d) {
	if (d == 0u) {  // what the lists would ask for with every square listed (the count's sum), whatever is listed now
		uint full = WORLD[WD_ENTRIES_FULL];
		WORLD[WD_ENTRIES_FULL] = 0u;
		atomicMax(WORLD[WD_ENTRIES_PEAK], full);
		atomicMax(WORLD[WD_ENTRY_DENSITY], (full + max(WORLD[WD_CLOUD_SLOTS], 1u) - 1u) / max(WORLD[WD_CLOUD_SLOTS], 1u));
	}
	if (((DPU(d, DP_FLAGS) >> DPF_RUNNING) & 1u) == 0u) return;
	uint nbins = DPU(d, DP_BINS_ACROSS) * DPU(d, DP_BINS_ACROSS);
	if (nbins == 0u) return;
	if (cut_from(d, false, WORLD[WD_ENTRY_CAPACITY]) > 0u) { WORLD[WD_OVERFLOW] = 1u; DS(d, DS_OVERFLOW) = 1u; }
}
GRID_LOOP(f, D_MAX)
