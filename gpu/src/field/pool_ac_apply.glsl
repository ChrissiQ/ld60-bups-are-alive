// Each bup's uptake of acetate (`include/ac_apply.glsl`) by itself, for the checks; a step runs `pool_ac_conj_life`.
#pragma buffers P WORLD BLKDISH DSTATE DISHP BUPS WANT2 SQUARE2 SCALE2
layout(local_size_x = 64) in;
#include "include/pool.glsl"
#include "include/ac_apply.glsl"

BUP_LOOP(ac_apply)
