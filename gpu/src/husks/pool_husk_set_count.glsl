// The pool's top of the husks after the cull (see `pool_husk_mark`).
#pragma buffers WORLD HAL HKEEP
layout(local_size_x = 64) in;

void main() {
	if (gl_GlobalInvocationID.x != 0u) return;
	uint n = WORLD[WD_HUSK_SLOTS];
	WORLD[WD_HUSK_SLOTS] = n > 0u ? HKEEP[n - 1u] + HAL[n - 1u] : 0u;
}
