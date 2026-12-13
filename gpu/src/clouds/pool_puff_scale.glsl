// The share each cloud can give of what is asked of it (PSCALE).
#pragma buffers WORLD PUFF PDLO PDHI PSCALE
layout(local_size_x = 64) in;
#include "include/pool.glsl"
#include "include/fixed.glsl"

void f(uint k) {
	float d = FIX20(PDHI[k], PDLO[k]);
	float mass = PUFF[k * 8u + 2u];
	PSCALE[k] = d > 0.0 ? min(1.0, mass / d) : 0.0;
}
GRID_LOOP(f, WORLD[WD_CLOUD_SLOTS])
