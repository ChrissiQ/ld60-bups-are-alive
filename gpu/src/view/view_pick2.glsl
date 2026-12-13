// The first texel whose distance is the pick's least (see `view_pick`).
#pragma buffers VP VPD VOUT
layout(local_size_x = 64) in;
#include "include/pool.glsl"

void f(uint k) {
	if (VPD[k] != 0xFFFFFFFFu && VPD[k] == VOUT[VO_D2]) atomicMin(VOUT[VO_INDEX], k);
}
GRID_LOOP(f, VP[VW_PICK] != 0u ? VP[VW_COUNT] : 0u)
