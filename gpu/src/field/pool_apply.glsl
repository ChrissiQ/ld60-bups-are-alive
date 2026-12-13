// Each bup's uptake (`include/apply.glsl`) by itself, for the checks; a step runs `pool_apply_count`.
#pragma buffers P WORLD BLKDISH DSTATE DISHP BUPS EFF4 WANT WANTC SQUAREOF SCALE ENTD BINS BINC BMARK PUFF PSCALE OWNER CONC CONC2B WANT2 SQUARE2 AWLO AWHI ADLO ADHI
layout(local_size_x = 64) in;
#include "include/pool.glsl"
#include "include/fixed.glsl"
#include "include/field_read.glsl"
#include "include/cloud_read.glsl"
#include "include/apply.glsl"

BUP_LOOP(apply_bup)
