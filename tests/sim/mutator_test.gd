extends SceneTree
## A mutator multiplies the rate of raised ceilings and of the acetate key's two steps, as it does the other mutations.
##
## Expected values:
## - The rates are so low (Genome.REACH_RATE, KEY_POTENTIATION_RATE, KEY_RATE) that a run would see none, so the test hands the simulation rates
##   BOOST times as high. Of the daughters of one round of divisions, a share of BOOST x rate x fold has a raised ceiling, a share has the first step
##   of the key, and, for founders already primed, a share has the key itself, whatever else changed [derived: one draw each a daughter].
##   At fold 10: 10 times the share at fold 1.
## - With 20,000 founders a dish the counts at fold 10 are within 4 standard deviations of that share of the daughters, and so are those at fold 1.
##   A fold that did not count would give the share of fold 1 at both, about 10 times fewer.
## Needs a GPU (windowed).

const BOOST := 100.0
const FOLDS := [1.0, 10.0]
const FOUNDERS := 20000


func _init() -> void:
	if not SimHarness.begin(self, "mutator_test", "the pooled core (SimCore)"):
		return
	var rows: Array = []
	for primed: bool in [false, true]:
		for fold: float in FOLDS:
			var s := Scenario.small(FOUNDERS, 10000.0).seed(3)
			s.nutrient_density = 1000.0
			s.edit_founders = func(recs: PackedByteArray, _rng: RandomNumberGenerator) -> void:
				for o in range(0, recs.size(), GpuLayout.RECORD_BYTES):
					recs.encode_float(o + GpuLayout.R_MUTATOR * 4, fold)
					if primed:
						recs.encode_float(o + GpuLayout.R_REACH * 4, 256.0)
			rows.append(s)
	var h := SimHarness.make(rows)
	for rate: String in ["reach_rate", "key_potentiation_rate", "key_rate"]:
		h.core._consts[rate] = float(h.core._consts[rate]) * BOOST
	h.core._fill_p()
	h.core._delta = -1.0
	h.step(100)
	for i in rows.size():
		var primed: bool = i >= FOLDS.size()
		var fold: float = FOLDS[i % FOLDS.size()]
		var recs: PackedByteArray = h.dump(i)["records"]
		var daughters := 0
		var raised := 0
		var potentiated := 0
		var keyed := 0
		for o in range(0, recs.size(), GpuLayout.RECORD_BYTES):
			if GpuLayout.id_of(recs, o / GpuLayout.RECORD_BYTES) & 0xFFFFFFFF <= FOUNDERS * rows.size():  # (the founders are numbered through the dishes)
				continue
			daughters += 1
			var reach := int(recs.decode_float(o + GpuLayout.R_REACH * 4) + 0.5)
			raised += 1 if reach & 255 else 0
			var level := Genome.key_level(reach)
			potentiated += 1 if level >= 1 else 0
			keyed += 1 if level == 2 else 0
		if primed:
			_check("the acetate key", fold, keyed, daughters, Genome.KEY_RATE * BOOST * fold)
		else:
			_check("a raised ceiling", fold, raised, daughters, Genome.REACH_RATE * BOOST * fold)
			_check("the key's first step", fold, potentiated, daughters, Genome.KEY_POTENTIATION_RATE * BOOST * fold)
	TestUtil.finish(self, "OK mutator_test")


func _check(what: String, fold: float, got: int, of: int, share: float) -> void:
	var expected := of * share
	TestUtil.show(absf(got - expected) <= 4.0 * sqrt(expected) + 1.0, "at %.0f times the usual rate %d of %d daughters have %s (expected %.0f)" % [fold, got, of, what, expected])
