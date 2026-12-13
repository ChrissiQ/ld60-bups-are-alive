// After pool_finalize or pool_pip_final: the next layout must fit the record slots (WD_SLOT_CAPACITY). The host's bound keeps it so; if it ever does
// not, this raises the overflow flag and cuts every segment that passes the capacity down to what is left of it (a dish past it keeps none), so that
// the block table, the compaction or the retarget and every later loop stay inside the buffers (they place a dish's bups only below its
// DS_NEXT_COUNT). The bups cut are lost, without events: the flag stays, the run is not the dishes' own.
#pragma buffers WORLD DNEXT DSTATE
layout(local_size_x = 64) in;
#include "include/pool.glsl"
#include "include/dish_next.glsl"

void main() {
	if (gl_GlobalInvocationID.x != 0u) return;
	uint total = DNEXT[DN_TOTAL_WORD], cap = WORLD[WD_SLOT_CAPACITY] & ~(BLK_SLOTS - 1u);
	if (total <= cap) return;
	WORLD[WD_OVERFLOW] = 1u;
	for (uint d = 0u; d < D_MAX; d++) {
		uint at = DN(d, DN_START), size = DN(d, DN_SIZE), room = at < cap ? cap - at : 0u;
		if (size <= room) continue;
		DN(d, DN_SIZE) = room; DS(d, DS_NEXT_COUNT) = min(DS(d, DS_NEXT_COUNT), room); DS(d, DS_OVERFLOW) = 1u;
	}
	DNEXT[DN_TOTAL_WORD] = cap;
}
