// The exclusive prefix sum of the kept bups (SURV; in a retarget, the moved ones) into each one's rank (EXCS) (`include/scan_chunks.glsl`). First
// kernel: each group scans its chunk and keeps the chunk's sum.
#pragma buffers WORLD SURV EXCS GSUM
layout(local_size_x = 256) in;
#define SRC SURV
#define DST EXCS
#define SUMS GSUM
#define COUNT WORLD[WD_SLOTS]
#include "include/scan_chunks.glsl"
