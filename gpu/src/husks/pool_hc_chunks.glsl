// The exclusive prefix sum of the husks kept in a cull (HAL) into their new slots (HKEEP) (`include/scan_chunks.glsl`). First kernel: each group
// scans its chunk and keeps the chunk's sum.
#pragma buffers WORLD HAL HKEEP HSUM
layout(local_size_x = 256) in;
#define SRC HAL
#define DST HKEEP
#define SUMS HSUM
#define COUNT WORLD[WD_HUSK_SLOTS]
#include "include/scan_chunks.glsl"
