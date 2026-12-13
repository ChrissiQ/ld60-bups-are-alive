// What the bups took, off each cloud's mass.
#pragma buffers WORLD PUFF PDLO PDHI PSCALE
layout(local_size_x = 64) in;
#include "include/pool.glsl"
#include "include/fixed.glsl"

void f(uint k) {
	float d = FIX20(PDHI[k], PDLO[k]);
	if (d > 0.0) PUFF[k * 8u + 2u] = max(PUFF[k * 8u + 2u] - d * PSCALE[k], 0.0);
}
GRID_LOOP(f, WORLD[WD_CLOUD_SLOTS])
