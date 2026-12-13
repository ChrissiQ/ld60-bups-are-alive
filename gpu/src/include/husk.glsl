// The share of a husk's nutrient that its piece k holds: what an exponential decay lets go in each quarter of HUSK_SECONDS, the last of the
// HUSK_PIECES with all that would come after it.

float husk_share(int k) {
	float share = exp(-0.25 * float(k)) - exp(-0.25 * float(k + 1));
	return k == int(HUSK_PIECES) - 1 ? share + exp(-0.25 * float(HUSK_PIECES)) : share;
}
