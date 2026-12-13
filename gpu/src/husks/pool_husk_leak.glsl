// The pieces due, each a cloud at its husk's place, in the slots the scan gave (HEXC); onto the grid where the dish accepts no cloud, and past the
// pool's slots, which raises the overflow flag.
#pragma buffers P WORLD DSTATE DISHP HUSK HDUE HEXC PUFF INSIDE DPLO DPHI
layout(local_size_x = 64) in;
#include "include/pool.glsl"
#include "include/husk.glsl"
#include "include/fixed.glsl"
#include "include/deposit.glsl"

void f(uint k) {
	uint due = HDUE[k];
	if (due == 0u) return;
	uint o = k * 8u;
	uint d = floatBitsToUint(HUSK[o + 5u]) - PUFF_ROW_BASE;
	int first = int(HUSK[o + 4u]) - int(due);
	float x = HUSK[o], y = HUSK[o + 1u], energy = HUSK[o + 2u];
	uint at = WORLD[WD_CLOUD_SLOTS] + HEXC[k];
	atomicAdd(DS(d, DS_CLOUD_SLOTS), due);
	for (uint j = 0u; j < due; j++) {
		float mass = energy * husk_share(first + int(j));
		uint slot = at + j;
		if (slot >= WORLD[WD_PUFF_CAPACITY]) { WORLD[WD_OVERFLOW] = 1u; DS(d, DS_OVERFLOW) = 1u; deposit_xy_d(d, x, y, mass); continue; }
		uint q = slot * 8u;
		if (10.0 < DPF(d, DP_HANDOVER) && accepts_d(d, x, y)) {
			PUFF[q] = x; PUFF[q + 1u] = y; PUFF[q + 2u] = mass; PUFF[q + 3u] = 100.0; PUFF[q + 4u] = 1.0;
			PUFF[q + 5u] = uintBitsToFloat(PUFF_ROW_BASE + d); PUFF[q + 6u] = 0.0; PUFF[q + 7u] = 0.0;
		} else {
			PUFF[q + 5u] = 0.0;
			deposit_xy_d(d, x, y, mass);
		}
	}
}
GRID_LOOP(f, WORLD[WD_HUSK_SLOTS])
