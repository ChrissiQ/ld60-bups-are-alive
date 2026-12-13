// The donors' index empty (`include/conj.glsl`), before a step's donors are counted.
#pragma buffers WORLD DSTATE DCNT DBIT
layout(local_size_x = 64) in;
#include "include/pool.glsl"
#include "include/conj_buckets.glsl"

void conj_clear(uint k) {
	if (k < CONJ_BUCKETS) DCNT[k] = 0u;
	if (k < CONJ_BUCKETS / 32u) DBIT[k] = 0u;
	if (k < D_MAX) { DS(k, DS_DONORS) = 0u; DS(k, DS_DONOR_REACH) = 0u; }
}
GRID_LOOP(conj_clear, max(CONJ_BUCKETS, D_MAX))
