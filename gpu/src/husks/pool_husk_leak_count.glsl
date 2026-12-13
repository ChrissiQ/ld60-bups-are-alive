// The pool's top of the clouds after the husks' pieces (`pool_husk_leak`).
#pragma buffers WORLD HDUE HEXC
layout(local_size_x = 64) in;

void main() {
	if (gl_GlobalInvocationID.x != 0u) return;  // (one thread: a dispatch of 1 runs a whole group of 64)
	uint n = WORLD[WD_HUSK_SLOTS];
	if (n > 0u) WORLD[WD_CLOUD_SLOTS] = min(WORLD[WD_CLOUD_SLOTS] + HEXC[n - 1u] + HDUE[n - 1u], WORLD[WD_PUFF_CAPACITY]);  // (a piece past the slots went onto the grid)
}
