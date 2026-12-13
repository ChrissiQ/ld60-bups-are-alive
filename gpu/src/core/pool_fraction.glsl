// The goals' question for dish row `pcs.pb`: how many of its bups hold record word `pcs.pa` (a gene, R_SPEED + g) at or above `pcs.pc` (the threshold
// as the host rounds it up to a float), counted into FRQ[`pcs.pd`]. An integer count, so the share the host works out from it does not depend on the
// order the threads run in.
#pragma buffers WORLD BLKDISH DSTATE BUPS FRQ
layout(local_size_x = 64) in;
#include "include/pool.glsl"

void f(uint i, uint d, uint l) {
	if (d == uint(pcs.pb) && BUPS[i * RECORD_WORDS + uint(pcs.pa)] >= pcs.pc) atomicAdd(FRQ[uint(pcs.pd)], 1u);
}
BUP_LOOP(f)
