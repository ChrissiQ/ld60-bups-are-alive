// A pass of the nutrient's diffusion, CONC to EFF (`include/diffuse.glsl`).
#pragma buffers SQUAREDISH DISHP INSIDE CONC EFF
layout(local_size_x = 64) in;
#define SRC CONC
#define DST EFF
#define ACETATE_SKIP
#include "include/pool.glsl"
#include "include/diffuse.glsl"
