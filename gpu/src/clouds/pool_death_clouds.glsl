// The clouds of this step's deaths, in the slots `pool_death_bases` gave each dish (`include/death.glsl`). A death past the dish's cloud quota or the
// pool's slots, or where the dish accepts no cloud, gives its nutrient to the grid.
#pragma buffers P WORLD BLKDISH DSTATE DISHP BUPS SURV EXCS PUFF INSIDE DPLO DPHI CBASE
layout(local_size_x = 64) in;
#include "include/pool.glsl"
#include "include/fixed.glsl"
#include "include/deposit.glsl"
#include "include/death.glsl"

void f(uint i, uint d, uint l) {
	if (SURV[i] != 0u || P[P_DEATH_GIVE] <= 0.0) return;
	uint rank = l - (EXCS[i] - EXCS[DS(d, DS_START)]);
	uint room = husk_room(d);
	if (rank < room) return;
	uint cr = rank - room;
	uint b = i * RECORD_WORDS;
	uint quota = DPU(d, DP_CLOUD_QUOTA);
	uint vslot = DS(d, DS_CLOUD_SLOTS) + cr;
	uint pslot = WORLD[WD_CLOUD_SLOTS] + CBASE[d] + cr;
	bool phys = pslot < WORLD[WD_PUFF_CAPACITY];
	if (phys) PUFF[pslot * 8u + 5u] = 0.0;  // (empty unless this one is a cloud below)
	if (BUPS[b + R_PY] != -2.0) return;
	float mass = P[P_DEATH_GIVE] * BUPS[b + R_MASS], x = BUPS[b + R_X], y = BUPS[b + R_Y];
	if (vslot < quota && phys && 10.0 < DPF(d, DP_HANDOVER) && accepts_d(d, x, y)) {
		uint o = pslot * 8u;
		PUFF[o] = x; PUFF[o + 1] = y; PUFF[o + 2] = mass; PUFF[o + 3] = 100.0; PUFF[o + 4] = 1.0;
		PUFF[o + 6] = 0.0; PUFF[o + 7] = 0.0; PUFF[o + 5] = uintBitsToFloat(PUFF_ROW_BASE + d);
	} else {
		deposit_xy_d(d, x, y, mass);
		if (vslot >= quota) atomicAdd(DS(d, DS_CLOUDS_TO_GRID), 1u);
		if (!phys) { WORLD[WD_OVERFLOW] = 1u; DS(d, DS_OVERFLOW) = 1u; }
	}
}
BUP_LOOP(f)
