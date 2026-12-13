// The deposits waiting (DPLO, DPHI), onto the grid (CONC), and cleared.
#pragma buffers WORLD SQUAREDISH DISHP CONC DPLO DPHI
layout(local_size_x = 64) in;
#include "include/pool.glsl"
#include "include/fixed.glsl"

void f(uint c, uint d, uint l) {
	float m = FIX20(DPHI[c], DPLO[c]);
	float sp = DPF(d, DP_SPACING);
	if (m > 0.0) CONC[c] += m / (sp * sp);
	DPLO[c] = 0u; DPHI[c] = 0u;
}
SQUARE_LOOP(f, WORLD[WD_SQUARES])
