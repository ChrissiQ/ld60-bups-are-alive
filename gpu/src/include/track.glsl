// The tracked bups' records of set `pcs.pb` among dish row `pcs.pa`'s bups (its segment as DSTATE has it when the kernel runs, so it may follow the
// steps in their list, and only that dish's bups are found). The set's TQ words: how many ids (up to TRACKED), then each id's low and high word. The
// bup with an id copies its first ANSWER_WORDS words into the set's TR (ANSWER_WORDS words an id, in TQ's order); the host fills TR's id words with
// 0xFFFFFFFF first, and they stay so where the id is not found. BEFORE, for the includer to define: what else to write for a bup found (texel k,
// answer t).

void f(uint k) {
	uint d = uint(pcs.pa), q = uint(pcs.pb) * TQ_WORDS, r = uint(pcs.pb) * TRACKED * ANSWER_WORDS;
	uint n = min(TQ[q], TRACKED);
	uint b = (DS(d, DS_START) + k) * RECORD_WORDS, lo = BUPS_U[b + R_ID_LO], hi = BUPS_U[b + R_ID_HI];
	for (uint t = 0u; t < n; t++) {
		if (TQ[q + 1u + 2u * t] == lo && TQ[q + 2u + 2u * t] == hi) {
			for (uint w = 0u; w < ANSWER_WORDS; w++) TR[r + t * ANSWER_WORDS + w] = BUPS_U[b + w];
			BEFORE
		}
	}
}
GRID_LOOP(f, DS(uint(pcs.pa), DS_COUNT))
