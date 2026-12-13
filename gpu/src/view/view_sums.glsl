// The scan of the groups' visible bups (VCOUNT) into each group's first instance (VOFFS; `include/scan_sums.glsl`).
#pragma buffers VCOUNT VOFFS
layout(local_size_x = 256) in;
#define SUMS VCOUNT
#define OFFS VOFFS
#include "include/scan_sums.glsl"
