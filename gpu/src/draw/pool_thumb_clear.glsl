// The thumbnails' density tiles: a count of the bups in each texel of each dish's tile, the most in any texel of the tile, then the tile's texels as
// white with the alpha the square root of the count over the most (so a sparse dish still shows). THUMBN is D_MAX x THUMB_TILE² counts; THUMBMAX one
// word a row.
#pragma buffers THUMBN THUMBMAX
layout(local_size_x = 64) in;
#include "include/pool.glsl"

void f(uint k) { THUMBN[k] = 0u; if (k < D_MAX) THUMBMAX[k] = 0u; }
GRID_LOOP(f, D_MAX * THUMB_TILE * THUMB_TILE)
