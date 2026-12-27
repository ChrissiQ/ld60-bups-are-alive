extends SceneTree
## A dish with a low bup limit stays near it, passes it seldom, and never loses its last bups to the trim.
##
## Expected values: HOURS hours of 20 s steps, SEEDS dishes at each limit of LIMITS that start full, with the most nutrient and no feed or bloom.
## - A step with a birth makes the next one trim to the limit less that birth less the margin (`CAP_LIMIT_PARTS`: none at a limit of 10, 1 at 20, 3
##   at 50), and at these limits most steps have no birth, so a dish holds about 9 of 10, 18 of 20 and 46 of 50 [derived]. LEAST_MEAN is a little under
##   that. Without the cap on the margin and with a chance for each bup in place of a number: about 2, 12 and 42 [measured on the software GPU].
## - A dish passes its limit when more bups are born in a step than the last trim left room for: in at most MAX_SHARE_OVER of the steps, over all the
##   dishes of a limit, the share `cap_test` allows a big dish [0.1% to 0.3% measured on the software GPU].
## - While the dishes are full, each step loses exactly the bups over the limit with the growth expected (DS_COUNT + DS_GROWTH - the limit), apart from the
##   few deaths by chance [derived]: at most MAX_OTHER of the steps differ.
## - A limit cut to 1 leaves one bup of 50 after a step: the trim never takes the last one [derived].
## - A full dish of 20 alone and beside the others ends the same (diff == "") [derived].
## Needs a GPU (windowed).

const LIMITS := [10, 20, 50]
const LEAST_MEAN := [0.8, 0.88, 0.9]
const SEEDS := 6
const RADIUS := 2000.0
const HOURS := 4.0
const MAX_SHARE_OVER := 0.01
const MAX_OTHER := 0.02
const ALONE := 1  ## the limit (its place in LIMITS) of the dish run alone too


func _init() -> void:
	if not SimHarness.begin(self, "small_limit_test", "the pooled core (SimCore)"):
		return
	var scenarios := []
	for limit: int in LIMITS:
		for k in SEEDS:
			var s := Scenario.small(limit, RADIUS).seed(300 + k)
			s.number = scenarios.size() + 1
			s.bup_limit = limit
			s.nutrient_density = StartConditions.MAX_NUTRIENT_DENSITY
			scenarios.append(s)
	var h := SimHarness.make(scenarios)
	var lone := SimHarness.make([scenarios[ALONE * SEEDS].copy()])
	var rows: Array = h.scenarios.keys()
	var steps := int(HOURS * 3600.0 / SimHarness.DEFAULT_DELTA)
	var held := {}
	var over := {}
	var least := {}
	var other := {}
	var before := _states(h, rows)
	for t in steps:
		h.step(1)
		lone.step(1)  # (step by step as the others: a dump holds the last iteration's events)
		var after := _states(h, rows)
		for row: int in rows:
			var limit: int = h.scenarios[row].bup_limit
			var count: int = after[row][GpuLayout.DS_COUNT]
			held[row] = held.get(row, 0) + count
			over[row] = over.get(row, 0) + int(count > limit)
			least[row] = mini(least.get(row, limit), count)
			var room: int = maxi(before[row][GpuLayout.DS_COUNT] + before[row][GpuLayout.DS_GROWTH] - limit, 0)
			other[row] = other.get(row, 0) + int(before[row][GpuLayout.DS_COUNT] - after[row][GpuLayout.DS_SURVIVORS] != room)
		before = after
	for i in LIMITS.size():
		var limit: int = LIMITS[i]
		var mean := 0.0
		var passed := 0.0
		var lowest := limit
		var differ := 0.0
		for k in SEEDS:
			var row: int = rows[i * SEEDS + k]
			mean += float(held[row]) / (steps * SEEDS * limit)
			passed += float(over[row]) / (steps * SEEDS)
			differ += float(other[row]) / (steps * SEEDS)
			lowest = mini(lowest, least[row])
		TestUtil.show(mean >= LEAST_MEAN[i], "limit %d: the dishes hold %.1f%% of it on average (at least %.0f%%)" % [limit, 100.0 * mean, 100.0 * LEAST_MEAN[i]])
		TestUtil.show(lowest > 0, "limit %d: no dish died out (the fewest bups were %d)" % [limit, lowest])
		TestUtil.show(passed <= MAX_SHARE_OVER, "limit %d: over it in %.2f%% of the steps (at most %.0f%%)" % [limit, 100.0 * passed, 100.0 * MAX_SHARE_OVER])
		TestUtil.show(differ <= MAX_OTHER, "limit %d: in %.2f%% of the steps the deaths are not the trim's number (at most %.0f%%)" % [limit, 100.0 * differ, 100.0 * MAX_OTHER])
	var line := SimHarness.diff(lone.dump(0), h.dump(rows[ALONE * SEEDS]))
	TestUtil.show(line == "", "a dish of %d alone and beside the others: %s" % [LIMITS[ALONE], line if line != "" else "same"])
	for k in SEEDS:
		var row: int = rows[(LIMITS.size() - 1) * SEEDS + k]
		var spec: DishSpec = h.core.spec_of(row).copy()
		spec.bup_limit = 1
		h.core.set_params(row, spec)
	h.step(1)
	for k in SEEDS:
		var row: int = rows[(LIMITS.size() - 1) * SEEDS + k]
		var left: int = h.core.dstate_row(row).decode_u32(GpuLayout.DS_SURVIVORS * 4)
		TestUtil.show(left == 1, "a dish of %d with its limit cut to 1 keeps %d bup after a step, expected 1" % [LIMITS[-1], left])
	lone.core.release()
	h.core.release()
	TestUtil.finish(self, "OK small_limit_test")


## Each row's DS_* words.
static func _states(h: SimHarness, rows: Array) -> Dictionary:
	var out := {}
	for row: int in rows:
		out[row] = (h.core.dstate_row(row) as PackedByteArray).to_int32_array()
	return out
