// density_resolve: the picture, one thread a pixel: the winner's colour and the coverage (straight alpha, as the canvas blends it).
#pragma buffers VP DEN
layout(local_size_x = 64) in;
layout(set = 0, binding = 2, rgba8) uniform restrict writeonly image2D DENTEX;
#include "include/pool.glsl"

void f(uint k) {
	uint w = VP[VW_DEN_W];
	uint o = k * DENSITY_WORDS;
	vec4 colour = vec4(0.0);
	if (DEN[o + 4u] != 0u) {  // (a pixel any bup touched: its L sum is nonzero)
		float l = float(DEN[o + 4u]) / float(DENSITY_ALPHA_SCALE);
		uint key = DEN[o + 5u];
		vec3 rgb = vec3(float((key >> 16u) & 255u), float((key >> 8u) & 255u), float(key & 255u)) / 255.0;
		colour = vec4(rgb, 1.0 - exp(-l));
	}
	imageStore(DENTEX, ivec2(int(k % w), int(k / w)), colour);
}
GRID_LOOP(f, VP[VW_DEN_W] * VP[VW_DEN_H])
