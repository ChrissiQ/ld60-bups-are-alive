// A pass of the acetate's diffusion, CONC2B to CONC2 (`include/diffuse.glsl`).
#pragma buffers SQUAREDISH DISHP INSIDE CONC2B CONC2
layout(local_size_x = 64) in;
#define SRC CONC2B
#define DST CONC2
#define ACETATE_SKIP if (((DPU(d, DP_FLAGS) >> DPF_ACETATE) & 1u) == 0u) return;
#include "include/pool.glsl"
#include "include/diffuse.glsl"
