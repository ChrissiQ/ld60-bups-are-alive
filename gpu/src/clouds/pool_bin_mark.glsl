// The square each bup is in, marked to be listed.
// The lists: a cloud is entered in every listed square its reach covers, and a cloud with no reach (its peak is under its cut: spread thin or eaten
// down, it is nothing a bup can tell from the medium or take from) in none. It keeps its slot and its mass until it has spread to a cell and goes to
// the grid, but no list holds it, so no bup reads it: in a crowded dish most clouds are of this kind. A square is listed only when a bup can read it
// this step: `pool_bin_mark` marks the square each bup of a dish is in, and the two passes after it (`pool_bin_wide_x`, `pool_bin_wide_y`) widen the
// marks by the squares a bup can swim in one step (the margin: at most the drift of a step plus four standard deviations of its spread, at the
// fastest speed a gene can reach, in squares), so a bup finds its square listed; a read that finds its square unlisted (a bup that was made or moved
// further, a probe far from every bup) takes its clouds from the cloud slots instead, in index order, with the same test and the same values as an
// entry has, so it sums what the list would have (`bin_list`, `slot_entry`; `pool_bin_misses` counts the bups that read so, in WD_FALLBACKS). The
// count and the scatter both take a cloud's squares from the square root of the reach word the count has stored (word 6). The root of the stored
// square can differ in its last bit from the reach it was squared from, and a count and a scatter that differed on a square would leave which cloud a
// full square drops to the order the threads ran in.
#pragma buffers WORLD BLKDISH DSTATE DISHP BUPS BMARK
layout(local_size_x = 64) in;
#include "include/pool.glsl"

void f(uint i, uint d, uint l) {
	uint b = i * RECORD_WORDS;
	int nb = int(DPU(d, DP_BINS_ACROSS)); float bs = DPF(d, DP_BIN_SIZE), org = DPF(d, DP_RADIUS);
	if (nb == 0) return;
	int bx = clamp(int((BUPS[b + R_X] + org) / bs), 0, nb - 1), by = clamp(int((BUPS[b + R_Y] + org) / bs), 0, nb - 1);
	BMARK[DPU(d, DP_BIN_BASE) + uint(by * nb + bx)] = 1u;
}
BUP_LOOP(f)
