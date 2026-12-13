// The bups whose square is not listed when the swim has moved them (the reads of the demand and the apply that scan the cloud slots): counted in
// WD_FALLBACKS. A read cannot count itself, an atomic add in the readers changes the arithmetic the compiler makes of them.
#pragma buffers WORLD BLKDISH DSTATE DISHP BUPS BMARK
layout(local_size_x = 64) in;
#include "include/pool.glsl"

void f(uint i, uint d, uint l) {
	uint b = i * RECORD_WORDS;
	int nb = int(DPU(d, DP_BINS_ACROSS)); float bs = DPF(d, DP_BIN_SIZE), org = DPF(d, DP_RADIUS);
	if (nb == 0) return;
	int bx = clamp(int((BUPS[b + R_X] + org) / bs), 0, nb - 1), by = clamp(int((BUPS[b + R_Y] + org) / bs), 0, nb - 1);
	if (BMARK[DPU(d, DP_BIN_BASE) + uint(by * nb + bx)] == 0u) atomicAdd(WORLD[WD_FALLBACKS], 1u);
}
BUP_LOOP(f)
