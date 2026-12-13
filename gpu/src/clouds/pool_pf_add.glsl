// The exclusive prefix sum of the clouds kept in a compaction (PAL) into their new slots (PEXC) (`include/scan_chunks.glsl`). Third kernel: each
// group adds its chunk's offset.
#pragma buffers WORLD PEXC POFF
layout(local_size_x = 256) in;
#define DST PEXC
#define OFFS POFF
#define COUNT WORLD[WD_CLOUD_SLOTS]
#include "include/scan_add.glsl"
