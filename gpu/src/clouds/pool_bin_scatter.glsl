// Each cloud into the lists of the listed squares it covers (ENT), in the order the threads run; `pool_bin_sort` puts them in order.
#pragma buffers WORLD DISHP PUFF BINS BINC BCUR ENT BMARK
layout(local_size_x = 64) in;
#include "include/pool.glsl"

void f(uint k) {
	uint o = k * 8u;
	if (PUFF[o + 5] < 0.5 || PUFF[o + 6] <= 0.0) return;
	uint d = floatBitsToUint(PUFF[o + 5]) - PUFF_ROW_BASE;
	float x = PUFF[o], y = PUFF[o + 1], reach = sqrt(PUFF[o + 6]);
	int nb = int(DPU(d, DP_BINS_ACROSS)); float bs = DPF(d, DP_BIN_SIZE), org = DPF(d, DP_RADIUS); uint base = DPU(d, DP_BIN_BASE);
	int lx = clamp(int((x - reach + org) / bs), 0, nb - 1), hx = clamp(int((x + reach + org) / bs), 0, nb - 1);
	int ly = clamp(int((y - reach + org) / bs), 0, nb - 1), hy = clamp(int((y + reach + org) / bs), 0, nb - 1);
	for (int by = ly; by <= hy; by++) for (int bx = lx; bx <= hx; bx++) {
		uint b = base + uint(by * nb + bx);
		if (BMARK[b] == 0u) continue;
		uint pos = atomicAdd(BCUR[b], 1u);
		if (pos < BINS[b] + BINC[b]) ENT[pos] = k;  // (a cut bin has a count of 0: no entry)
	}
}
GRID_LOOP(f, WORLD[WD_CLOUD_SLOTS])
