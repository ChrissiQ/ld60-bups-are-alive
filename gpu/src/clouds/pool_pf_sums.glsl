// The exclusive prefix sum of the clouds kept in a compaction (PAL) into their new slots (PEXC) (`include/scan_chunks.glsl`). Second kernel: one
// group scans the chunks' sums.
#pragma buffers PSUM POFF
layout(local_size_x = 256) in;
#define SUMS PSUM
#define OFFS POFF
#include "include/scan_sums.glsl"
