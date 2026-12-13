// The exclusive prefix sum of the kept bups (SURV; in a retarget, the moved ones) into each one's rank (EXCS) (`include/scan_chunks.glsl`). Third
// kernel: each group adds its chunk's offset.
#pragma buffers WORLD EXCS GOFF
layout(local_size_x = 256) in;
#define DST EXCS
#define OFFS GOFF
#define COUNT WORLD[WD_SLOTS]
#include "include/scan_add.glsl"
