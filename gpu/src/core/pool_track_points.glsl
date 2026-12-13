// After `pool_track` of set `pcs.pa`: each tracked bup as a point of the set's probes (SPQ, the first TRACKED points of the set: x, y, speed, sense
// range), so `pool_probe_full` in the same list gives the steering at each. The sense range is the bup's sense gene times the root of its size (the
// root of its mass) over the reference size, as the swim reads it. An id not found is a point at the dish's centre whose answer the host does not
// read.
#pragma buffers P TQ TR SPQ
layout(local_size_x = 64) in;
#include "include/pool.glsl"

void f(uint t) {
	uint s = uint(pcs.pa), q = s * TQ_WORDS, r = (s * TRACKED + t) * ANSWER_WORDS, o = (s * PROBES_MOST + t) * 4u;
	bool found = TR[r + R_ID_LO] == TQ[q + 1u + 2u * t] && TR[r + R_ID_HI] == TQ[q + 2u + 2u * t];
	float mass = max(uintBitsToFloat(TR[r + R_MASS]), 0.0);
	SPQ[o] = found ? uintBitsToFloat(TR[r + R_X]) : 0.0;
	SPQ[o + 1u] = found ? uintBitsToFloat(TR[r + R_Y]) : 0.0;
	SPQ[o + 2u] = found ? uintBitsToFloat(TR[r + R_SPEED]) : 0.0;
	SPQ[o + 3u] = found ? uintBitsToFloat(TR[r + R_SENSE]) * sqrt(sqrt(mass) / P[P_REFERENCE_SIZE]) : 1.0;
}
GRID_LOOP(f, min(TQ[uint(pcs.pa) * TQ_WORDS], TRACKED))
