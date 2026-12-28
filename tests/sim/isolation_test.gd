extends SceneTree
## A dish's run does not depend on what shares the pool.
##
## Expected values:
## - dish X (number 1, seed 11, every flag on, resolution 100, 40 founders, radius 600 µm) alone and the same dish with 1, 7 and 64
##   random other dishes beside it: after every 20 steps of 20 s (200 steps in all) the canonical dumps differ nowhere
##   (diff == "") [derived: per-dish segments, RNG and clouds are pooled by dish]. Three seeds for the 1 and the 7 others, one for the 64:
##   each seed draws every dish afresh, so one is 64 random neighbours, and a run of 65 dishes takes minutes on a software GPU.
## - the others' own invariants hold in every run (invariants() empty) [derived];
## - a dish of 4,000 bups at its limit (radius 3,000 µm) alone and beside a dish of 600 µm with 100,000 bups at its limit: the same after every 4 of 12
##   steps [derived]. The small dish's limit alone would make 65 neighbourhoods across, more than its 48 grid squares
##   (`DishGrid.neighbourhoods_across`): counted past its own squares they would land in the next dish's.
## Needs a GPU (windowed).

const STEPS := 200
const CHECK_EVERY := 20
const OTHERS := {1: [101, 202, 303], 7: [101, 202, 303], 64: [101]}  ## how many others -> the seeds they are drawn with
const FULL_STEPS := 12
const FULL_CHECK_EVERY := 4


func _init() -> void:
	if not SimHarness.begin(self, "isolation_test", "the pooled core (SimCore)"):
		return
	var x := Scenario.small(40, 600.0).seed(11).with_all_flags()
	x.number = 1
	var lone := SimHarness.make([x.copy()])
	var lone_dumps: Array = []
	for k in STEPS / CHECK_EVERY:
		lone.step(CHECK_EVERY)
		lone_dumps.append(lone.dump(0))
	for n: int in OTHERS:
		for seed_value: int in OTHERS[n]:
			var rng := RandomNumberGenerator.new()
			rng.seed = seed_value
			var all: Array = [x.copy()]
			for i in n:
				var o := Scenario.random_other(rng)
				o.number = 2 + i
				all.append(o)
			var pool := SimHarness.make(all)
			for k in STEPS / CHECK_EVERY:
				pool.step(CHECK_EVERY)
				var line := SimHarness.diff(lone_dumps[k], pool.dump(0))
				TestUtil.show(line == "", "X among %d others (seed %d) after %d steps: %s" % [n, seed_value, (k + 1) * CHECK_EVERY, line if line != "" else "same"])
				if line != "":
					break
			var bad := pool.invariants()
			TestUtil.show(bad.is_empty(), "invariants hold among %d others (seed %d) %s" % [n, seed_value, ", ".join(bad)])
	_beside_a_crowded_dish()
	TestUtil.finish(self, "OK isolation_test")


## A dish at its limit beside a small one whose limit asks for more neighbourhoods than it has grid squares.
func _beside_a_crowded_dish() -> void:
	var crowded := Scenario.small(100000, 600.0).seed(5)
	crowded.bup_limit = 100000
	crowded.nutrient_density = StartConditions.MAX_NUTRIENT_DENSITY
	crowded.number = 1
	var full := Scenario.small(4000, 3000.0).seed(64)
	full.bup_limit = 4000
	full.nutrient_density = StartConditions.MAX_NUTRIENT_DENSITY
	full.number = 2
	var squares := DishGrid.squares_across(crowded.radius, crowded.nutrient_resolution)
	var unclamped := DishGrid.neighbourhoods_across(crowded.bup_limit, crowded.nutrient_resolution)
	TestUtil.show(unclamped > squares, "the crowded dish's limit alone makes %d neighbourhoods across, more than its %d squares" % [unclamped, squares])
	var lone := SimHarness.make([full.copy()])
	var pool := SimHarness.make([crowded, full.copy()])
	for k in FULL_STEPS / FULL_CHECK_EVERY:
		lone.step(FULL_CHECK_EVERY)
		pool.step(FULL_CHECK_EVERY)
		var line := SimHarness.diff(lone.dump(0), pool.dump(1))
		TestUtil.show(line == "", "a dish at its limit beside a crowded small one after %d steps: %s" % [(k + 1) * FULL_CHECK_EVERY, line if line != "" else "same"])
	TestUtil.show(lone.core.overflow() == 0 and pool.core.overflow() == 0, "no overflow beside the crowded dish")
