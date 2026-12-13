// The full point answer of dish row `pcs.pb` for the first `pcs.pa` points of set `pcs.pd` (SPQ: x, y, speed, sense range; SPR, PROBE_FLOATS a point:
// the unit direction up the gradient, the chance of steering up it, the concentration, the gradient's size; a set is PROBES_MOST points of each;
// `pcs.pc` the steering window): the steering readout and the hover card's nutrient, from the grid snapshot and the clouds. No gradient (1e-12 or
// less) gives (0, 0, 0.5).
#pragma buffers P WORLD TABLE DISHP EFF4 ENTD BINS BINC BMARK PUFF PDLO PDHI PSCALE SPQ SPR
layout(local_size_x = 64) in;
#define MASS_BEFORE_COMMIT
#include "include/pool.glsl"
#include "include/fixed.glsl"
#include "include/field_read.glsl"
#include "include/lookup.glsl"
#include "include/cloud_read.glsl"
#include "include/steering.glsl"

void f(uint k) {
	uint d = uint(pcs.pb), i = uint(pcs.pd) * PROBES_MOST + k;
	float x = SPQ[i * 4u], y = SPQ[i * 4u + 1u], speed = SPQ[i * 4u + 2u], sense_range = SPQ[i * 4u + 3u];
	float c, gx, gy, pc = 0.0, pgx = 0.0, pgy = 0.0, sg;
	readf_d(d, x, y, c, gx, gy);
	uint o = i * PROBE_FLOATS;
	uint e0, e1;
	if (!bin_list(d, x, y, e0, e1)) {
		// a square no list covers: the field's part is kept for `pool_probe_slots`, which adds the clouds' and finishes the answer
		SPR[o] = gx; SPR[o + 1u] = gy; SPR[o + 3u] = c;
		return;
	}
	puffs_at_d(d, x, y, pc, pgx, pgy, sg);
	c += pc; gx += pgx; gy += pgy;
	float glen = sqrt(gx * gx + gy * gy);
	vec3 answer = vec3(0.0, 0.0, 0.5);
	if (glen > 1e-12) answer = vec3(gx / glen, gy / glen, steering_chance_d(d, speed, sense_range, c, glen, pcs.pc));
	SPR[o] = answer.x; SPR[o + 1u] = answer.y; SPR[o + 2u] = answer.z; SPR[o + 3u] = c; SPR[o + 4u] = glen;
}
GRID_LOOP(f, uint(pcs.pa))
