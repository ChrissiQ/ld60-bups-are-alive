// Each recipient's conjugation (`include/conj_apply.glsl`) by itself, for the checks; a step runs `pool_ac_conj_life`.
#pragma buffers P BUPS WORLD BLKDISH DSTATE DCNT DOFF DLIST DBIT
layout(local_size_x = 64) in;
#include "include/random.glsl"
#include "include/pool.glsl"
#include "include/conj.glsl"
#include "include/conj_apply.glsl"

BUP_LOOP(conj_apply)
