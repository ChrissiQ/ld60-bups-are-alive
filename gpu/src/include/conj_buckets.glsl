// The buckets of the donors' index for WORLD[WD_SLOTS] slots (the host's twin: `GpuKernelsLife.conj_buckets`).

#define CONJ_BUCKETS (max(CONJ_MIN_BUCKETS, (2u << uint(findMSB(max(WORLD[WD_SLOTS], 2u) - 1u))) >> 2u))
