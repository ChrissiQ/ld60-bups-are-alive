extends SceneTree
## A dish at its bup limit makes room for its growth near where the bups grow, so a slower line keeps its ground until a faster one reaches it.
##
## Expected values [tried on the software GPU, with the local trim and without it; with it on an Apple and an NVIDIA GPU too]: three dishes (seeds 81 to 83) of 6,000 bups at a limit of 6,000
## (radius 30,000 µm, the most nutrient, no feed, no bloom), their founders moved before the first step to random places, even over the disc
## out to 0.97 of the radius (the scenario's own start bunches them in the middle, where the test would show nothing). Those with x > 0 are a
## faster line (metabolism x 1.25, hue 0.6), the others the slower one (hue 0.1); a bup belongs to the faster line when its hue is within 0.25
## of 0.6 (a hue drifts by mutation, far less than that in 4 hours). After 4 hours (720 steps of 20 s), in the strip x < -0.4 radius of each dish:
## - the slower line has at least 85% of the bups it had in that strip at the start [with the local trim 90% to 114% over the three GPUs, without it 52% to 59%: the
##   dish's trim took the room for the growth from the whole dish, so a line that grew less than the average died out everywhere];
## - the faster line has at most 1% of the strip, so that the strip measures displacement at a distance and nothing else;
## - the dish holds at least 98% of its limit.
## Then the limit is cut to a third, and after one step the two lines have lost the same share of their bups within 0.05: what is over the limit is
## taken evenly [derived; chance alone gives a difference of about 0.01, and a trim taken wholly by neighbourhood takes more from the faster line].
## Needs a GPU (windowed).

const BUPS := 6000
const RADIUS := 30000.0
const STEPS := 720
const SEEDS := [81, 82, 83]
const SPREAD := 0.97  ## the founders lie out to this share of the radius
const FASTER_METABOLISM := 1.25
const FASTER_HUE := 0.6
const SLOWER_HUE := 0.1
const HUE_WITHIN := 0.25
const STRIP := -0.4  ## the strip x < STRIP x radius
const KEEP := 0.85
const MOST_FASTER := 0.01
const NEAR_LIMIT := 0.98
const CUT_TO := 2000  ## the limit after the cut
const EVEN_WITHIN := 0.05


func _init() -> void:
	if not SimHarness.begin(self, "displacement_test", "the pooled core (SimCore)"):
		return
	var scenarios := []
	for seed_value: int in SEEDS:
		var s := Scenario.small(BUPS, RADIUS).seed(seed_value)
		s.bup_limit = BUPS
		s.nutrient_density = StartConditions.MAX_NUTRIENT_DENSITY
		s.feed_density = 0.0
		s.bloom_density = 0.0
		scenarios.append(s)
	var h := SimHarness.make(scenarios)
	var rows: Array = h.scenarios.keys()
	var before := {}
	for k in rows.size():
		_spread_founders(h.core, rows[k], SEEDS[k])
		before[rows[k]] = _strip(h.dump(rows[k])["records"])
	h.step(STEPS)
	for row: int in h.scenarios:
		var after := _strip(h.dump(row)["records"])
		var slower_at_start: int = before[row]["slower"]
		var kept := float(after["slower"]) / maxf(slower_at_start, 1.0)
		var faster_share := float(after["faster"]) / maxf(after["slower"] + after["faster"], 1.0)
		var count := h.count(row)
		print("dish %d: the slower line has %d of its %d in the strip (%.0f%%), the faster line %.2f%% of the strip, %d bups of %d" % [row, after["slower"], slower_at_start, 100.0 * kept, 100.0 * faster_share, count, BUPS])
		TestUtil.show(slower_at_start > 0 and kept >= KEEP, "dish %d: the slower line keeps %.0f%% of its bups in the strip far from the faster one (at least %.0f%%)" % [row, 100.0 * kept, 100.0 * KEEP])
		TestUtil.show(faster_share <= MOST_FASTER, "dish %d: the faster line is %.2f%% of the strip (at most %.0f%%)" % [row, 100.0 * faster_share, 100.0 * MOST_FASTER])
		TestUtil.show(count >= NEAR_LIMIT * BUPS, "dish %d holds %d bups, at least %.0f%% of its limit" % [row, count, 100.0 * NEAR_LIMIT])
	var bad := h.invariants(false)
	TestUtil.show(bad.is_empty(), "the dishes' invariants hold: %s" % [bad])
	_cut_limits(h)
	h.core.release()
	TestUtil.finish(self, "OK displacement_test")


