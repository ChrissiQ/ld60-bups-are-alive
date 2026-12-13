// The margin's widening, a pass along each axis (a square a thread: the dish of a square from BINDISH): BMARK to BMARK2 along a row, then BMARK2 to
// BMARK along a column.
#pragma buffers WORLD DISHP BINDISH BMARK BMARK2
layout(local_size_x = 64) in;
#include "include/pool.glsl"
#include "include/list_margin.glsl"

void f(uint b) {
	uint d = BINDISH[b];
	if (d == NO_DISH) return;
	if (pcs.pb >= 1e8) { BMARK2[b] = 1u; return; }
	int nb = int(DPU(d, DP_BINS_ACROSS)), m = margin_of(d); uint base = DPU(d, DP_BIN_BASE);
	int l = int(b - base), bx = l % nb, by = l / nb;
	uint hit = 0u;
	for (int x = max(bx - m, 0); x <= min(bx + m, nb - 1) && hit == 0u; x++) hit = BMARK[base + uint(by * nb + x)];
	BMARK2[b] = hit;
}
GRID_LOOP(f, WORLD[WD_BINS])
