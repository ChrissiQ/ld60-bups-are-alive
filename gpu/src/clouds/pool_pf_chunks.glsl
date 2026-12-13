// The exclusive prefix sum of the clouds kept in a compaction (PAL) into their new slots (PEXC) (`include/scan_chunks.glsl`). First kernel: each
// group scans its chunk and keeps the chunk's sum.
#pragma buffers WORLD PAL PEXC PSUM
layout(local_size_x = 256) in;
#define SRC PAL
#define DST PEXC
#define SUMS PSUM
#define COUNT WORLD[WD_CLOUD_SLOTS]
#include "include/scan_chunks.glsl"
