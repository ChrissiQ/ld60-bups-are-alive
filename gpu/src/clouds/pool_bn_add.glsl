// The exclusive prefix sum of the lists' entry counts (BINC) into each square's first entry (BINS) (`include/scan_chunks.glsl`). Third kernel: each
// group adds its chunk's offset.
#pragma buffers WORLD BINS BOFF
layout(local_size_x = 256) in;
#define DST BINS
#define OFFS BOFF
#define COUNT WORLD[WD_BINS]
#include "include/scan_add.glsl"
