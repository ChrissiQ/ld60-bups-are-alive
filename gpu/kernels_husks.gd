class_name GpuKernelsHusks
extends RefCounted
## The pooled world's husks: what a death leaves with the dish's death husks on,
## and what a plankton leaves with plankton husks on, and their slow leak. A husk is 8 floats in HUSK (every dish's together): x, y, the
## nutrient it holds, its age, the pieces already let go, the dish's row word (PUFF_ROW_BASE + row, as a cloud's), alive (1.0 or 0.0), 0.
## WORLD[WD_HUSK_SLOTS] is the physical top; a dish's own count is DS_HUSKS, which the dish's husk quota (DP_HUSK_QUOTA) bounds.
## The spawn of a plankton husk is in `pool_ev_puffs` (kernels_clouds.gd), the husks of deaths in `pool_husk_spawn` below. The leak makes
## the dish's clouds, in slots the step reserves after the deaths': `pool_husk_age` finds how many pieces each husk lets go, the scan `hl`
## orders them, `pool_husk_leak` writes them. A piece is a cloud of variance 100 and cut 1 where the husk is (a deposit on the grid when the
## dish hands over below that width or does not accept a cloud there, as for a cloud); it raises its dish's cloud counter but is
## not held back by the cloud quota, as the husk quota already bounds what leaks. A dish's DS_HUSKS is virtual, as its cloud counter:
## raised by every husk slot its deaths and plankton take, and set to its live husks at its own cadence (`pool_husk_live`, then
## `pool_cloud_cadence`), so the cull (mark, scan `hc`, copy, copy back, the new top), which the host runs when it likes, frees slots
## without changing what any dish does. A husk is live while it holds a piece not yet let go.
##
## Buffers of this file's own, which the host allocates (kernels_clouds.gd names CBASE): HUSK and HUSK2 (floats, 8 a husk), HDUE
## (the pieces due now, a husk's), HEXC (their exclusive scan), HAL (alive marks), HKEEP (kept before a husk), HSUM and HOFF (scan scratch).
## The husk slots' number is a physical capacity the host gives (WORLD[WD_HUSK_CAPACITY]).

const HUSK_PIECES := 12  ## the pieces a husk lets its nutrient go in (a uint in the kernels: int(HUSK_PIECES) beside a signed number)
const HUSK_SECONDS := Biology.HUSK_SECONDS
const MAX_STEP := Governor.MAX_STEP

const HUSK_FUNCS := """
float husk_share(int k) {
	float share = exp(-0.25 * float(k)) - exp(-0.25 * float(k + 1));
	return k == int(HUSK_PIECES) - 1 ? share + exp(-0.25 * float(HUSK_PIECES)) : share;
}
"""

const K_AGE := """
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
"""

## The pieces the husks have still to let go that fall due soon, counted once an iteration, after its last step (the host sizes the next
## iteration's cloud slots by it, `SimCore.room_needed`): a husk's next piece falls due when its age reaches (pieces let go + 1/2) quarters
## of HUSK_SECONDS, which is `t` seconds ahead. It is counted in the first bucket b with t <= MAX_STEP x 2^b (a second of slack for the
## float's rounding), WORLD[WD_HUSK_DUE + b]; a husk that is behind (t <= 0: all its pieces fall due in the next step) puts all the pieces
## it has left in the first. The words are 0 before the kernel runs (the host sets them to 0 when it has read them).
const K_DUE := """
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
"""

## The count `K_DUE` makes, on the host, for husks as HUSK holds them (8 floats each: the host's twin, for the husks it puts in itself).
static func due_buckets(husks: PackedFloat32Array) -> PackedInt64Array:
	var out := PackedInt64Array()
	out.resize(GpuLayout.HUSK_DUE_BUCKETS)
	for k in husks.size() / 8:
		var n := int(husks[k * 8 + 4])
		if husks[k * 8 + 6] < 0.5 or n >= HUSK_PIECES:
			continue
		var t := (n + 0.5) * Biology.HUSK_SECONDS / 4.0 - husks[k * 8 + 3]
		if t <= 0.0:
			out[0] += HUSK_PIECES - n
			continue
		var edge := Governor.MAX_STEP
		for b in GpuLayout.HUSK_DUE_BUCKETS:
			if t <= edge + 1.0:
				out[b] += 1
				break
			edge *= 2.0
	return out


const K_LEAK := """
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
"""

const K_LEAK_COUNT := """
void main() {
	if (gl_GlobalInvocationID.x != 0u) return;  // (one thread: a dispatch of 1 runs a whole group of 64)
	uint n = WORLD[WD_HUSK_SLOTS];
	if (n > 0u) WORLD[WD_CLOUD_SLOTS] = min(WORLD[WD_CLOUD_SLOTS] + HEXC[n - 1u] + HDUE[n - 1u], WORLD[WD_PUFF_CAPACITY]);  // (a piece past the slots went onto the grid)
}
"""

