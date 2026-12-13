// Each bup counted in its texel of its dish's tile, and the most in any texel of the tile (see `pool_thumb_clear`).
#pragma buffers WORLD BLKDISH DSTATE DISHP BUPS THUMBN THUMBMAX
layout(local_size_x = 64) in;
#include "include/pool.glsl"

void f(uint i, uint d, uint l) {
	uint b = i * RECORD_WORDS;
	if (BUPS[b + R_PY] == -2.0) return;
	float r = DPF(d, DP_RADIUS), scale = float(THUMB_TILE) / (2.0 * r);
	uint tx = uint(clamp(int((BUPS[b + R_X] + r) * scale), 0, int(THUMB_TILE) - 1));
	uint ty = uint(clamp(int((BUPS[b + R_Y] + r) * scale), 0, int(THUMB_TILE) - 1));
	uint n = atomicAdd(THUMBN[(d * THUMB_TILE + ty) * THUMB_TILE + tx], 1u) + 1u;
	atomicMax(THUMBMAX[d], n);
}
BUP_LOOP(f)
