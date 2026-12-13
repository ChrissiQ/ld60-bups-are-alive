// The acetate a bup takes up: the share its square gives (SCALE2) of what it wants (WANT2), into its reserve.

void ac_apply(uint i, uint d, uint l) {
	float w = WANT2[i];
	if (w <= 0.0) return;
	uint b = i * RECORD_WORDS;
	float before = BUPS[b + R_ENERGY];
	BUPS[b + R_ENERGY] = min(BUPS[b + R_ENERGY] + w * SCALE2[SQUARE2[i]] * exp(-BUPS[b + R_HARM]) / sqrt(BUPS[b + R_METABOLISM]), P[P_RESERVE_PER_MASS] * BUPS[b + R_MASS]);
	float lost = w * SCALE2[SQUARE2[i]] - (BUPS[b + R_ENERGY] - before);
	LEDGER(d, LG_UPTAKE, lost)
	LEDGER(d, LG_MADE, -lost)
}
