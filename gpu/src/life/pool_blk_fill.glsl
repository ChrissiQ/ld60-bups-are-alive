// The block table of the next layout (into BLKDISH2, the other half's): each block of the next layout's slots belongs to the last row whose next
// start is at or before it (the starts rise with the row), if it lies inside that row's segment.
#pragma buffers DNEXT BLKDISH2
layout(local_size_x = 64) in;
#include "include/pool.glsl"
#include "include/dish_next.glsl"

void blk_fill(uint k) {
	uint at = k << BLK_SHIFT, lo = 0u, hi = D_MAX - 1u;
	while (lo < hi) { uint mid = (lo + hi + 1u) >> 1u; if (DN(mid, DN_START) <= at) lo = mid; else hi = mid - 1u; }
	BLKDISH2[k] = at < DN(lo, DN_START) + DN(lo, DN_SIZE) ? lo : NO_DISH;
}
GRID_LOOP(blk_fill, DNEXT[DN_TOTAL_WORD] >> BLK_SHIFT)
