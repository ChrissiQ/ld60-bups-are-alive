// The clouds' concentration and gradient, and the least sigma of those that reach it, at each of the `pcs.pa` points in PQ (x, y) of dish row
// `pcs.pb`, into PR.
#pragma buffers WORLD DISHP ENTD BINS BINC BMARK PUFF PDLO PDHI PSCALE PQ PR
layout(local_size_x = 64) in;
#define MASS_BEFORE_COMMIT
#include "include/pool.glsl"
#include "include/fixed.glsl"
#include "include/cloud_read.glsl"

void f(uint i) {
	float c, gx, gy, sg;
	puffs_at_d(uint(pcs.pb), PQ[i * 2u], PQ[i * 2u + 1u], c, gx, gy, sg);
	PR[i * 4u] = c; PR[i * 4u + 1u] = gx; PR[i * 4u + 2u] = gy; PR[i * 4u + 3u] = sg;
}
GRID_LOOP(f, uint(pcs.pa))
