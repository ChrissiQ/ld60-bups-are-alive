// The exclusive prefix sum of the husks kept in a cull (HAL) into their new slots (HKEEP) (`include/scan_chunks.glsl`). Second kernel: one group
// scans the chunks' sums.
#pragma buffers HSUM HOFF
layout(local_size_x = 256) in;
#define SUMS HSUM
#define OFFS HOFF
#include "include/scan_sums.glsl"
