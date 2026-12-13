// The exclusive prefix sum of the donors in each bucket (DCNT) into the bucket's first place in DLIST (DOFF) (`include/scan_chunks.glsl`). First
// kernel: each group scans its chunk and keeps the chunk's sum.
#pragma buffers WORLD DCNT DOFF GSUM
layout(local_size_x = 256) in;
#define SRC DCNT
#define DST DOFF
#define SUMS GSUM
#define COUNT CONJ_BUCKETS
#include "include/conj_buckets.glsl"
#include "include/scan_chunks.glsl"
