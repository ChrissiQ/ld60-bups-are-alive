// The pool's top of the clouds after the compaction (see `pool_pmark`).
#pragma buffers WORLD PAL PEXC
layout(local_size_x = 64) in;

void main() {
	if (gl_GlobalInvocationID.x != 0u) return;  // (one thread: a dispatch of 1 runs a whole group of 64)
	uint n = WORLD[WD_CLOUD_SLOTS];
	WORLD[WD_CLOUD_SLOTS] = n > 0u ? PEXC[n - 1u] + PAL[n - 1u] : 0u;
}
