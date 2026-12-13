// After a compaction (pa 1: a step) or a retarget (pa 0): each running row takes the next layout's start and count, a step also its step; a step also
// the world's next id (past every newborn of the pool, placed or not); the pool its slots in use.
#pragma buffers KID EXCK WORLD DSTATE DISHP DNEXT
layout(local_size_x = 64) in;
#include "include/pool.glsl"
#include "include/dish_next.glsl"
#include "include/flag.glsl"

void setcount_row(uint d) {
	if (d == 0u) {
		if (pcs.pa > 0.5) {  // (the newborns of the whole pool: the scan's last value and last flag, over the slots of the step that ran)
			uint n = WORLD[WD_SLOTS], kids = n > 0u ? EXCK[n - 1u] + KID[n - 1u] : 0u;
			uint lo = WORLD[WD_NEXT_ID_LO] + kids;
			if (lo < WORLD[WD_NEXT_ID_LO]) WORLD[WD_NEXT_ID_HI] += 1u;
			WORLD[WD_NEXT_ID_LO] = lo;
		}
		WORLD[WD_SLOTS] = DNEXT[DN_TOTAL_WORD];
	}
	if (!FLAG(d, DPF_RUNNING)) return;
	DS(d, DS_START) = DN(d, DN_START); DS(d, DS_COUNT) = DS(d, DS_NEXT_COUNT);
	if (pcs.pa > 0.5) {
		DS(d, DS_STEP) += 1u;
	}
}
GRID_LOOP(setcount_row, D_MAX)
