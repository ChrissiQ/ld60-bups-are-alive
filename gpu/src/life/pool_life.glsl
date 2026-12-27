// Each bup's division, death and mutation (`include/life.glsl`) by itself, for the checks; a step runs `pool_ac_conj_life` and `pool_donor_life`.
#pragma buffers P BUPS CHILD SURV KID WORLD BLKDISH DSTATE DISHP NEARBY
layout(local_size_x = 64) in;
#include "include/random.glsl"
#include "include/pool.glsl"
#include "include/flag.glsl"
#include "include/life.glsl"

SLOT_LOOP(life_slot)
