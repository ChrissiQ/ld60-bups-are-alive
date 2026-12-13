// The exclusive prefix sum of the husks kept in a cull (HAL) into their new slots (HKEEP) (`include/scan_chunks.glsl`). Third kernel: each group adds
// its chunk's offset.
#pragma buffers WORLD HKEEP HOFF
layout(local_size_x = 256) in;
#define DST HKEEP
#define OFFS HOFF
#define COUNT WORLD[WD_HUSK_SLOTS]
#include "include/scan_add.glsl"
