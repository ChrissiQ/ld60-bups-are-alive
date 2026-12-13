// The donors into their buckets' places in DLIST (`include/conj.glsl`).
#pragma buffers WORLD BLKDISH DSTATE CBKT DOFF DLIST
layout(local_size_x = 64) in;
#include "include/random.glsl"
#include "include/pool.glsl"
#include "include/conj.glsl"

void conj_scatter(uint i, uint d, uint l) {
	if (DS(d, DS_DONORS) == 0u) return;
	uint h = CBKT[i];
	if (h != NOT_DONOR) DLIST[atomicAdd(DOFF[h], 1u)] = i;
}
BUP_LOOP(conj_scatter)
