// After the deaths' clouds and husks: the dishes' counters take them in, and the pool's tops (never past the physical slots: a death whose slot lay
// past them raised the overflow flag and went onto the grid).
#pragma buffers P WORLD DSTATE DISHP CBASE
layout(local_size_x = 64) in;
#include "include/pool.glsl"
#include "include/death.glsl"

void f(uint d) {
	bool give = P[P_DEATH_GIVE] > 0.0;
	if (d == 0u) {
		if (give) WORLD[WD_CLOUD_SLOTS] = min(WORLD[WD_CLOUD_SLOTS] + CBASE[D_MAX], WORLD[WD_PUFF_CAPACITY]);
		WORLD[WD_HUSK_SLOTS] = min(WORLD[WD_HUSK_SLOTS] + CBASE[2u * D_MAX + 1u], WORLD[WD_HUSK_CAPACITY]);
	}
	if (((DPU(d, DP_FLAGS) >> DPF_RUNNING) & 1u) == 0u) return;
	uint room = husk_room(d);
	if (give) DS(d, DS_CLOUD_SLOTS) = min(DS(d, DS_CLOUD_SLOTS) + deaths_of(d) - room, DPU(d, DP_CLOUD_QUOTA));
	DS(d, DS_HUSKS) += room;
}
GRID_LOOP(f, D_MAX)