## The husks of this step's deaths: a dish's first `husk_room` deaths (by rank, as in `pool_death_clouds`) take the slots its base gives. A
## husk holds what the death gives back (P_DEATH_GIVE x its mass); a trimmed bup (its record's y is not -2)
## leaves an empty slot. A death whose slot lies past the pool's husk slots raises the overflow flag and gives its nutrient to the grid.
const K_SPAWN := """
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
"""

## The cull: a husk that has let its last piece go (next = HUSK_PIECES), or never held one, leaves. Stable, so the husks keep their order.
const K_MARK := """
void f(uint k) {
	uint o = k * 8u;
	bool live = HUSK[o + 6u] > 0.5 && int(HUSK[o + 4u]) < int(HUSK_PIECES);
	HAL[k] = live ? 1u : 0u;
	if (!live) HUSK[o + 6u] = 0.0;
}
GRID_LOOP(f, WORLD[WD_HUSK_SLOTS])
"""

const K_COMPACT := """
void f(uint k) {
	if (HAL[k] == 0u) return;
	uint o = k * 8u, q = HKEEP[k] * 8u;
	for (uint w = 0u; w < 8u; w++) HUSK2[q + w] = HUSK[o + w];
}
GRID_LOOP(f, WORLD[WD_HUSK_SLOTS])
"""

const K_COPY := """
void f(uint t) { HUSK[t] = HUSK2[t]; }
GRID_LOOP(f, kept_count() * 8u)
"""

## The new top.
const K_SET_COUNT := """
void main() {
	if (gl_GlobalInvocationID.x != 0u) return;
	uint n = WORLD[WD_HUSK_SLOTS];
	WORLD[WD_HUSK_SLOTS] = n > 0u ? HKEEP[n - 1u] + HAL[n - 1u] : 0u;
}
"""

## What the screen asks of dish row `pcs.pa`'s live husks (live as in `pool_husk_mark`: alive and with a piece not yet let go), between
## steps. HUSK2, the cull's scratch, is free then.
## `pool_husk_view`: each one as a 2D MultiMesh transform (8 floats: a unit basis, its place), packed into HUSK2 in no set order (HVC[0]
## counts them; the screen draws them all alike, so the order does not show).
const K_VIEW := """
void f(uint k) {
	uint o = k * 8u;
	if (HUSK[o + 6u] < 0.5 || int(HUSK[o + 4u]) >= int(HUSK_PIECES) || floatBitsToUint(HUSK[o + 5u]) - PUFF_ROW_BASE != uint(pcs.pa)) return;
	uint q = atomicAdd(HVC[0], 1u) * 8u;
	HUSK2[q] = 1.0; HUSK2[q + 1u] = 0.0; HUSK2[q + 2u] = 0.0; HUSK2[q + 3u] = HUSK[o];
	HUSK2[q + 4u] = 0.0; HUSK2[q + 5u] = 1.0; HUSK2[q + 6u] = 0.0; HUSK2[q + 7u] = HUSK[o + 1u];
}
GRID_LOOP(f, WORLD[WD_HUSK_SLOTS])
"""

## `pool_husk_near`, `pool_husk_near2`, `pool_husk_near3`: for each of `pcs.pb` places of set `pcs.pc` (HNQ: x, y, reach; a set is
## HUSK_QUERIES places), the nearest live husk of dish row `pcs.pa` within reach (of those as near, the last in the pool's order), in
## three passes: the least squared distance, the highest slot at it, then that husk's x, y, energy, age and pieces into its answer (HNR,
## HN_WORDS a place; the host sets each to none first).
const NEAR_FUNCS := """
uint place_of(uint q) { return uint(pcs.pc) * HUSK_QUERIES + q; }
bool husk_of(uint k, out uint o) {
	o = k * 8u;
	return HUSK[o + 6u] >= 0.5 && int(HUSK[o + 4u]) < int(HUSK_PIECES) && floatBitsToUint(HUSK[o + 5u]) - PUFF_ROW_BASE == uint(pcs.pa);
}
bool within(uint o, uint q, out uint bits) {
	uint p = place_of(q);
	float dx = HUSK[o] - HNQ[p * 4u], dy = HUSK[o + 1u] - HNQ[p * 4u + 1u], r = HNQ[p * 4u + 2u];
	float d2 = dx * dx + dy * dy;
	bits = floatBitsToUint(d2);
	return d2 <= r * r;
}
"""

const K_NEAR := """
void f(uint k) {
	uint o, bits;
	if (!husk_of(k, o)) return;
	for (uint q = 0u; q < uint(pcs.pb); q++) if (within(o, q, bits)) atomicMin(HNR[place_of(q) * HN_WORDS], bits);
}
GRID_LOOP(f, WORLD[WD_HUSK_SLOTS])
"""

const K_NEAR2 := """
void f(uint k) {
	uint o, bits;
	if (!husk_of(k, o)) return;
	for (uint q = 0u; q < uint(pcs.pb); q++) if (within(o, q, bits) && bits == HNR[place_of(q) * HN_WORDS]) atomicMax(HNR[place_of(q) * HN_WORDS + 1u], k + 1u);
}
GRID_LOOP(f, WORLD[WD_HUSK_SLOTS])
"""

