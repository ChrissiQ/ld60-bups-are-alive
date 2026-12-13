// The nutrient picture of dish row `pcs.pa`: `pcs.pb` visible_above, `pcs.pc` alpha_scale, `pcs.pd` max_alpha.
#pragma buffers DISHP VIEW HAZEPIX
layout(local_size_x = 64) in;
#include "include/pool.glsl"

void f(uint l) {
	uint d = uint(pcs.pa);
	float c = VIEW[DPU(d, DP_FIELD_BASE) + l];
	uint px = 0u;
	if (c > pcs.pb) px = 230u | (191u << 8) | (77u << 16) | (uint(min(sqrt(c) * pcs.pc, pcs.pd)) << 24);
	HAZEPIX[l] = px;
}
GRID_LOOP(f, DPU(uint(pcs.pa), DP_SQUARES) * DPU(uint(pcs.pa), DP_SQUARES))
