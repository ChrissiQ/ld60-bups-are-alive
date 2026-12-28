extends SceneTree
## Donors pass on genes as often at every length of step, so the playback speed does not change evolution.
##
## Expected values:
## - The chance that a touching donor transfers in a step is Genome.CONJ_RATE x the step, so the transfers in a time are the same for every step
##   [derived]. Two dishes alike (6,000 bups in a dish of 2,000 µm, every fifth a donor, no nutrient and no reserve, so none grows or divides) run
##   for SECONDS, one in steps of 20 s and one in steps of 0.5 s. The donors' speed gene is one no other bup has, and it is the first gene of
##   every transfer, so a bup that was no donor and has it took part in one.
## - The two counts are within a quarter of each other: about 700 transfers each, 4% of chance [measured: lavapipe], where a chance of
##   1 - exp(-rate x step) gives 2.4 times as many in the short steps, at a rate of 0.1 a second [measured].
## Needs a GPU (windowed).

const SECONDS := 800.0
const STEPS := [20.0, 0.5]
const DONOR_SPEED := 21.0


func _init() -> void:
	if not SimHarness.begin(self, "conjugation_rate_test", "the pooled core (SimCore)"):
		return
	var got: Array = []
	for delta: float in STEPS:
		var s := Scenario.small(6000, 2000.0).seed(9).with_flags({"stationary_phase": true, "conjugation": true})
		s.nutrient_density = 0.0
		s.medium_thickness = 1.0
		s.founder_energy = 0.0
		s.edit_founders = _place
		var h := SimHarness.make([s], {"delta": delta})
		h.step(roundi(SECONDS / delta))
		var recs: PackedByteArray = h.dump(0)["records"]
		var taken := 0
		for o in range(0, recs.size(), GpuLayout.RECORD_BYTES):
			if recs.decode_float(o + GpuLayout.R_DONOR * 4) < 0.5 and recs.decode_float(o + GpuLayout.R_SPEED * 4) == DONOR_SPEED:
				taken += 1
		got.append(taken)
		print("steps of %.1f s: %d of %d bups took genes in %.0f s" % [delta, taken, recs.size() / GpuLayout.RECORD_BYTES, SECONDS])
	TestUtil.show(got[0] > 200, "donors transfer (%d in steps of 20 s)" % got[0])
	TestUtil.show(got[1] < 1.25 * got[0] and got[0] < 1.25 * got[1], "as often in short steps as in long ones (%d and %d)" % [got[1], got[0]])
	TestUtil.finish(self, "OK conjugation_rate_test")


func _place(recs: PackedByteArray, rng: RandomNumberGenerator) -> void:
	for o in range(0, recs.size(), GpuLayout.RECORD_BYTES):
		var at := Vector2.from_angle(rng.randf() * TAU) * 1990.0 * sqrt(rng.randf())
		recs.encode_float(o + GpuLayout.R_X * 4, at.x)
		recs.encode_float(o + GpuLayout.R_Y * 4, at.y)
		if recs.decode_float(o + GpuLayout.R_DONOR * 4) > 0.5:
			recs.encode_float(o + GpuLayout.R_SPEED * 4, DONOR_SPEED)
