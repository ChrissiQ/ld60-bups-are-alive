// The tiles' counts as texels of the atlas (see `pool_thumb_clear`).
#pragma buffers THUMBN THUMBMAX THUMBS
layout(local_size_x = 64) in;
#include "include/pool.glsl"

void f(uint k) {
	uint d = k / (THUMB_TILE * THUMB_TILE), t = k % (THUMB_TILE * THUMB_TILE), tx = t % THUMB_TILE, ty = t / THUMB_TILE;
	uint most = THUMBMAX[d], n = THUMBN[k];
	uint alpha = most == 0u ? 0u : uint(clamp(sqrt(float(n) / float(most)) * 255.0 + 0.5, 0.0, 255.0));
	uint across = THUMB_ATLAS / THUMB_TILE;
	THUMBS[((d / across) * THUMB_TILE + ty) * THUMB_ATLAS + (d % across) * THUMB_TILE + tx] = alpha == 0u ? 0u : (255u | (255u << 8) | (255u << 16) | (alpha << 24));
}
GRID_LOOP(f, D_MAX * THUMB_TILE * THUMB_TILE)
