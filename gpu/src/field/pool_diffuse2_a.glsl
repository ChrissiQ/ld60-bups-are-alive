// A pass of the acetate's diffusion, CONC2 to CONC2B (`include/diffuse.glsl`).
#pragma buffers SQUAREDISH DISHP INSIDE CONC2 CONC2B
layout(local_size_x = 64) in;
#define SRC CONC2
#define DST CONC2B
#define ACETATE_SKIP if (((DPU(d, DP_FLAGS) >> DPF_ACETATE) & 1u) == 0u) return;
#include "include/pool.glsl"
#include "include/diffuse.glsl"
