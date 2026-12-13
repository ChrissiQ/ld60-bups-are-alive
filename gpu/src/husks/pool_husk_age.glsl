// Every husk a step older, and the pieces that fall due in it counted (HDUE).
#pragma buffers P WORLD HUSK HDUE
layout(local_size_x = 64) in;
#include "include/pool.glsl"
#include "include/husk.glsl"

void f(uint k) {
	uint o = k * 8u;
	HDUE[k] = 0u;
	if (HUSK[o + 6u] < 0.5) return;
	float quarter = HUSK_SECONDS / 4.0;
	float age = HUSK[o + 3u] + P[P_DELTA];
	int n = int(HUSK[o + 4u]), was = n;
	while (n < int(HUSK_PIECES) && age >= (float(n) + 0.5) * quarter) n++;
	HUSK[o + 3u] = age; HUSK[o + 4u] = float(n);
	HDUE[k] = uint(n - was);
}
GRID_LOOP(f, WORLD[WD_HUSK_SLOTS])
