// How far `pool_bin_wide_x` and `pool_bin_wide_y` widen the marks of `pool_bin_mark`.

// the squares round a bup that are listed: the margin of dish d (pcs.pa the distance in µm; pcs.pb 0 or more: that many squares instead, 1e8 or more: every square)
int margin_of(uint d) {
	int nb = int(DPU(d, DP_BINS_ACROSS));
	if (pcs.pb >= 0.0) return min(nb - 1, int(min(pcs.pb, 1e6)));
	return min(nb - 1, int(ceil(pcs.pa / DPF(d, DP_BIN_SIZE))));
}
