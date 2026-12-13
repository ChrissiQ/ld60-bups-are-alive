// Each cloud's reach (its words 6 and 7: reach² and sigma), and the entries of each listed square it covers counted (BINC; see `pool_bin_mark`).
// WD_ENTRIES_FULL counts them as if every square were listed.
#pragma buffers P WORLD DISHP PUFF BINC BMARK
layout(local_size_x = 64) in;
#include "include/pool.glsl"

void f(uint k) {
	uint o = k * 8u;
	if (PUFF[o + 5] < 0.5) return;
	uint d = floatBitsToUint(PUFF[o + 5]) - PUFF_ROW_BASE;
	float mass = PUFF[o + 2], v = PUFF[o + 3], x = PUFF[o], y = PUFF[o + 1];
	float peak = mass / (6.2831853 * v);
	float cut = max(P[P_CLOUD_CUT] * PUFF[o + 4] * P[P_DETECTION_FLOOR], 1e-30);
	float reach = peak > cut ? sqrt(2.0 * v * log(peak / cut)) : 0.0;
	PUFF[o + 6] = reach * reach; PUFF[o + 7] = sqrt(v);
	if (PUFF[o + 6] <= 0.0) return;
	reach = sqrt(PUFF[o + 6]);
	int nb = int(DPU(d, DP_BINS_ACROSS)); float bs = DPF(d, DP_BIN_SIZE), org = DPF(d, DP_RADIUS); uint base = DPU(d, DP_BIN_BASE);
	int lx = clamp(int((x - reach + org) / bs), 0, nb - 1), hx = clamp(int((x + reach + org) / bs), 0, nb - 1);
	int ly = clamp(int((y - reach + org) / bs), 0, nb - 1), hy = clamp(int((y + reach + org) / bs), 0, nb - 1);
	atomicAdd(WORLD[WD_ENTRIES_FULL], uint((hx - lx + 1) * (hy - ly + 1)));
	for (int by = ly; by <= hy; by++) for (int bx = lx; bx <= hx; bx++) {
		uint b = base + uint(by * nb + bx);
		if (BMARK[b] != 0u) atomicAdd(BINC[b], 1u);
	}
}
GRID_LOOP(f, WORLD[WD_CLOUD_SLOTS])
