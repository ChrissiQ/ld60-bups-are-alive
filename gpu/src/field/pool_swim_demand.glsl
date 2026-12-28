// `pool_swim` and `pool_demand` in one pass over the bups (what the step runs; the two kernels stay for the checks that run them alone): a bup's
// demand reads only its own record, which only its own swim writes, and the field's snapshot and the clouds' lists, which swimming leaves alone. The
// energy ledger's upkeep (LG_UPKEEP) is what its reserve and body (at COST_PER_MASS) lost in the swim: the upkeep, what a costly trait burns as it grows, or a starving bup's maintenance
// (its growth only moves reserve into body). A bup that wants of the clouds keeps what it read of them in CLOUDC for `pool_apply_count`, which would
// read the same lists at the same place. After the swim a bup of a dish that will trim adds itself and its growth to its neighbourhood
// (`include/nearby.glsl`).
#pragma buffers P WORLD BLKDISH DSTATE DISHP BUPS EFF EFF4 TABLE OWNER CONC WANT WANTC CLOUDC SQUAREOF DLO DHI RLO RHI ALO AHI ENTD BINS BINC BMARK PUFF PDLO PDHI NEARBY
layout(local_size_x = 64) in;
#define KEEP_CLOUDC
#include "include/random.glsl"
#include "include/pool.glsl"
#include "include/fixed.glsl"
#include "include/field_read.glsl"
#include "include/field_read_own.glsl"
#include "include/lookup.glsl"
#include "include/cloud_read.glsl"
#include "include/swim.glsl"
#include "include/nearby.glsl"
#include "include/demand.glsl"

void swim_demand(uint i, uint d, uint l) {
	uint b = i * RECORD_WORDS;
	float energy0 = BUPS[b + R_ENERGY], mass0 = BUPS[b + R_MASS];
	swim(i, d, l);
	nearby_count(d, BUPS[b + R_X], BUPS[b + R_Y], mass0, BUPS[b + R_MASS]);
	float lost = (energy0 - BUPS[b + R_ENERGY]) + P[P_COST_PER_MASS] * (mass0 - BUPS[b + R_MASS]);
	LEDGER(d, LG_UPKEEP, lost)
	LEDGER(d, LG_MADE, -lost)
	demand(i, d, l);
}
BUP_LOOP(swim_demand)
