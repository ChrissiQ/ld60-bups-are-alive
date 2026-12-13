// The exclusive prefix sum of the lists' entry counts (BINC) into each square's first entry (BINS) (`include/scan_chunks.glsl`). Second kernel: one
// group scans the chunks' sums.
#pragma buffers BSUM BOFF
layout(local_size_x = 256) in;
#define SUMS BSUM
#define OFFS BOFF
#include "include/scan_sums.glsl"
