// Each bup's swim (`include/swim.glsl`) by itself, for the checks; a step runs `pool_swim_demand`.
#pragma buffers P WORLD BLKDISH DSTATE DISHP BUPS EFF4 TABLE ENTD BINS BINC BMARK PUFF
layout(local_size_x = 64) in;
#include "include/random.glsl"
#include "include/pool.glsl"
#include "include/field_read.glsl"
#include "include/lookup.glsl"
#include "include/cloud_read.glsl"
#include "include/swim.glsl"

BUP_LOOP(swim)
