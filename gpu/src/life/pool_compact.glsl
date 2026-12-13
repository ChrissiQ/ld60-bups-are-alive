// The bups of the next layout (one thread per 16 bytes of a record of the layout now, into the other half): a kept bup goes to its dish's next start
// plus its rank among the dish's kept ones, a newborn the dish places after them, with its id (the world's next id plus its rank among every newborn
// of the pool, in slot order: 64 bits in R_ID_LO and R_ID_HI, with the carry). Nothing is placed at or past the dish's next count (DP_CAP's cut of
// the newborns, and `pool_slot_check`'s of a layout past the slots).
#pragma buffers BUPS_V4U BUPS2_V4U CHILD_V4U SURV KID EXCS EXCK WORLD BLKDISH DSTATE DNEXT
layout(local_size_x = 64) in;
#include "include/pool.glsl"
#include "include/dish_next.glsl"

void compact_piece(uint t) {
	uint i = t / RECORD_VEC4, part = t % RECORD_VEC4;
	uint d = BLKDISH[i >> BLK_SHIFT];
	if (d == NO_DISH || i - DS(d, DS_START) >= DS(d, DS_COUNT)) return;
	uint next = DS(d, DS_NEXT_COUNT);
	if (SURV[i] == 1u) {
		uint rank = EXCS[i] - DN(d, DN_SURV_BASE);
		if (rank < next) BUPS2_V4U[(DN(d, DN_START) + rank) * RECORD_VEC4 + part] = BUPS_V4U[i * RECORD_VEC4 + part];
	}
	if (KID[i] == 1u) {
		uint k = EXCK[i] - DN(d, DN_KID_BASE), place = DS(d, DS_SURVIVORS) + k;
		if (place < next) {
			uvec4 v = CHILD_V4U[i * RECORD_VEC4 + part];
			uint lo = WORLD[WD_NEXT_ID_LO] + EXCK[i];
			if (part == R_ID_LO / 4u) v[R_ID_LO % 4u] = lo;
			if (part == R_ID_HI / 4u) v[R_ID_HI % 4u] = WORLD[WD_NEXT_ID_HI] + (lo < WORLD[WD_NEXT_ID_LO] ? 1u : 0u);
			BUPS2_V4U[(DN(d, DN_START) + place) * RECORD_VEC4 + part] = v;
		}
	}
}
GRID_LOOP(compact_piece, WORLD[WD_SLOTS] * RECORD_VEC4)
