// The bups to their slots of the next layout, the moved ones shifted (`include/pipette.glsl`).
#pragma buffers BUPS_V4U BUPS2_V4U SURV EXCS WORLD BLKDISH DSTATE DNEXT
layout(local_size_x = 64) in;
#include "include/pool.glsl"
#include "include/dish_next.glsl"
#include "include/pipette.glsl"

void pip_piece(uint t) {
	uint i = t / RECORD_VEC4, part = t % RECORD_VEC4;
	uint d = BLKDISH[i >> BLK_SHIFT];
	if (d == NO_DISH) return;
	uint l = i - DS(d, DS_START);
	if (l >= DS(d, DS_COUNT)) return;
	uvec4 v = BUPS_V4U[i * RECORD_VEC4 + part];
	uint t_ = d, at = l;  // (the dish the bup is in after the pass, and its place there)
	if (d == pip_src()) {
		uint before = EXCS[i] - DN(d, DN_SURV_BASE);  // (the moved bups before this one in the dish)
		if (SURV[i] == 1u) {
			t_ = pip_dst();
			at = DS(t_, DS_COUNT) + before;
			if (part == R_GENERATION / 4u) v[R_GENERATION % 4u] = 0u;  // (its line starts again in this dish)
			if (part == R_X / 4u) { v[R_X % 4u] = floatBitsToUint(uintBitsToFloat(v[R_X % 4u]) - pcs.pa); v[R_Y % 4u] = floatBitsToUint(uintBitsToFloat(v[R_Y % 4u]) - pcs.pb); }
		} else {
			at = l - before;
		}
	}
	if (at < DS(t_, DS_NEXT_COUNT)) BUPS2_V4U[(DN(t_, DN_START) + at) * RECORD_VEC4 + part] = v;
}
GRID_LOOP(pip_piece, WORLD[WD_SLOTS] * RECORD_VEC4)
