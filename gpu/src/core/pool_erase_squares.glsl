// The eraser on dish row `pcs.pa` a disc at (pcs.pb, pcs.pc) of radius ERASE's x and strength its y takes from each cell inside the dish whose centre
// lies within it, and from each of the dish's clouds whose centre does, the share strength x (1 - d / radius).
#pragma buffers WORLD SQUAREDISH DISHP INSIDE CONC EDA
layout(local_size_x = 64) in;
#include "include/pool.glsl"

void f(uint c, uint d, uint l) {
	if (d != uint(pcs.pa) || INSIDE[c] == 0) return;
	int n = int(DPU(d, DP_SQUARES)); float sp = DPF(d, DP_SPACING), org = DPF(d, DP_RADIUS);
	float cx = (float(int(l) % n) + 0.5) * sp - org, cy = (float(int(l) / n) + 0.5) * sp - org;
	float r = EDA[0], s = EDA[1];
	float dist = sqrt((cx - pcs.pb) * (cx - pcs.pb) + (cy - pcs.pc) * (cy - pcs.pc));
	if (dist < r) CONC[c] -= CONC[c] * s * (1.0 - dist / r);
}
SQUARE_LOOP(f, WORLD[WD_SQUARES])
