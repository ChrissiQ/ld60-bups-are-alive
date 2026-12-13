// The tracked bups' records (`include/track.glsl`), with each bup's place in the picture before in its R_PX and R_PY: from PREVXY, slot `pcs.pc` of
// `pcs.pd` texels.
#pragma buffers DSTATE BUPS_U TQ TR PREVXY
layout(local_size_x = 64) in;
#define BEFORE if (k < uint(pcs.pd)) { uint v = (uint(pcs.pc) * uint(pcs.pd) + k) * PV_WORDS; TR[r + t * ANSWER_WORDS + R_PX] = PREVXY[v]; TR[r + t * ANSWER_WORDS + R_PY] = PREVXY[v + 1u]; }
#include "include/pool.glsl"
#include "include/track.glsl"
