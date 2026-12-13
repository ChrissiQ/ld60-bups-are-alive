// density_clear: the sums to zero and the count of bups the capsule path must draw (VO_LARGE).
#pragma buffers VP DEN VOUT
layout(local_size_x = 64) in;
#include "include/pool.glsl"

void f(uint k) {
	DEN[k] = 0u;
	if (k == 0u) VOUT[VO_LARGE] = 0u;
}
GRID_LOOP(f, VP[VW_DEN_W] * VP[VW_DEN_H] * DENSITY_WORDS)
