extends SceneTree
## The pooled world reproduces the known biology.
##
## Expected values:
## - Doubling time (derived from Biology.DOUBLING_SECONDS = 2400 s, which holds for a bup that is fed to saturation): one unit of nutrient
##   is NUTRIENT_ENERGY 16, so 64 units/mm2 is 64 x 16 / 1e6 = 0.001 energy/um2, below Bup.HALF_SATURATION 0.002: uptake is c/(c+K) = 0.34
##   of its maximum, and the bups are nutrient-limited by concentration, not by the dish's total (that is 64 x 28.3 mm2 x 16 = 29,000 energy,
##   900 bups' worth). Growth at that density is about 0.4 of the full rate, a doubling of about 7000 s.
##   The test needs saturation, c >> K: 1000 units/mm2 (the density cap) is 0.016 energy/um2, c/(c+K) = 0.89, so intake covers the full
##   rate, and 20 founders eat under 1% of the dish in 3 h, so c stays put. Then log2(count at 3 h / count at 1 h) = 7200 / doubling and
##   the doubling time from that slope is within 5% of 2400 s (2280-2520 s) [the 5% is a placeholder for the sample noise: 20 founders over
##   2 h are about 20 x 2^1.5 to 20 x 2^4.5 bups].
## - Starvation (derived, docs/simulation.md "Starvation"): a bup starves only once its reserve is at Bup.FLOOR_PER_MASS 5/12 x its mass, and then pays
##   STARVE_MAINTENANCE 0.08/day of its body's energy (mass 8 x COST_PER_MASS 4 = 32), 0.08 x 32 / 86400 = 3.0e-5 energy/s, from the reserve
##   first: the 3.3 at the floor of a mass of 8 last 31 h, while a reserve of 50 is spent growing and dividing. With stationary phase on, no nutrient and
##   founders at reserve 0, each alone in its own dish (in one dish the dead's clouds, DEATH_RELEASE, would feed the living): no growth, and the mass pays at once, 8% of itself a day, so over 12 h it falls to 8 x exp(-0.04) = 7.69 (below
##   the birth mass 8) for a founder at mass 8; founders start at a random phase, mass 8 x (1 + u), so each survivor ends at its own start mass x exp(-0.04) = 0.9608 of it (read from `founder_records`). The death rate is 0.22/day x exp(0.95 x 1.04 x metabolism 1) = 0.59/day, so 1 - exp(-0.296) = 26% of the 40 die in
##   12 h (30 of 40 left, +-4 for chance).
## - Checks that cannot be made with the harness yet are stubs naming what each needs:
##   keen-bup drift 2.4-3.6 µm/s in a 0.5%/um gradient with a dull bup below 0.8 x keen (measured about 3.0): needs
##   `SimHarness.set_field` and the questions; mutation rate near TRAIT_MUTATIONS + HARMFUL_MUTATIONS per daughter:
##   needs the births events in the dump; cloud variance 2Dt with D = 600 / 25 = 24 µm2/s, within 3%: needs the
##   clouds' dump layout; DEATH_RELEASE 0.25 of a body returned as a cloud: the same; acetate excretion and
##   uptake: a harness reading of the acetate field; absolute conjugation rate against CONJ_RATE: a count of
##   contacts (`tests/sim/conjugation_rate_test.gd` checks step-length invariance, not the absolute rate).
## Needs a GPU (windowed).

const DOUBLING := 2400.0  ## Biology.DOUBLING_SECONDS
const TOLERANCE := 0.05  ## placeholder
const HOUR_STEPS := 180  ## 3600 s at 20 s


func _init() -> void:
	if not SimHarness.begin(self, "biology_test", "the pooled core (SimCore)"):
		return
	var rich := Scenario.small(20, 3000.0).seed(51)
	rich.nutrient_density = 1000.0
	var h := SimHarness.make([rich])
	h.step(HOUR_STEPS)
	var n1 := h.count(0)
	h.step(2 * HOUR_STEPS)
	var n3 := h.count(0)
	var doubling := 7200.0 / log(float(n3) / float(n1)) * log(2.0)
	TestUtil.show(absf(doubling - DOUBLING) <= TOLERANCE * DOUBLING, "doubling time %.0f s from %d at 1 h to %d at 3 h (expected %.0f +-5%%)" % [doubling, n1, n3, DOUBLING])
	var lone: Array = []  ## 40 dishes of one bup each: a death's cloud (DEATH_RELEASE) feeds only that dish, so no survivor is fed by the dead
	for i in 40:
		var starve := Scenario.small(1, 600.0).seed(100 + i).with_flags({"stationary_phase": true})
		starve.nutrient_density = 0.0
		starve.founder_energy = 0.0
		lone.append(starve)
	var s := SimHarness.make(lone).step(12 * HOUR_STEPS)
	var n := 0
	var mass := 0.0  ## the survivors' final mass as a share of their own start mass
	for row in 40:
		var recs: PackedByteArray = s.dump(row)["records"]
		var start: PackedByteArray = lone[row].founder_records(1)
		n += recs.size() / GpuLayout.RECORD_BYTES
		for i in recs.size() / GpuLayout.RECORD_BYTES:
			mass += recs.decode_float(i * GpuLayout.RECORD_BYTES + GpuLayout.R_MASS * 4) / start.decode_float(GpuLayout.R_MASS * 4)
	TestUtil.show(n >= 20 and n <= 38 and absf(mass / maxf(n, 1) - exp(-0.04)) < 0.005, "starved bups die and shrink after 12 h: %d of 40 left (expected 30 +-8, binomial), mean mass share %.4f of the start (expected %.4f +-0.005)" % [n, mass / maxf(n, 1), exp(-0.04)])
	for stub in [
		["keen-bup drift in a gradient", "set_field and the questions"],
		["mutation rate per daughter", "the births events in the dump"],
		["cloud variance 2Dt", "the clouds in the dump"],
		["DEATH_RELEASE as a cloud", "the clouds in the dump"],
		["acetate excretion and uptake", "a harness reading of the acetate field"],
		["absolute conjugation rate against CONJ_RATE", "a count of contacts"],
	]:
		print("SKIP biology_test: %s, needs %s" % stub)
	TestUtil.finish(self, "OK biology_test (six rows skipped, each names what it needs)")
