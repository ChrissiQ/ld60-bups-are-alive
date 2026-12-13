// The exclusive prefix sum of the newborns (KID) into each one's rank (EXCK) (`include/scan_chunks.glsl`). First kernel: each group scans its chunk
// and keeps the chunk's sum.
#pragma buffers WORLD KID EXCK GSUM
layout(local_size_x = 256) in;
#define SRC KID
#define DST EXCK
#define SUMS GSUM
#define COUNT WORLD[WD_SLOTS]
#include "include/scan_chunks.glsl"
