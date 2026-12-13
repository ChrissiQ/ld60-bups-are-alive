// A recipient looks for donors in the cells round it, as far as a donor can be and still touch it (its own half length, the dish's largest donor's
// and P_CONTACT_UM), takes the one `include/conj.glsl` says, and copies a run of its genes: the first, each next with the chance P_CONJ_CONTINUE.
// Only a recipient changes, and only itself, so there are no races.

void conj_apply(uint i, uint d, uint l) {
	if (DS(d, DS_DONORS) == 0u) return;
	uint b = i * RECORD_WORDS;
	if (BUPS[b + R_DONOR] > 0.5) return;
	float x = BUPS[b + R_X], y = BUPS[b + R_Y];
	float rr = 0.5 * BUPS[b + R_MASS] * P[P_MASS_UM];
	float reach = uintBitsToFloat(DS(d, DS_DONOR_REACH)) + rr + P[P_CONTACT_UM];  // (the farthest a donor's centre can be and touch it)
	int x0 = int(floor((x - reach) / DSQUARE)), x1 = int(floor((x + reach) / DSQUARE)), y0 = int(floor((y - reach) / DSQUARE)), y1 = int(floor((y + reach) / DSQUARE));
	uint start = DS(d, DS_START), key = DISH_KEY(d), mask = conj_mask(), best = NOT_DONOR;
	for (int gx = x0; gx <= x1; gx++) for (int gy = y0; gy <= y1; gy++) {
		uint h = dbucket(d, gx, gy, mask);
		if ((DBIT[h >> 5u] & (1u << (h & 31u))) == 0u) continue;
		uint n = DCNT[h];
		if (n == 0u) continue;
		uint end = DOFF[h];
		for (uint k = end - n; k < end; k++) {
			uint j = DLIST[k];
			if (BLKDISH[j >> BLK_SHIFT] != d) continue;  // (another dish's donor in the same bucket)
			uint lj = j - start;
			if (lj >= best) continue;
			uint db = j * RECORD_WORDS;
			float dx = BUPS[db + R_X] - x, dy = BUPS[db + R_Y] - y;
			float range = 0.5 * BUPS[db + R_MASS] * P[P_MASS_UM] + rr + P[P_CONTACT_UM];
			if (dx * dx + dy * dy > range * range) continue;
			if (keyed01(key, l, lj) < P[P_CONJ_CHANCE]) best = lj;
		}
	}
	if (best == NOT_DONOR) return;
	int run = 1;
	for (int k = 0; k < 3; k++) {
		if (keyed01(key ^ 0x5bd1e995u, l * 4u + uint(k), best) < P[P_CONJ_CONTINUE]) run++; else break;
	}
	uint db = (start + best) * RECORD_WORDS;
	for (int g = 0; g < run; g++) BUPS[b + R_SPEED + uint(g)] = BUPS[db + R_SPEED + uint(g)];
	int mask_ = (1 << (2 * run)) - 1;  // (the raised ceilings of the genes that moved go with them)
	BUPS[b + R_REACH] = float((int(BUPS[b + R_REACH] + 0.5) & ~mask_) | (int(BUPS[db + R_REACH] + 0.5) & mask_));
}
