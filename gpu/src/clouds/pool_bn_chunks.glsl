// The exclusive prefix sum of the lists' entry counts (BINC) into each square's first entry (BINS) (`include/scan_chunks.glsl`). First kernel: each
// group scans its chunk and keeps the chunk's sum.
#pragma buffers WORLD BINC BINS BSUM
layout(local_size_x = 256) in;
#define SRC BINC
#define DST BINS
#define SUMS BSUM
#define COUNT WORLD[WD_BINS]
#include "include/scan_chunks.glsl"
