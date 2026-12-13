// The clouds at a point of a dish, from the lists of the squares (made as `pool_bin_mark` says). Macros for the includer: MASS_BEFORE_COMMIT, for a
// kernel that reads the clouds after the step's commit (the probes), gives an unlisted square's clouds the mass a listed square's entries hold, and
// needs `include/fixed.glsl` before this; LISTED_ALL, for a step whose squares are all listed, leaves the read of an unlisted square out.

// the list of entries (a range of ENTD) of the square of dish d that holds a point; false when the square is not listed (no bup is near
// it, see `pool_bin_mark`): the candidates are then the cloud slots 0 to e1, in index order, which `slot_entry` reads one by one
bool bin_list(uint d, float x, float y, out uint e0, out uint e1) {
	int nb = int(DPU(d, DP_BINS_ACROSS)); float bs = DPF(d, DP_BIN_SIZE), org = DPF(d, DP_RADIUS);
	if (nb == 0) { e0 = 0u; e1 = 0u; return true; }  // (a dish with no squares has no clouds)
	int bx = clamp(int((x + org) / bs), 0, nb - 1), by = clamp(int((y + org) / bs), 0, nb - 1);
	uint b = DPU(d, DP_BIN_BASE) + uint(by * nb + bx);
#ifndef LISTED_ALL
	if (BMARK[b] == 0u) { e0 = 0u; e1 = WORLD[WD_CLOUD_SLOTS]; return false; }
#endif
	e0 = BINS[b]; e1 = e0 + BINC[b];
	return true;
}
// the cloud slot e as an entry of dish d would hold it (x, y, mass, variance | reach^2, sigma, cloud index, 0), for the read of an unlisted
// square; false when the slot is no cloud of dish d with a reach
bool slot_entry(uint e, uint d, out vec4 r0, out vec4 r1) {
	uint o = e * 8u;
	r0 = vec4(0.0); r1 = vec4(0.0);
	if (PUFF[o + 5] < 0.5 || floatBitsToUint(PUFF[o + 5]) - PUFF_ROW_BASE != d || !(PUFF[o + 6] > 0.0)) return false;
	float m = PUFF[o + 2];
#ifdef MASS_BEFORE_COMMIT
	// a read after the step's commit: the entry holds the mass the cloud had when the lists were built, so what the commit took is put back
	float dm = FIX20(PDHI[e], PDLO[e]);
	if (dm > 0.0) m += dm * PSCALE[e];
#endif
	r0 = vec4(PUFF[o], PUFF[o + 1], m, PUFF[o + 3]); r1 = vec4(PUFF[o + 6], PUFF[o + 7], float(e), 0.0);
	return true;
}
// the clouds' concentration and gradient where a bup of dish d is, and the smallest sigma among the clouds that reach it: the entries of its
// square when that is listed, else the cloud slots in index order (kept out of the listed loop, which is the hot one)
#define CLOUD_BODY \
	float dx = x - r0.x, dy = y - r0.y, r2 = fma(dy, dy, dx * dx); \
	if (r2 <= r1.x) { \
		float v = r0.w; \
		float ci = r0.z / (6.2831853 * v) * exp(-r2 * 0.5 / v); \
		c += ci; gx -= ci * dx / v; gy -= ci * dy / v; \
		sigma = min(sigma, r1.y); \
	}
void puffs_unlisted(uint d, float x, float y, inout float c, inout float gx, inout float gy, inout float sigma) {
	uint e1 = WORLD[WD_CLOUD_SLOTS];
	for (uint e = 0u; e < e1; e++) {
		vec4 r0, r1;
		if (!slot_entry(e, d, r0, r1)) continue;
		CLOUD_BODY
	}
}
void puffs_at_d(uint d, float x, float y, out float c, out float gx, out float gy, out float sigma) {
	c = 0.0; gx = 0.0; gy = 0.0; sigma = 1e18;
	uint e0, e1; bool listed = bin_list(d, x, y, e0, e1);
	if (!listed) { puffs_unlisted(d, x, y, c, gx, gy, sigma); return; }
	for (uint e = e0; e < e1; e++) {
		vec4 r0 = ENTD[e * 2u], r1 = ENTD[e * 2u + 1u];  // x, y, mass, variance | reach^2, sigma, cloud index, 0
		CLOUD_BODY
	}
}
#undef CLOUD_BODY
