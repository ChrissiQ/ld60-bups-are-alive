// Each bup's demand (`include/demand.glsl`) by itself, for the checks; a step runs `pool_swim_demand`.
#pragma buffers P WORLD BLKDISH DSTATE DISHP BUPS EFF EFF4 OWNER CONC WANT WANTC SQUAREOF DLO DHI RLO RHI ALO AHI ENTD BINS BINC BMARK PUFF PDLO PDHI
layout(local_size_x = 64) in;
#include "include/pool.glsl"
#include "include/fixed.glsl"
#include "include/field_read.glsl"
#include "include/field_read_own.glsl"
#include "include/cloud_read.glsl"
#include "include/demand.glsl"

BUP_LOOP(demand)
