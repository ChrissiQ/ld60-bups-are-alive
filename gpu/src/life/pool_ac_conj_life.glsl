// `pool_ac_apply`, `pool_conj_apply` and `pool_life` in one pass over the slots (what the step runs; the three kernels stay for the checks that run
// them alone), with `pool_donor_life` after it: each record is read once for all three. A bup takes up its acetate first, as it would in the pass
// before, since a recipient's metabolism, which sets its yield, may then change; then conjugation, which reads only the donors' genes, places and
// masses; then its life. Only a donor's record is read by another thread (a recipient's), and a donor's life changes its mass, so the donors (those
// of the donors' index, CBKT) live in `pool_donor_life`, after every recipient has read them.
#pragma buffers P BUPS CHILD SURV KID WORLD BLKDISH DSTATE DISHP WANT2 SQUARE2 SCALE2 CBKT DCNT DOFF DLIST DBIT NEARBY
layout(local_size_x = 64) in;
#include "include/random.glsl"
#include "include/pool.glsl"
#include "include/conj.glsl"
#include "include/flag.glsl"
#include "include/ac_apply.glsl"
#include "include/conj_apply.glsl"
#include "include/life.glsl"

void ac_conj_life(uint i, uint d, uint l) {
	if (d != NO_DISH && l < DS(d, DS_COUNT)) {
		ac_apply(i, d, l);
		conj_apply(i, d, l);
		if (CBKT[i] != NOT_DONOR) return;
	}
	life_slot(i, d, l);
}
SLOT_LOOP(ac_conj_life)
