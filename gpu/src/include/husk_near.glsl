// `pool_husk_near`, `pool_husk_near2`, `pool_husk_near3`: for each of `pcs.pb` places of set `pcs.pc` (HNQ: x, y, reach; a set is HUSK_QUERIES
// places), the nearest live husk of dish row `pcs.pa` within reach (of those as near, the last in the pool's order), in three passes: the least
// squared distance, the highest slot at it, then that husk's x, y, energy, age and pieces into its answer (HNR, HN_WORDS a place; the host sets each
// to none first).

uint place_of(uint q) { return uint(pcs.pc) * HUSK_QUERIES + q; }
bool husk_of(uint k, out uint o) {
	o = k * 8u;
	return HUSK[o + 6u] >= 0.5 && int(HUSK[o + 4u]) < int(HUSK_PIECES) && floatBitsToUint(HUSK[o + 5u]) - PUFF_ROW_BASE == uint(pcs.pa);
}
bool within(uint o, uint q, out uint bits) {
	uint p = place_of(q);
	float dx = HUSK[o] - HNQ[p * 4u], dy = HUSK[o + 1u] - HNQ[p * 4u + 1u], r = HNQ[p * 4u + 2u];
	float d2 = dx * dx + dy * dy;
	bits = floatBitsToUint(d2);
	return d2 <= r * r;
}
