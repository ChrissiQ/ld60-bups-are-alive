// The exclusive prefix sum of the kept bups (SURV; in a retarget, the moved ones) into each one's rank (EXCS) (`include/scan_chunks.glsl`). Second
// kernel: one group scans the chunks' sums.
#pragma buffers GSUM GOFF
layout(local_size_x = 256) in;
#define SUMS GSUM
#define OFFS GOFF
#include "include/scan_sums.glsl"
