// Diffusion: one kernel per direction of the ping-pong, dispatched for pass p = pcs.pa over the first pcs.pb squares of the pool, which the host
// orders by iteration count (most first) so that the squares that still need pass p are a prefix (the end of a block of 256-aligned squares, which a
// float holds exactly up to 2^32). A dish whose own (even) count is done returns at once: its field is already in CONC where its lone run would leave
// it. The acetate's passes are skipped for a dish without acetate (its field is all zeros, which diffuse to zeros exactly). For the includer to
// define: SRC and DST, the field read and written, and ACETATE_SKIP, the return of a dish without acetate or nothing.

void f(uint c, uint d, uint l) {
	if (uint(pcs.pa) >= DPU(d, DP_ITERATIONS)) return;
	ACETATE_SKIP
	if (INSIDE[c] == 0) { DST[c] = SRC[c]; return; }
	int n = int(DPU(d, DP_SQUARES));
	int x = int(l) % n, y = int(l) / n;
	float v = SRC[c], acc = 0.0, k = DPF(d, DP_K);
	if (x > 0 && INSIDE[c - 1u] != 0) acc += SRC[c - 1u] - v;
	if (x < n - 1 && INSIDE[c + 1u] != 0) acc += SRC[c + 1u] - v;
	if (y > 0 && INSIDE[c - uint(n)] != 0) acc += SRC[c - uint(n)] - v;
	if (y < n - 1 && INSIDE[c + uint(n)] != 0) acc += SRC[c + uint(n)] - v;
	DST[c] = v + k * acc;
}
SQUARE_LOOP(f, uint(pcs.pb))
