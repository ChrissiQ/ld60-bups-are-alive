// The donors' lives, after `pool_ac_conj_life`: every donor is in DLIST once, and the scatter leaves the last bucket's DOFF at their number.
#pragma buffers P BUPS CHILD SURV KID WORLD BLKDISH DSTATE DISHP DOFF DLIST NEARBY
layout(local_size_x = 64) in;
#include "include/random.glsl"
#include "include/pool.glsl"
#include "include/conj.glsl"
#include "include/flag.glsl"
#include "include/life.glsl"

void donor_life(uint k) {
	uint i = DLIST[k], d = BLKDISH[i >> BLK_SHIFT];
	life_slot(i, d, i - DS(d, DS_START));
}
GRID_LOOP(donor_life, DOFF[CONJ_BUCKETS - 1u])
