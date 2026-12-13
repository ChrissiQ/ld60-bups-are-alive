// The family events of a step (after pool_finalize, before pool_compact), one pass over the bups: a dish's births and deaths of the step go to the
// event ring from the places pool_finalize gave the dish, in the order of its bups; a birth and a death carry the number of the dish they happened
// in; a newborn's id is the world's next id plus its rank among the pool's newborns. They go into event set `pcs.pb`; `pcs.pa` is the step's place in
// the batch.
#pragma buffers P BUPS_U CHILD_U SURV KID EXCS EXCK EVB EVD WORLD BLKDISH DSTATE DISHP DNEXT
layout(local_size_x = 64) in;
#include "include/pool.glsl"
#include "include/dish_next.glsl"

void event_bup(uint i, uint d, uint l) {
	uint kid = EXCK[i] - DN(d, DN_KID_BASE);
	uint cap = uint(P[P_EVENT_CAPACITY]), base = uint(pcs.pb) * cap, st = uint(pcs.pa);
	uint b = i * RECORD_WORDS;
	if (KID[i] == 1u && DS(d, DS_SURVIVORS) + kid < DS(d, DS_NEXT_COUNT)) {  // (a newborn `pool_compact` will place)
		uint slot = DN(d, DN_BIRTH_BASE) + kid;
		if (slot < cap) {
			uint o = (base + slot) * BIRTH_WORDS, c = i * RECORD_WORDS;
			uint lo = WORLD[WD_NEXT_ID_LO] + EXCK[i];
			EVB[o + EB_ID_LO] = lo; EVB[o + EB_ID_HI] = WORLD[WD_NEXT_ID_HI] + (lo < WORLD[WD_NEXT_ID_LO] ? 1u : 0u);
			EVB[o + EB_PARENT_LO] = BUPS_U[b + R_ID_LO]; EVB[o + EB_PARENT_HI] = BUPS_U[b + R_ID_HI]; EVB[o + EB_STEP] = (DPU(d, DP_NUMBER) << EV_DISH_SHIFT) | (st & EV_STEP_MASK);
			EVB[o + EB_DIVISIONS] = uint(uintBitsToFloat(CHILD_U[c + R_DIVISIONS])); EVB[o + EB_TRAITS] = (uint(uintBitsToFloat(CHILD_U[c + R_MUTATIONS])) & EV_LOW_MASK) | ((uint(uintBitsToFloat(CHILD_U[c + R_REACH]) + 0.5) & EV_REACH_MASK) << EV_REACH_SHIFT) | (uintBitsToFloat(CHILD_U[c + R_DONOR]) > 0.5 ? (1u << EV_DONOR_SHIFT) : 0u);
			EVB[o + EB_SPEED] = CHILD_U[c + R_SPEED]; EVB[o + EB_SENSE] = CHILD_U[c + R_SENSE]; EVB[o + EB_METABOLISM] = CHILD_U[c + R_METABOLISM]; EVB[o + EB_SIZE] = CHILD_U[c + R_SIZE];
			EVB[o + EB_HUE] = CHILD_U[c + R_HUE]; EVB[o + EB_SAT] = CHILD_U[c + R_SAT]; EVB[o + EB_VAL] = CHILD_U[c + R_VAL]; EVB[o + EB_HARM] = CHILD_U[c + R_HARM];
			EVB[o + EB_MUTATOR] = CHILD_U[c + R_MUTATOR];
		} else atomicAdd(DS(d, DS_BIRTHS_LOST), 1u);
	}
	if (SURV[i] == 0u) {
		uint slot = DN(d, DN_DEATH_BASE) + (l - (EXCS[i] - DN(d, DN_SURV_BASE)));  // (the bups not kept before this one)
		if (slot < cap) {
			uint o = (base + slot) * DEATH_WORDS;
			EVD[o + ED_ID_LO] = BUPS_U[b + R_ID_LO]; EVD[o + ED_ID_HI] = BUPS_U[b + R_ID_HI]; EVD[o + ED_STEP] = (DPU(d, DP_NUMBER) << EV_DISH_SHIFT) | (st & EV_STEP_MASK); EVD[o + ED_TRAITS] = (uint(uintBitsToFloat(BUPS_U[b + R_DIVISIONS])) & EV_LOW_MASK) | ((uint(uintBitsToFloat(BUPS_U[b + R_REACH]) + 0.5) & EV_REACH_MASK) << EV_REACH_SHIFT) | (uintBitsToFloat(BUPS_U[b + R_DONOR]) > 0.5 ? (1u << EV_DONOR_SHIFT) : 0u);
			EVD[o + ED_MASS] = BUPS_U[b + R_MASS]; EVD[o + ED_X] = BUPS_U[b + R_X]; EVD[o + ED_Y] = BUPS_U[b + R_Y];
			EVD[o + ED_GIVES] = uintBitsToFloat(BUPS_U[b + R_PY]) == -2.0 ? floatBitsToUint(P[P_DEATH_GIVE] * uintBitsToFloat(BUPS_U[b + R_MASS])) : 0u;  // (where it died and what it gives back: 0 for a trimmed one)
			EVD[o + ED_ENERGY] = BUPS_U[b + R_ENERGY]; EVD[o + ED_BIRTH_MASS] = BUPS_U[b + R_BIRTH_MASS];  // (its own energy, and the mass it was born with)
			EVD[o + ED_SPEED] = BUPS_U[b + R_SPEED]; EVD[o + ED_SENSE] = BUPS_U[b + R_SENSE]; EVD[o + ED_METABOLISM] = BUPS_U[b + R_METABOLISM]; EVD[o + ED_SIZE] = BUPS_U[b + R_SIZE];  // (its genes as it died)
		} else atomicAdd(DS(d, DS_DEATHS_LOST), 1u);
	}
}
BUP_LOOP(event_bup)
