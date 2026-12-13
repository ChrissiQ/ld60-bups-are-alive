// The exclusive prefix sum of the newborns (KID) into each one's rank (EXCK) (`include/scan_chunks.glsl`). Third kernel: each group adds its chunk's
// offset.
#pragma buffers WORLD EXCK GOFF
layout(local_size_x = 256) in;
#define DST EXCK
#define OFFS GOFF
#define COUNT WORLD[WD_SLOTS]
#include "include/scan_add.glsl"