## Cuts every dish's limit to CUT_TO and checks that one step takes the same share of both lines.
static func _cut_limits(h: SimHarness) -> void:
	var full := {}
	for row: int in h.scenarios:
		full[row] = _lines(h.dump(row)["records"])
		var spec: DishSpec = h.core.spec_of(row).copy()
		spec.bup_limit = CUT_TO
		h.core.set_params(row, spec)
	h.step(1)
	for row: int in h.scenarios:
		var left := _lines(h.dump(row)["records"])
		var slower := 1.0 - float(left["slower"]) / maxf(full[row]["slower"], 1.0)
		var faster := 1.0 - float(left["faster"]) / maxf(full[row]["faster"], 1.0)
		TestUtil.show(slower > 0.5 and absf(slower - faster) <= EVEN_WITHIN, "dish %d: with its limit cut to %d the slower line (%d bups) loses %.3f of its bups in a step and the faster one (%d) %.3f (within %.2f)" % [row, CUT_TO, full[row]["slower"], slower, full[row]["faster"], faster, EVEN_WITHIN])


## Moves dish `row`'s founders to random places, even over the disc out to SPREAD of the radius (seeded), and gives those with x > 0 the faster
## line's metabolism and hue and the others the slower line's hue.
static func _spread_founders(core: SimCore, row: int, seed_value: int) -> void:
	var rng := RandomNumberGenerator.new()
	rng.seed = seed_value * 104729 + 3
	var recs: PackedByteArray = core.records(row)
	for i in recs.size() / GpuLayout.RECORD_BYTES:
		var o := i * GpuLayout.RECORD_BYTES
		var at := Vector2.from_angle(rng.randf() * TAU) * (SPREAD * RADIUS * sqrt(rng.randf()))
		recs.encode_float(o + GpuLayout.R_X * 4, at.x)
		recs.encode_float(o + GpuLayout.R_Y * 4, at.y)
		if at.x > 0.0:
			recs.encode_float(o + GpuLayout.R_METABOLISM * 4, recs.decode_float(o + GpuLayout.R_METABOLISM * 4) * FASTER_METABOLISM)
			recs.encode_float(o + GpuLayout.R_HUE * 4, FASTER_HUE)
		else:
			recs.encode_float(o + GpuLayout.R_HUE * 4, SLOWER_HUE)
	var start := core.dstate_row(row).decode_u32(GpuLayout.DS_START * 4)
	core.rd.buffer_update(core.arena.buf(core._cur("BUPS")), start * GpuLayout.RECORD_BYTES, recs.size(), recs)


## The bups of each line in the strip x < STRIP x radius.
static func _strip(recs: PackedByteArray) -> Dictionary:
	return _lines(recs, STRIP * RADIUS)


## The bups of each line left of `x_end`: all of them without one.
static func _lines(recs: PackedByteArray, x_end := INF) -> Dictionary:
	var slower := 0
	var faster := 0
	for i in recs.size() / GpuLayout.RECORD_BYTES:
		var o := i * GpuLayout.RECORD_BYTES
		if recs.decode_float(o + GpuLayout.R_X * 4) >= x_end:
			continue
		if absf(recs.decode_float(o + GpuLayout.R_HUE * 4) - FASTER_HUE) < HUE_WITHIN:
			faster += 1
		else:
			slower += 1
	return {"slower": slower, "faster": faster}
