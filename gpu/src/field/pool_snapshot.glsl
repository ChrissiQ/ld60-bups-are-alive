// The field as the bups read it this step (EFF): each square the concentration of the square that owns it, 0 where none does. And the words of the dish's
// neighbourhoods (NEARBY, at the dish's first squares: `include/nearby.glsl`) cleared for the step's count.
#pragma buffers P WORLD SQUAREDISH DISHP CONC OWNER EFF NEARBY
layout(local_size_x = 64) in;
#include "include/pool.glsl"

void f(uint c, uint d, uint l) {
	int o = OWNER[c]; EFF[c] = o >= 0 ? CONC[o] : 0.0;
	uint a = DPU(d, DP_NEARBY);
	if (l < a * a) { NEARBY[2u * c] = 0u; NEARBY[2u * c + 1u] = 0u; }
}
SQUARE_LOOP(f, WORLD[WD_SQUARES])
