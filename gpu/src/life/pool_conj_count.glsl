// The donors counted into their index (`include/conj.glsl`) by itself, for the checks; a step runs `pool_apply_count`.
#pragma buffers P BUPS WORLD BLKDISH DSTATE CBKT DCNT DBIT
layout(local_size_x = 64) in;
#include "include/random.glsl"
#include "include/pool.glsl"
#include "include/conj.glsl"
#include "include/conj_count.glsl"

BUP_LOOP(conj_count)
