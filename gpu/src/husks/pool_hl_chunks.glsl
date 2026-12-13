// The exclusive prefix sum of the husks' pieces due this step (HDUE) into their clouds' slots (HEXC) (`include/scan_chunks.glsl`). First kernel: each
// group scans its chunk and keeps the chunk's sum.
#pragma buffers WORLD HDUE HEXC HSUM
layout(local_size_x = 256) in;
#define SRC HDUE
#define DST HEXC
#define SUMS HSUM
#define COUNT WORLD[WD_HUSK_SLOTS]
#include "include/scan_chunks.glsl"
