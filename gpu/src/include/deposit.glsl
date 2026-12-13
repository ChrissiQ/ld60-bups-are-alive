// What puts nutrient on the pool's grid from many threads at once (the clouds that have spread to a cell, the deaths' that find no slot).

#include "include/accepts.glsl"

void add_dep(uint cell, float amount) { ADD_FIXED20(DPLO, DPHI, cell, amount) }
void deposit_xy_d(uint d, float x, float y, float mass) {
	int n = int(DPU(d, DP_SQUARES)); float sp = DPF(d, DP_SPACING), org = DPF(d, DP_RADIUS); uint base = DPU(d, DP_FIELD_BASE);
	float fx = (x + org) / sp - 0.5, fy = (y + org) / sp - 0.5;
	int x0 = int(floor(fx)), y0 = int(floor(fy));
	float tx = fx - float(x0), ty = fy - float(y0);
	int squares[4]; float weights[4]; float kept = 0.0; int count = 0;
	for (int k = 0; k < 4; k++) {
		int cx = x0 + (k & 1), cy = y0 + (k >> 1);
		if (cx < 0 || cy < 0 || cx >= n || cy >= n || INSIDE[base + uint(cy * n + cx)] == 0) continue;
		float w = ((k & 1) != 0 ? tx : 1.0 - tx) * ((k >> 1) != 0 ? ty : 1.0 - ty);
		squares[count] = cy * n + cx; weights[count] = w; kept += w; count++;
	}
	if (count == 0) return;
	if (kept <= 1e-9) { add_dep(base + uint(squares[0]), mass); return; }
	for (int k = 0; k < count; k++) add_dep(base + uint(squares[k]), mass * weights[k] / kept);
}
