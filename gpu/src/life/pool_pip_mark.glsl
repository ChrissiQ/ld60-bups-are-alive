// The moved bups marked (`include/pipette.glsl`).
#pragma buffers BUPS_U SURV PIPDST WORLD BLKDISH DSTATE DNEXT
layout(local_size_x = 64) in;
#include "include/pool.glsl"
#include "include/pipette.glsl"

void pip_mark(uint i, uint d, uint l) {
	bool moved = false;
	uint b = i * RECORD_WORDS;
	if (d == pip_src() && l < DS(d, DS_COUNT)) {
		float dx = uintBitsToFloat(BUPS_U[b + R_X]) - pcs.pa, dy = uintBitsToFloat(BUPS_U[b + R_Y]) - pcs.pb;
		moved = dx * dx + dy * dy <= pcs.pc * pcs.pc;
	}
	SURV[i] = moved ? 1u : 0u;
	PIPDST[i] = moved ? pip_dst() : NO_DISH;
}
SLOT_LOOP(pip_mark)
