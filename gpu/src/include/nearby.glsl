// A dish's neighbourhoods, for the trim at its limit (`include/life.glsl`): the dish's grid is cut into DP_NEARBY x DP_NEARBY equal blocks, and
// NEARBY holds, for the dish's neighbourhoods numbered row by row and packed at the dish's first field squares (the pair of words at the pool square
// `DP_FIELD_BASE` + the neighbourhood's number), the bups in the neighbourhood and their growth (NEARBY_UNIT to the unit). The bups add themselves
// after their swim, in a dish that will trim this step (`nearby_count`); `pool_squares` adds the growth up into DS_NEARBY_SUM (`nearby_sum`), which
// `pool_finalize` clears; the trim reads both (`nearby_local`) in a dish of more than one neighbourhood. `pool_snapshot` clears the words at the start of every step. A bup's block is found
// from its place clamped to the grid, as `square_at` does it, so a bup outside every square still has one.
#include "include/square_at.glsl"

// the pool square of the pair of words of the neighbourhood that holds a place of dish d
uint nearby_square(uint d, float x, float y) {
	uint base = DPU(d, DP_FIELD_BASE), n = DPU(d, DP_SQUARES), a = DPU(d, DP_NEARBY);
	uint at = square_at(d, x, y) - base;
	return base + (at / n * a / n) * a + (at % n) * a / n;
}
// a bup that swam from `mass_before` to `mass_after` adds itself to its neighbourhood: one bup, and its growth, which is its gain in mass as a share of the
// mass before it, over what the growth rate would give in the step (a share of its next division, whatever its size; a bup that shrank grew nothing)
void nearby_count(uint d, float x, float y, float mass_before, float mass_after) {
	if (DS(d, DS_COUNT) + DS(d, DS_GROWTH) <= DPU(d, DP_LIMIT)) return;  // (a dish that will not trim counts nothing)
	float growth = max(mass_after - mass_before, 0.0) / (max(mass_before, 1e-9) * P[P_GROWTH_RATE] * P[P_DELTA]);
	uint at = 2u * nearby_square(d, x, y);
	atomicAdd(NEARBY[at], 1u);
	atomicAdd(NEARBY[at + 1u], uint(growth * float(NEARBY_UNIT) + 0.5));
}
// field square c (the dish's square l) adds its neighbourhood's growth to the dish's sum, if it holds a neighbourhood's words
void nearby_sum(uint c, uint d, uint l) {
	uint a = DPU(d, DP_NEARBY);
	if (l >= a * a) return;
	uint growth = NEARBY[2u * c + 1u];
	if (growth != 0u) atomicAdd(DS(d, DS_NEARBY_SUM), growth);
}
// how much faster than the dish's average the growth per bup is where the bup at (x, y) is (the dish's sum is not 0)
float nearby_local(uint d, float x, float y) {
	uint at = 2u * nearby_square(d, x, y);
	float per_bup = float(NEARBY[at + 1u]) / float(max(NEARBY[at], 1u));  // (the neighbourhood holds the bup that asks)
	return per_bup * float(DS(d, DS_COUNT)) / float(DS(d, DS_NEARBY_SUM));
}
