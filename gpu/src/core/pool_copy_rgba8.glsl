// A picture's texels (PIX, four bytes each) into its texture. `pcs.pa` is the texture's width, `pcs.pb` the texels written.
#pragma buffers PIX
layout(local_size_x = 64) in;
layout(set = 0, binding = 1, rgba8) uniform restrict writeonly image2D PIC;
#include "include/pool.glsl"

void f(uint k) {
	uint w = uint(pcs.pa), px = PIX[k];
	imageStore(PIC, ivec2(int(k % w), int(k / w)), vec4(float(px & 255u), float((px >> 8) & 255u), float((px >> 16) & 255u), float(px >> 24)) / 255.0);
}
GRID_LOOP(f, uint(pcs.pb))
