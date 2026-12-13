class_name GpuKernelsHusks
extends RefCounted
## The pooled world's husks (their kernels: gpu/src/husks/): what a death leaves with the dish's death husks on,
## and what a plankton leaves with plankton husks on, and their slow leak. A husk is 8 floats in HUSK (every dish's together): x, y, the
## nutrient it holds, its age, the pieces already let go, the dish's row word (PUFF_ROW_BASE + row, as a cloud's), alive (1.0 or 0.0), 0.
## WORLD[WD_HUSK_SLOTS] is the physical top; a dish's own count is DS_HUSKS, which the dish's husk quota (DP_HUSK_QUOTA) bounds.
## The spawn of a plankton husk is in `pool_ev_puffs`, the husks of deaths in `pool_husk_spawn`. The leak makes
## the dish's clouds, in slots the step reserves after the deaths': `pool_husk_age` finds how many pieces each husk lets go, the scan `hl`
## orders them, `pool_husk_leak` writes them. A piece is a cloud of variance 100 and cut 1 where the husk is (a deposit on the grid when the
## dish hands over below that width or does not accept a cloud there, as for a cloud); it raises its dish's cloud counter but is
## not held back by the cloud quota, as the husk quota already bounds what leaks. A dish's DS_HUSKS is virtual, as its cloud counter:
## raised by every husk slot its deaths and plankton take, and set to its live husks at its own cadence (`pool_husk_live`, then
## `pool_cloud_cadence`), so the cull (mark, scan `hc`, copy, copy back, the new top), which the host runs when it likes, frees slots
## without changing what any dish does. A husk is live while it holds a piece not yet let go.
##
## The husks' own buffers: HUSK and HUSK2 (floats, 8 a husk), HDUE
## (the pieces due now, a husk's), HEXC (their exclusive scan), HAL (alive marks), HKEEP (kept before a husk), HSUM and HOFF (scan scratch).
## The husk slots' number is a physical capacity the host gives (WORLD[WD_HUSK_CAPACITY]).

const HUSK_PIECES := 12  ## the pieces a husk lets its nutrient go in (a uint in the kernels: int(HUSK_PIECES) beside a signed number)
const HUSK_SECONDS := Biology.HUSK_SECONDS
const MAX_STEP := Governor.MAX_STEP

## The count `pool_husk_due` makes, on the host, for husks as HUSK holds them (8 floats each: the host's twin, for the husks it puts in itself).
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
