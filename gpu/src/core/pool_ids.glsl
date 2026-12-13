// The ids of `pcs.pb` records from slot `pcs.pa` on, as (low word, high word) pairs from CHILD's start: what SimCore reads for a dish's live ids and
// a pipette's moved ids (8 bytes a bup instead of its record). CHILD holds a step's newborns only within the step, so between iterations it is free.
#pragma buffers BUPS_U CHILD_U
layout(local_size_x = 64) in;
#include "include/pool.glsl"

void f(uint k) {
	uint b = (uint(pcs.pa) + k) * RECORD_WORDS;
	CHILD_U[k * 2u] = BUPS_U[b + R_ID_LO];
	CHILD_U[k * 2u + 1u] = BUPS_U[b + R_ID_HI];
}
GRID_LOOP(f, uint(pcs.pb))
