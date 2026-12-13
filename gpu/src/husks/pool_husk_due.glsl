// The pieces the husks have still to let go that fall due soon, counted once an iteration, after its last step (the host sizes the next iteration's
// cloud slots by it, `SimCore.room_needed`): a husk's next piece falls due when its age reaches (pieces let go + 1/2) quarters of HUSK_SECONDS, which
// is `t` seconds ahead. It is counted in the first bucket b with t <= MAX_STEP x 2^b (a second of slack for the float's rounding), WORLD[WD_HUSK_DUE
// + b]; a husk that is behind (t <= 0: all its pieces fall due in the next step) puts all the pieces it has left in the first. The words are 0 before
// the kernel runs (the host sets them to 0 when it has read them).
#pragma buffers WORLD HUSK
layout(local_size_x = 64) in;
#include "include/pool.glsl"
#include "include/husk.glsl"

void f(uint k) {
	uint o = k * 8u;
	int n = int(HUSK[o + 4u]);
	if (HUSK[o + 6u] < 0.5 || n >= int(HUSK_PIECES)) return;
	float t = (float(n) + 0.5) * (HUSK_SECONDS / 4.0) - HUSK[o + 3u];
	if (t <= 0.0) { atomicAdd(WORLD[WD_HUSK_DUE], uint(int(HUSK_PIECES) - n)); return; }
	float edge = MAX_STEP;
	for (uint b = 0u; b < HUSK_DUE_BUCKETS; b++) {
		if (t <= edge + 1.0) { atomicAdd(WORLD[WD_HUSK_DUE + b], 1u); return; }
		edge *= 2.0;
	}
}
GRID_LOOP(f, WORLD[WD_HUSK_SLOTS])
