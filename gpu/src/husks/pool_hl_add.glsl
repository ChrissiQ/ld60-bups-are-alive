// The exclusive prefix sum of the husks' pieces due this step (HDUE) into their clouds' slots (HEXC) (`include/scan_chunks.glsl`). Third kernel: each
// group adds its chunk's offset.
#pragma buffers WORLD HEXC HOFF
layout(local_size_x = 256) in;
#define DST HEXC
#define OFFS HOFF
#define COUNT WORLD[WD_HUSK_SLOTS]
#include "include/scan_add.glsl"
