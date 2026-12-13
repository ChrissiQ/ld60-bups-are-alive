// A donor's part in the donors' index (`include/conj.glsl`): its bucket, its bucket's count and bit, and the dish's donors and largest half length.

void conj_count(uint i, uint d, uint l) {
	uint b = i * RECORD_WORDS;
	if (BUPS[b + R_DONOR] < 0.5) { CBKT[i] = NOT_DONOR; return; }
	atomicAdd(DS(d, DS_DONORS), 1u);
	atomicMax(DS(d, DS_DONOR_REACH), floatBitsToUint(0.5 * BUPS[b + R_MASS] * P[P_MASS_UM]));  // (a positive float's bits order as the float does)
	uint h = dbucket(d, int(floor(BUPS[b + R_X] / DSQUARE)), int(floor(BUPS[b + R_Y] / DSQUARE)), conj_mask());
	CBKT[i] = h;
	atomicAdd(DCNT[h], 1u);
	atomicOr(DBIT[h >> 5u], 1u << (h & 31u));
}
