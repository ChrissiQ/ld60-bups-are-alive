// What the screen asks of dish row `pcs.pa`'s live husks (live as in `pool_husk_mark`: alive and with a piece not yet let go), between steps. HUSK2,
// the cull's scratch, is free then. `pool_husk_view`: each one as a 2D MultiMesh transform (8 floats: a unit basis, its place), packed into HUSK2 in
// no set order (HVC[0] counts them; the screen draws them all alike, so the order does not show).
#pragma buffers WORLD HUSK HUSK2 HVC
layout(local_size_x = 64) in;
#include "include/pool.glsl"
#include "include/husk.glsl"

void f(uint k) {
	uint o = k * 8u;
	if (HUSK[o + 6u] < 0.5 || int(HUSK[o + 4u]) >= int(HUSK_PIECES) || floatBitsToUint(HUSK[o + 5u]) - PUFF_ROW_BASE != uint(pcs.pa)) return;
	uint q = atomicAdd(HVC[0], 1u) * 8u;
	HUSK2[q] = 1.0; HUSK2[q + 1u] = 0.0; HUSK2[q + 2u] = 0.0; HUSK2[q + 3u] = HUSK[o];
	HUSK2[q + 4u] = 0.0; HUSK2[q + 5u] = 1.0; HUSK2[q + 6u] = 0.0; HUSK2[q + 7u] = HUSK[o + 1u];
}
GRID_LOOP(f, WORLD[WD_HUSK_SLOTS])
