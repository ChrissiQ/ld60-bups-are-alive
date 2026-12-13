// Conjugation: a donor (R_DONOR) gives a run of its genes to a bup that is not one and touches it (centres no farther apart than the two bodies' half
// lengths and P_CONTACT_UM). A recipient takes, of the donors of its dish that touch it and transfer to it this step (a draw keyed by the dish's step
// and the two bups' places in their dish), the one with the lowest place. That is a least value, the same in whatever order the donors are listed, so
// the donors' index need not be sorted within a bucket: it is a count of the donors in each bucket of (dish, 20 µm cell), a scan, and a scatter, with
// no overflow (CBKT keeps each donor's bucket between the count and the scatter; DLIST is the donors by bucket, bucket b's from DOFF[b] - DCNT[b] up
// to DOFF[b] after the scatter). DBIT has a bit for each bucket that holds a donor (a word a 32 buckets: 64 KB for 2M slots), which a recipient reads
// before the bucket's count, so the many recipients near no donor touch a small table that stays in the cache instead of DCNT.

const uint DMASK = 65535u;
const float DSQUARE = 20.0;
uint dhash(int cx, int cy) { return hash(uint(cx) * 73856093u ^ uint(cy) * 19349663u) & DMASK; }
float keyed01(uint a, uint b, uint c) { uint h = hash(hash(hash(a ^ 0x9E3779B9u) + b * 0x85EBCA6Bu) ^ (c * 0xC2B2AE35u)); return (float(h >> 8) + 0.5) / 16777216.0; }
#include "include/conj_buckets.glsl"

const uint NOT_DONOR = 0xFFFFFFFFu;
uint conj_mask() { return CONJ_BUCKETS - 1u; }
uint dbucket(uint d, int cx, int cy, uint mask) { return hash(uint(cx) * 73856093u ^ uint(cy) * 19349663u ^ d * 83492791u) & mask; }
