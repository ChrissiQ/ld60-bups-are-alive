// The cull: a husk that has let its last piece go (next = HUSK_PIECES), or never held one, leaves. Stable, so the husks keep their order.
#pragma buffers P WORLD HUSK HAL
layout(local_size_x = 64) in;
#include "include/pool.glsl"
#include "include/husk.glsl"

void f(uint k) {
	uint o = k * 8u;
	bool live = HUSK[o + 6u] > 0.5 && int(HUSK[o + 4u]) < int(HUSK_PIECES);
	HAL[k] = live ? 1u : 0u;
	if (!live) HUSK[o + 6u] = 0.0;
}
GRID_LOOP(f, WORLD[WD_HUSK_SLOTS])
