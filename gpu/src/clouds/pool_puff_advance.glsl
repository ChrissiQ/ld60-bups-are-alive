// A step of every cloud: it spreads (DP_CLOUD_SPREAD). One as wide as the grid resolves (DP_HANDOVER) goes onto the grid, shared among the squares in
// its reach by its own shape, and one that has been eaten up is gone.
#pragma buffers P WORLD DISHP PUFF INSIDE DPLO DPHI
layout(local_size_x = 64) in;
#include "include/pool.glsl"
#include "include/fixed.glsl"
#include "include/deposit.glsl"

void f(uint k) {
	uint o = k * 8u;
	if (PUFF[o + 5] < 0.5) return;
	uint d = floatBitsToUint(PUFF[o + 5]) - PUFF_ROW_BASE;
	float v = PUFF[o + 3] + DPF(d, DP_CLOUD_SPREAD);
	PUFF[o + 3] = v;
	float mass = PUFF[o + 2];
	if (mass <= 1e-9) { PUFF[o + 5] = 0.0; return; }
	if (sqrt(v) >= DPF(d, DP_HANDOVER)) {
		float x = PUFF[o], y = PUFF[o + 1];
		int n = int(DPU(d, DP_SQUARES)); float sp = DPF(d, DP_SPACING), org = DPF(d, DP_RADIUS); uint base = DPU(d, DP_FIELD_BASE); float reach = 4.0 * sqrt(v);
		int x0 = max(0, int(floor((x - reach + org) / sp - 0.5))), x1 = min(n - 1, int(ceil((x + reach + org) / sp - 0.5)));
		int y0 = max(0, int(floor((y - reach + org) / sp - 0.5))), y1 = min(n - 1, int(ceil((y + reach + org) / sp - 0.5)));
		float sum = 0.0;
		for (int cy = y0; cy <= y1; cy++) for (int cx = x0; cx <= x1; cx++) {
			if (INSIDE[base + uint(cy * n + cx)] == 0) continue;
			float dx = (float(cx) + 0.5) * sp - org - x, dy = (float(cy) + 0.5) * sp - org - y;
			sum += exp(-(dx * dx + dy * dy) / (2.0 * v));
		}
		if (sum <= 1e-12) deposit_xy_d(d, x, y, mass);
		else {
			for (int cy = y0; cy <= y1; cy++) for (int cx = x0; cx <= x1; cx++) {
				if (INSIDE[base + uint(cy * n + cx)] == 0) continue;
				float dx = (float(cx) + 0.5) * sp - org - x, dy = (float(cy) + 0.5) * sp - org - y;
				add_dep(base + uint(cy * n + cx), mass * exp(-(dx * dx + dy * dy) / (2.0 * v)) / sum);
			}
		}
		PUFF[o + 5] = 0.0;
	}
}
GRID_LOOP(f, WORLD[WD_CLOUD_SLOTS])
