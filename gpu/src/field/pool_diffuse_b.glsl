// A pass of the nutrient's diffusion, EFF to CONC (`include/diffuse.glsl`).
#pragma buffers SQUAREDISH DISHP INSIDE EFF CONC
layout(local_size_x = 64) in;
#define SRC EFF
#define DST CONC
#define ACETATE_SKIP
#include "include/pool.glsl"
#include "include/diffuse.glsl"
