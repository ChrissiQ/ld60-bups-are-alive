// After the scan of the bins' counts: each dish keeps its lists whole, bin by bin, up to its entry quota (ENTRIES_PER_CLOUD_MOST a cloud slot of its
// own quota), counted from its own first entry. The bins are in order and their ends only grow, so the first bin that does not fit and every bin
// after it are cut: a thread a dish finds that first bin by bisection (none: nothing more to do) and empties the rest, counting the entries dropped
// in DS_ENTRIES_CUT. A bin whose count is zeroed gets no entries in the scatter and reads as empty. Then the counts are scanned again (`pool_bn`), so
// a dish's entries start where the cut lists of the dishes before it end, and `pool_bin_room` cuts, the same way, the bins whose end passes the
// pool's physical entries (nothing is written out of bounds) and raises the overflow flag; it also records what the lists asked for (WD_ENTRIES_PEAK,
// WD_ENTRY_DENSITY) for the host to size the entry buffers by. Without an overflow a dish's lists are its own alone: neither the cut nor the room
// depends on another dish's clouds. With one, the flag stays (the host cannot do the iteration again: the clouds change in place).

// the first of the dish's nbins bins (from base) whose end passes `limit` (counted from `from`), nbins when none does
uint first_past(uint base, uint nbins, uint from, uint limit) {
	uint last = base + nbins - 1u;
	if (BINS[last] + BINC[last] - from <= limit) return nbins;
	uint lo = 0u, hi = nbins - 1u;
	while (lo < hi) {
		uint mid = (lo + hi) >> 1u;
		if (BINS[base + mid] + BINC[base + mid] - from > limit) hi = mid; else lo = mid + 1u;
	}
	return lo;
}
// empties the dish's bins from the first whose end passes `limit` (counted from `from`, or from its first entry when `own`); the entries dropped
uint cut_from(uint d, bool own, uint limit) {
	if (((DPU(d, DP_FLAGS) >> DPF_RUNNING) & 1u) == 0u) return 0u;
	uint base = DPU(d, DP_BIN_BASE), nbins = DPU(d, DP_BINS_ACROSS) * DPU(d, DP_BINS_ACROSS);
	if (nbins == 0u) return 0u;
	uint cut = first_past(base, nbins, own ? BINS[base] : 0u, limit);
	uint dropped = 0u;
	for (uint b = base + cut; b < base + nbins; b++) { dropped += BINC[b]; BINC[b] = 0u; }
	return dropped;
}
