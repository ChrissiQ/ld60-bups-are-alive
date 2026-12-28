extends SceneTree
## What a bup's growth costs it and where growth stops (`gpu/src/include/upkeep_growth.glsl`).
##
## Expected values [derived from the constants of Bup, Biology and Genome]:
## - Growth when food is short: one step of 20 s with no nutrient, every bup of mass 12, and one dish of mass 24, with a reserve just over
##   its floor and born at that mass, so that none of them is near dividing. After its upkeep U (base,
##   per mass, swimming, sensing) it has `spare` = reserve - U - FLOOR_PER_MASS x mass, and grows by spare / (COST_PER_MASS / share +
##   FLOOR_PER_MASS), where share is 1, or 1 - DONOR_COST for a donor, 1 - 3 x REACH_COST with three raised ceilings, 1 - KEY_COST with the acetate
##   key. Its reserve is then its floor. The spare here is a third of what growth at the full rate would take, so the ceiling is not met.
##   Tolerance 1% of the growth (float32: a mass of 12 is held to 1e-6, the growth is about 0.02).
## - The floor goes with the mass: a bup of mass 0.5 (it holds at most 4) with an empty reserve in plenty of nutrient weighs more after 2 h.
## Needs a GPU (windowed).

const MASS := 12.0  ## the reference mass, where the floor (`Bup.FLOOR_PER_MASS` x mass) is 5
const HEAVY_MASS := 24.0  ## twice it, where they do not
const MASSES := [MASS, HEAVY_MASS]


func _init() -> void:
	if not SimHarness.begin(self, "upkeep_growth_test", "the pooled core (SimCore)"):
		return
	_growth_when_food_is_short()
	_small_body()
	TestUtil.finish(self, "OK upkeep_growth_test")


func _growth_when_food_is_short() -> void:
	var kinds := {"plain": 1.0, "heavy": 1.0, "donor": 1.0 - Genome.DONOR_COST, "raised": 1.0 - 3.0 * Genome.REACH_COST, "key": 1.0 - Genome.KEY_COST}
	var step := 20.0
	var rows: Array = []
	var spares: Array = []
	for kind: String in kinds:
		var mass: float = HEAVY_MASS if kind == "heavy" else MASS
		var upkeep := (Bup.BASE_UPKEEP + Bup.MAINTENANCE_PER_MASS * mass + Bup.DRAG_UPKEEP * 400.0 * sqrt(mass) + Bup.SENSE_UPKEEP * 50.0) * step
		var spare := Bup.COST_PER_MASS * Bup.GROWTH_RATE * mass * step / 3.0
		spares.append(spare)
		var s := _dish(8)
		s.edit_founders = func(recs: PackedByteArray, _rng: RandomNumberGenerator) -> void:
			_put_all(recs, {GpuLayout.R_MASS: mass, GpuLayout.R_BIRTH_MASS: mass, GpuLayout.R_ENERGY: Bup.FLOOR_PER_MASS * mass + upkeep + spare, GpuLayout.R_DONOR: 1.0 if kind == "donor" else 0.0, GpuLayout.R_REACH: {"raised": 3.0, "key": 512.0}.get(kind, 0.0)})
		rows.append(s)
	var h := SimHarness.make(rows, {"delta": step})
	h.step(1)
	for i in kinds.size():
		var mass: float = MASSES[1] if kinds.keys()[i] == "heavy" else MASSES[0]
		var recs: PackedByteArray = h.dump(i)["records"]
		var grown := recs.decode_float(GpuLayout.R_MASS * 4) - mass
		var expected: float = spares[i] / (Bup.COST_PER_MASS / float(kinds.values()[i]) + Bup.FLOOR_PER_MASS)
		TestUtil.show(absf(grown - expected) <= 0.01 * expected, "%s: grows by %.5f when food is short (expected %.5f)" % [kinds.keys()[i], grown, expected])
		var floor_now := Bup.FLOOR_PER_MASS * recs.decode_float(GpuLayout.R_MASS * 4)
		TestUtil.show(absf(recs.decode_float(GpuLayout.R_ENERGY * 4) - floor_now) <= 1e-4 * floor_now, "%s: its reserve is left at its floor" % kinds.keys()[i])


func _small_body() -> void:
	var s := _dish(50)
	s.nutrient_density = 1000.0
	s.edit_founders = func(recs: PackedByteArray, _rng: RandomNumberGenerator) -> void:
		_put_all(recs, {GpuLayout.R_MASS: 0.5, GpuLayout.R_ENERGY: 0.0, GpuLayout.R_BIRTH_MASS: 1.9, GpuLayout.R_SIZE: 2.0})
	var h := SimHarness.make([s]).step(360)
	var masses := _masses(h, 0)
	TestUtil.show(masses.size() >= 40 and masses[masses.size() / 2] > 0.6, "a bup starved to a mass of 0.5 grows again when it finds food (median mass %.2f of %d after 2 h)" % [masses[masses.size() / 2], masses.size()])


## A dish with no nutrient and starvation on, its founders with an empty reserve; what the dead leave leaks from husks, slowly.
static func _dish(n: int) -> Scenario:
	var s := Scenario.small(n, 10000.0).seed(7).with_flags({"stationary_phase": true, "death_husks": true})
	s.nutrient_density = 0.0
	s.founder_energy = 0.0
	return s


static func _put_all(recs: PackedByteArray, words: Dictionary) -> void:
	for o in range(0, recs.size(), GpuLayout.RECORD_BYTES):
		for w: int in words:
			recs.encode_float(o + w * 4, words[w])


## The masses of a dish's bups, sorted.
static func _masses(h: SimHarness, row: int) -> Array:
	var recs: PackedByteArray = h.dump(row)["records"]
	var out: Array = []
	for o in range(0, recs.size(), GpuLayout.RECORD_BYTES):
		out.append(recs.decode_float(o + GpuLayout.R_MASS * 4))
	out.sort()
	return out
