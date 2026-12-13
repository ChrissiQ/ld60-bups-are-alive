// The exclusive prefix sum of the donors in each bucket (DCNT) into the bucket's first place in DLIST (DOFF) (`include/scan_chunks.glsl`). Third
// kernel: each group adds its chunk's offset.
#pragma buffers WORLD DOFF GOFF
layout(local_size_x = 256) in;
#define DST DOFF
#define OFFS GOFF
#define COUNT CONJ_BUCKETS
#include "include/conj_buckets.glsl"
#include "include/scan_add.glsl"
