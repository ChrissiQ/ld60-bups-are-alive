// `pool_apply` and `pool_conj_count` in one pass over the bups (what the step runs, after `pool_conj_clear`): the donors' index needs only their
// places, masses and flags, which nothing after swimming changes, so it is counted while `pool_apply` has the record. What a bup read of the clouds
// is `pool_swim_demand`'s (CLOUDC): the same lists at the same place.
#pragma buffers P WORLD BLKDISH DSTATE DISHP BUPS EFF4 WANT WANTC SQUAREOF SCALE ENTD BINS BINC BMARK PUFF PSCALE OWNER CONC CONC2B WANT2 SQUARE2 AWLO AWHI ADLO ADHI CLOUDC CBKT DCNT DBIT
layout(local_size_x = 64) in;
#define KEEP_CLOUDC
#include "include/random.glsl"
#include "include/pool.glsl"
#include "include/fixed.glsl"
#include "include/field_read.glsl"
#include "include/cloud_read.glsl"
#include "include/conj.glsl"
#include "include/dish_next.glsl"
#include "include/apply.glsl"
#include "include/conj_count.glsl"

void apply_count(uint i, uint d, uint l) { apply_bup(i, d, l); conj_count(i, d, l); }
BUP_LOOP(apply_count)
