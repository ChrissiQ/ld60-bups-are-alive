// The second pass of the marks' widening (see `pool_bin_wide_x`): BMARK2 to BMARK, along a column.
#pragma buffers WORLD DISHP BINDISH BMARK BMARK2
layout(local_size_x = 64) in;
#include "include/pool.glsl"
#include "include/list_margin.glsl"

void f(uint b) {
	uint d = BINDISH[b];
	if (d == NO_DISH) return;
	int nb = int(DPU(d, DP_BINS_ACROSS)), m = margin_of(d); uint base = DPU(d, DP_BIN_BASE);
	int l = int(b - base), bx = l % nb, by = l / nb;
	uint hit = 0u;
	for (int y = max(by - m, 0); y <= min(by + m, nb - 1) && hit == 0u; y++) hit = BMARK2[base + uint(y * nb + bx)];
	BMARK[b] = hit;
}
GRID_LOOP(f, WORLD[WD_BINS])
