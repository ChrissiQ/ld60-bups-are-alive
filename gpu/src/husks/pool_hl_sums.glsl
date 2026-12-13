// The exclusive prefix sum of the husks' pieces due this step (HDUE) into their clouds' slots (HEXC) (`include/scan_chunks.glsl`). Second kernel: one
// group scans the chunks' sums.
#pragma buffers HSUM HOFF
layout(local_size_x = 256) in;
#define SUMS HSUM
#define OFFS HOFF
#include "include/scan_sums.glsl"
