// A sample of the stats, in two passes of fixed order (so it is the same every run). This one: the sums of each block of BLK_SLOTS slots (a block is
// one dish's) into SPART at the block's place.
#pragma buffers BUPS SPART WORLD BLKDISH DSTATE
layout(local_size_x = BLK_SLOTS) in;
#include "include/pool.glsl"

const int SUMS = int(STATS_SUMS);
shared float sm[SUMS * 256];
void stats_block(uint blk, uint d) {
	uint l = gl_LocalInvocationID.x, i = (blk << BLK_SHIFT) + l;
	float v[SUMS];
	for (int k = 0; k < SUMS; k++) v[k] = 0.0;
	if (d != NO_DISH && i - DS(d, DS_START) < DS(d, DS_COUNT)) {
		uint b = i * RECORD_WORDS;
		float h = BUPS[b + R_HARM];
		v[0] = 1.0; v[1] = BUPS[b + R_SPEED]; v[2] = BUPS[b + R_SENSE]; v[3] = BUPS[b + R_METABOLISM]; v[4] = BUPS[b + R_SIZE];
		v[5] = h < 0.1 ? h * (1.0 - h * (0.5 - h * (0.16666667 - h * 0.041666668))) : 1.0 - exp(-h);  // (1 - exp(-h) without the loss of a small h's digits)
		v[6] = BUPS[b + R_MUTATIONS]; v[7] = BUPS[b + R_MUTATOR];
		v[8] = ((int(BUPS[b + R_REACH] + 0.5) >> 8) & 3) == 2 ? 1.0 : 0.0;  // (the bups with the acetate key)
		v[9] = BUPS[b + R_DIVISIONS];
		v[10] = BUPS[b + R_DONOR];  // (1 for a donor, 0 for the rest)
		v[11] = BUPS[b + R_MASS];
	}
	for (int k = 0; k < SUMS; k++) sm[k * 256 + int(l)] = v[k];
	barrier();
	for (uint half_ = 128u; half_ > 0u; half_ >>= 1u) {
		if (l < half_) for (int k = 0; k < SUMS; k++) sm[k * 256 + int(l)] += sm[k * 256 + int(l + half_)];
		barrier();
	}
	if (l == 0u) for (int k = 0; k < SUMS; k++) SPART[blk * STATS_SUMS + uint(k)] = sm[k * 256];
}
BLOCK_LOOP(stats_block)
