// How many bups are visible, and the instances past them as nothing. pcs.pa: the groups view_count and view_scatter ran with (0: they did not run).
#pragma buffers VP VCOUNT VOFFS INST VOUT
layout(local_size_x = 64) in;
#include "include/pool.glsl"

void f(uint j) {
	uint g = pcs.pa > 0.5 ? uint(pcs.pa) - 1u : 0u;
	uint total = pcs.pa > 0.5 ? VOFFS[g] + VCOUNT[g] : 0u;  // (pa 0: the capsule build did not run: nothing is visible)
	if (j == 0u) VOUT[VO_VISIBLE] = total;
	if (j < total || j >= VP[VW_CAPACITY]) return;
	INST[j * 4u] = vec4(0.0); INST[j * 4u + 1u] = vec4(0.0); INST[j * 4u + 2u] = vec4(0.0); INST[j * 4u + 3u] = vec4(0.0);
}
GRID_LOOP(f, max(VP[VW_SLOTS], 1u))
