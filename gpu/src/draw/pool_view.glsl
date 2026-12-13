// The field picture of dish row `pcs.pa`, the nutrient on the grid and the clouds' (summed by `pool_view_faint`: FAINTLO, FAINTHI), as VIEW: the
// concentration at the cell's centre. VIEW is indexed by pool cell.
#pragma buffers DISHP CONC INSIDE VIEW FAINTLO FAINTHI
layout(local_size_x = 64) in;
#include "include/pool.glsl"
#include "include/fixed.glsl"

void f(uint l) {
	uint d = uint(pcs.pa), c = DPU(d, DP_FIELD_BASE) + l;
	float v = CONC[c];
	if (INSIDE[c] != 0) v += FIX30(FAINTHI[l], FAINTLO[l]) / FAINT_UNIT;
	VIEW[c] = v;
}
GRID_LOOP(f, DPU(uint(pcs.pa), DP_SQUARES) * DPU(uint(pcs.pa), DP_SQUARES))
