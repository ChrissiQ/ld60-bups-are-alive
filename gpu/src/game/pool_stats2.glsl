// The second pass of a stats sample (see `pool_stats1`): one group for each running dish sums its blocks' partial sums in the order of its bups into
// the dish's row of STATS as sample `pcs.pb` (STATS_WORDS words each, STATS_DISH_WORDS a dish), taken after step `pcs.pc`. Only the blocks the dish's
// bups fill are summed, so a dish's sums are its own alone.
#pragma buffers SPART STATS DSTATE DISHP
layout(local_size_x = 256) in;
#include "include/pool.glsl"
#include "include/flag.glsl"

const int SUMS = int(STATS_SUMS);
shared float sm[SUMS * 256];
void stats_dish(uint d) {
	uint l = gl_LocalInvocationID.x, first = DS(d, DS_START) >> BLK_SHIFT, groups = (DS(d, DS_COUNT) + BLK_SLOTS - 1u) >> BLK_SHIFT;
	float v[SUMS];
	for (int k = 0; k < SUMS; k++) v[k] = 0.0;
	for (uint g = l; g < groups; g += 256u) for (int k = 0; k < SUMS; k++) v[k] += SPART[(first + g) * STATS_SUMS + uint(k)];
	for (int k = 0; k < SUMS; k++) sm[k * 256 + int(l)] = v[k];
	barrier();
	for (uint half_ = 128u; half_ > 0u; half_ >>= 1u) {
		if (l < half_) for (int k = 0; k < SUMS; k++) sm[k * 256 + int(l)] += sm[k * 256 + int(l + half_)];
		barrier();
	}
	if (l == 0u) {
		uint o = d * STATS_DISH_WORDS + uint(pcs.pb) * STATS_WORDS;
		STATS[o + ST_COUNT] = floatBitsToUint(float(DS(d, DS_COUNT)));  // (the count exactly, not summed)
		for (uint k = ST_SPEED; k <= ST_MUTATIONS; k++) STATS[o + k] = floatBitsToUint(sm[k * 256u]);  // (sums 1 to 6 are in the sample's order)
		STATS[o + ST_STEP] = floatBitsToUint(pcs.pc);
		STATS[o + ST_MUTATOR] = floatBitsToUint(sm[7 * 256]);  // (the mutator's sum)
		STATS[o + ST_DONORS] = uint(sm[10 * 256] + 0.5);  // (the donors' count: of the bups now, not of the last step)
		STATS[o + ST_KEY] = floatBitsToUint(sm[8 * 256]);  // (the key's count)
		STATS[o + ST_GENERATION] = floatBitsToUint(float(DS(d, DS_GENERATION)));  // (the dish's generation)
		STATS[o + ST_MASS] = floatBitsToUint(sm[11 * 256]);  // (the mass's sum, with which the host bounds the births of an iteration)
		for (uint k = ST_MASS + 1u; k < STATS_WORDS; k++) STATS[o + k] = 0u;
	}
}
void main() {
	for (uint d = gl_WorkGroupID.x; d < D_MAX; d += gl_NumWorkGroups.x) {
		if (FLAG(d, DPF_RUNNING)) stats_dish(d);
		barrier();
	}
}
