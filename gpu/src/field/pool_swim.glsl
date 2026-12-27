// Each bup's swim (`include/swim.glsl`) by itself, for the checks; a step runs `pool_swim_demand`. It counts the bup into its neighbourhood after the
// swim, as that does (`include/nearby.glsl`).
#pragma buffers P WORLD BLKDISH DSTATE DISHP BUPS EFF4 TABLE ENTD BINS BINC BMARK PUFF NEARBY
layout(local_size_x = 64) in;
#include "include/random.glsl"
#include "include/pool.glsl"
#include "include/field_read.glsl"
#include "include/lookup.glsl"
#include "include/cloud_read.glsl"
#include "include/swim.glsl"
#include "include/nearby.glsl"

void swim_counted(uint i, uint d, uint l) {
	uint b = i * RECORD_WORDS;
	float mass0 = BUPS[b + R_MASS];
	swim(i, d, l);
	nearby_count(d, BUPS[b + R_X], BUPS[b + R_Y], mass0, BUPS[b + R_MASS]);
}
BUP_LOOP(swim_counted)
