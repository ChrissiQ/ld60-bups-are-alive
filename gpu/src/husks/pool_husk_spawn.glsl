// The husks of this step's deaths: a dish's first `husk_room` deaths (by rank, as in `pool_death_clouds`) take the slots its base gives. A husk holds
// what the death gives back (P_DEATH_GIVE x its mass); a trimmed bup (its record's y is not -2) leaves an empty slot. A death whose slot lies past
// the pool's husk slots raises the overflow flag and gives its nutrient to the grid.
#pragma buffers P WORLD DSTATE DISHP BLKDISH BUPS SURV EXCS HUSK CBASE INSIDE DPLO DPHI
layout(local_size_x = 64) in;
#include "include/pool.glsl"
#include "include/fixed.glsl"
#include "include/deposit.glsl"
#include "include/death.glsl"

void f(uint i, uint d, uint l) {
	if (SURV[i] != 0u) return;
	uint rank = l - (EXCS[i] - EXCS[DS(d, DS_START)]);
	if (rank >= husk_room(d)) return;
	uint slot = WORLD[WD_HUSK_SLOTS] + CBASE[D_MAX + 1u + d] + rank;
	uint b = i * RECORD_WORDS, o = slot * 8u;
	float energy = P[P_DEATH_GIVE] * BUPS[b + R_MASS];
	bool real = BUPS[b + R_PY] == -2.0 && energy > 0.0;
	if (slot >= WORLD[WD_HUSK_CAPACITY]) {
		WORLD[WD_OVERFLOW] = 1u; DS(d, DS_OVERFLOW) = 1u;
		if (real) deposit_xy_d(d, BUPS[b + R_X], BUPS[b + R_Y], energy);
		return;
	}
	HUSK[o] = BUPS[b + R_X]; HUSK[o + 1u] = BUPS[b + R_Y]; HUSK[o + 2u] = energy; HUSK[o + 3u] = 0.0; HUSK[o + 4u] = 0.0;
	HUSK[o + 5u] = uintBitsToFloat(PUFF_ROW_BASE + d); HUSK[o + 6u] = real ? 1.0 : 0.0; HUSK[o + 7u] = 0.0;
}
BUP_LOOP(f)
