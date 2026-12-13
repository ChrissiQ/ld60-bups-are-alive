// The steering picture of dish row `pcs.pa`: VQ holds the swimmer's speed, its sense range, max_alpha and the steering window.
#pragma buffers P TABLE DISHP OWNER INSIDE VIEW VQ STEERPIX
layout(local_size_x = 64) in;
#include "include/pool.glsl"
#include "include/lookup.glsl"
#include "include/steering.glsl"

float view_square(uint base, uint n, int ix, int iy) {
	int o = OWNER[base + uint(iy) * n + uint(ix)];
	return o < 0 ? 0.0 : VIEW[uint(o)];
}
void f(uint l) {
	uint d = uint(pcs.pa), n = DPU(d, DP_SQUARES), base = DPU(d, DP_FIELD_BASE);
	uint px = 0u;
	if (INSIDE[base + l] != 0) {
		int ni = int(n), x = int(l % n), y = int(l / n);
		int xm = max(x - 1, 0), xp = min(x + 1, ni - 1), ym = max(y - 1, 0), yp = min(y + 1, ni - 1);
		float sp = DPF(d, DP_SPACING);
		float gx = (view_square(base, n, xp, y) - view_square(base, n, xm, y)) / (float(xp - xm) * sp);
		float gy = (view_square(base, n, x, yp) - view_square(base, n, x, ym)) / (float(yp - ym) * sp);
		float reliable = 2.0 * steering_chance_d(d, VQ[0], VQ[1], VIEW[base + l], sqrt(gx * gx + gy * gy), VQ[3]) - 1.0;
		px = 90u | (190u << 8) | (255u << 16) | (uint(clamp(reliable * VQ[2], 0.0, 255.0)) << 24);
	}
	STEERPIX[l] = px;
}
GRID_LOOP(f, DPU(uint(pcs.pa), DP_SQUARES) * DPU(uint(pcs.pa), DP_SQUARES))
