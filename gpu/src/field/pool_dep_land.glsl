// The glucose that the diffusion left in EFF, with the deposits waiting added, into CONC (pool_dep_apply when the glucose was left in CONC), and the
// deposits cleared (a pair of words already zero is not written).
#pragma buffers P WORLD SQUAREDISH DISHP EFF CONC DPLO DPHI
layout(local_size_x = 64) in;
#include "include/pool.glsl"
#include "include/fixed.glsl"

void f(uint c, uint d, uint l) {
	float v = EFF[c];
	uint lo = DPLO[c], hi = DPHI[c];
	if (lo != 0u || hi != 0u) {
		float m = FIX20(hi, lo);
		float sp = DPF(d, DP_SPACING);
		if (m > 0.0) v += m / (sp * sp);
		DPLO[c] = 0u; DPHI[c] = 0u;
	}
	CONC[c] = v;
}
SQUARE_LOOP(f, WORLD[WD_SQUARES])