const K_NEAR3 := """
void main() {
	if (gl_GlobalInvocationID.x != 0u) return;  // (one thread: a dispatch of 1 runs a whole group of 64)
	for (uint q = 0u; q < uint(pcs.pb); q++) {
		uint a = (uint(pcs.pc) * HUSK_QUERIES + q) * HN_WORDS, k = HNR[a + 1u];
		if (k == 0u) continue;
		for (uint w = 0u; w < 5u; w++) HNR[a + 2u + w] = floatBitsToUint(HUSK[(k - 1u) * 8u + w]);
	}
}
"""

## The live husks of each dish at its cadence (see `pool_cloud_live` in kernels_clouds.gd), in CLIVE from D_MAX.
const K_LIVE := """
void f(uint k) {
	uint o = k * 8u;
	if (HUSK[o + 6u] < 0.5 || int(HUSK[o + 4u]) >= int(HUSK_PIECES)) return;
	uint d = floatBitsToUint(HUSK[o + 5u]) - PUFF_ROW_BASE;
	if (DS(d, DS_STEP) % 16u == 15u) atomicAdd(CLIVE[D_MAX + d], 1u);
}
GRID_LOOP(f, WORLD[WD_HUSK_SLOTS])
"""


static func register(out: Dictionary) -> void:
	var types := {"HUSK": "float", "HUSK2": "float", "HDUE": "uint", "HEXC": "uint", "HAL": "uint", "HKEEP": "uint", "CBASE": "uint", "CLIVE": "uint",
		"HVC": "uint", "HNQ": "float", "HNR": "uint"}
	var fixed := GpuKernels.FIXED_FUNCS
	var dep := GpuKernelsClouds.POOL_DEP_FUNCS
	var world := ["P", "WORLD", "DSTATE", "DISHP"]
	GpuKernels.add(out, "pool_husk_age", K_AGE, ["P", "WORLD", "HUSK", "HDUE"], HUSK_FUNCS, 64, types)
	GpuKernels.add(out, "pool_husk_due", K_DUE, ["WORLD", "HUSK"], HUSK_FUNCS, 64, types)
	GpuKernels.add_grid_scan(out, "pool_hl", "HDUE", "HEXC", "HSUM", "HOFF", "WORLD[WD_HUSK_SLOTS]", ["WORLD"])
	GpuKernels.add(out, "pool_husk_leak", K_LEAK, world + ["HUSK", "HDUE", "HEXC", "PUFF", "INSIDE", "DPLO", "DPHI"], HUSK_FUNCS + fixed + dep, 64, types)
	GpuKernels.add(out, "pool_husk_leak_count", K_LEAK_COUNT, ["WORLD", "HDUE", "HEXC"], "", 64, types)
	GpuKernels.add(out, "pool_husk_spawn", K_SPAWN, world + ["BLKDISH", "BUPS", "SURV", "EXCS", "HUSK", "CBASE", "INSIDE", "DPLO", "DPHI"], fixed + dep + GpuKernelsClouds.DEATH_FUNCS, 64, types)
	GpuKernels.add(out, "pool_husk_mark", K_MARK, ["P", "WORLD", "HUSK", "HAL"], HUSK_FUNCS, 64, types)
	GpuKernels.add_grid_scan(out, "pool_hc", "HAL", "HKEEP", "HSUM", "HOFF", "WORLD[WD_HUSK_SLOTS]", ["WORLD"])
	GpuKernels.add(out, "pool_husk_compact", K_COMPACT, ["WORLD", "HUSK", "HUSK2", "HAL", "HKEEP"], "", 64, types)
	GpuKernels.add(out, "pool_husk_copy", K_COPY.replace("kept_count()", "(WORLD[WD_HUSK_SLOTS] > 0u ? HKEEP[WORLD[WD_HUSK_SLOTS] - 1u] + HAL[WORLD[WD_HUSK_SLOTS] - 1u] : 0u)"), ["WORLD", "HUSK", "HUSK2", "HAL", "HKEEP"], "", 64, types)
	GpuKernels.add(out, "pool_husk_set_count", K_SET_COUNT, ["WORLD", "HAL", "HKEEP"], "", 64, types)
	GpuKernels.add(out, "pool_husk_live", K_LIVE, ["WORLD", "DSTATE", "HUSK", "CLIVE"], HUSK_FUNCS, 64, types)
	GpuKernels.add(out, "pool_husk_view", K_VIEW, ["WORLD", "HUSK", "HUSK2", "HVC"], HUSK_FUNCS, 64, types)
	GpuKernels.add(out, "pool_husk_near", K_NEAR, ["WORLD", "HUSK", "HNQ", "HNR"], HUSK_FUNCS + NEAR_FUNCS, 64, types)
	GpuKernels.add(out, "pool_husk_near2", K_NEAR2, ["WORLD", "HUSK", "HNQ", "HNR"], HUSK_FUNCS + NEAR_FUNCS, 64, types)
	GpuKernels.add(out, "pool_husk_near3", K_NEAR3, ["HUSK", "HNR"], "", 64, types)
