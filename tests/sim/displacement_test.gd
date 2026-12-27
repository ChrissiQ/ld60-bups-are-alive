extends SceneTree
## A dish at its bup limit makes room for its growth near where the bups grow, so a slower line keeps its ground until a faster one reaches it.
##
## Expected values [tried on the software GPU, with the local trim and without it; with it on an Apple and an NVIDIA GPU too]: three dishes (seeds 81 to 83) of 6,000 bups at a limit of 6,000
## (radius 30,000 µm, the most nutrient, no feed, no bloom), their founders moved before the first step to random places, even over the disc
## out to 0.97 of the radius (the scenario's own start bunches them in the middle, where the test would show nothing). Those with x > 0 are a
## faster line (metabolism x 1.25, hue 0.6), the others the slower one (hue 0.1); a bup belongs to the faster line when its hue is within 0.25
## of 0.6 (a hue drifts by mutation, far less than that in 4 hours). After 4 hours (720 steps of 20 s), in the strip x < -0.4 radius of each dish:
## - the slower line has at least 73% of the bups it had in that strip at the start [with the local trim 87% to 114% over the three GPUs and, on the software GPU, ten
##   other sets of seeds (SimHarness.SEED_SHIFT_ARG), without it 49% to 60%; the bound is four standard deviations or more from both: the
##   dish's trim took the room for the growth from the whole dish, so a line that grew less than the average died out everywhere];
## - the faster line has at most 1% of the strip, so that the strip measures displacement at a distance and nothing else;
## - the dish holds at least 98% of its limit.
## Then, over SIZE_STEPS single steps, the deaths are within 10% of what the trim expects to take (each step's count and growth over the limit: DS_COUNT +
## DS_GROWTH - the limit) [derived: the bups' chances add up to it, whatever its share between them; deaths by chance are a few in a thousand of these], and after
## each step the bups counted into the neighbourhoods are the dish's before it [derived].
## Then the limit is cut to a third, and after one step the two lines have lost the same share of their bups within 0.05: what is over the limit is
## taken evenly [derived; chance alone gives a difference of about 0.01, and a trim taken wholly by neighbourhood takes more from the faster line].
## A dish of its own with the stationary phase and no nutrient, where only the bups with x > 0 have a reserve, takes one step over its limit: the
## neighbourhoods left of x = -0.1 radius hold bups and count no growth (they shrink), those right of 0.1 radius count some [derived].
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
const KEEP := 0.73
const MOST_FASTER := 0.01
const NEAR_LIMIT := 0.98
const CUT_TO := 2000  ## the limit after the cut
const EVEN_WITHIN := 0.05
const SIZE_STEPS := 100
const SIZE_WITHIN := 0.1
const CLEAR_OF_MIDDLE := 0.1  ## the share of the radius either side of the middle that the starving dish's check leaves out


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
	_trim_size(h)
	_cut_limits(h)
	h.core.release()
	_starving_bups_count_no_growth()
	TestUtil.finish(self, "OK displacement_test")


## Steps every dish singly and compares its deaths with the size of the trim, and the bups its neighbourhoods counted with its own.
static func _trim_size(h: SimHarness) -> void:
	var expected := {}
	var died := {}
	var miscounted := {}
	for k in SIZE_STEPS:
		var before := {}
		for row: int in h.scenarios:
			before[row] = h.core.dstate_row(row)
		h.step(1)
		for row: int in h.scenarios:
			var count: int = (before[row] as PackedByteArray).decode_u32(GpuLayout.DS_COUNT * 4)
			var room := maxi(count + (before[row] as PackedByteArray).decode_u32(GpuLayout.DS_GROWTH * 4) - BUPS, 0)
			expected[row] = expected.get(row, 0) + room
			died[row] = died.get(row, 0) + count - h.core.dstate_row(row).decode_u32(GpuLayout.DS_SURVIVORS * 4)
			var counted := 0
			for block: Vector3 in _neighbourhoods(h.core, row):
				counted += int(block.y)
			if counted != (count if room > 0 else 0):
				miscounted[row] = "%d of %d at step %d" % [counted, count, k + 1]
	for row: int in h.scenarios:
		var share := float(died[row]) / maxf(expected[row], 1.0)
		TestUtil.show(expected[row] > 0 and absf(share - 1.0) <= SIZE_WITHIN, "dish %d: %d deaths in %d steps, %.3f of the %d the trim expects (within %.2f)" % [row, died[row], SIZE_STEPS, share, expected[row], SIZE_WITHIN])
		TestUtil.show(not miscounted.has(row), "dish %d: the neighbourhoods count every bup once in each step%s" % [row, ": %s" % miscounted[row] if miscounted.has(row) else ""])


## Dish `row`'s neighbourhoods after a step: the middle's x as a share of the radius, the bups counted, their growth.
static func _neighbourhoods(core: SimCore, row: int) -> Array[Vector3]:
	var dish := core.rd.buffer_get_data(core.arena.buf("DISHP"), row * GpuLayout.DP_WORDS * 4, GpuLayout.DP_WORDS * 4)
	var across := dish.decode_u32(GpuLayout.DP_NEARBY * 4)
	var words := core.rd.buffer_get_data(core.arena.buf("NEARBY"), dish.decode_u32(GpuLayout.DP_FIELD_BASE * 4) * 8, across * across * 8)
	var out: Array[Vector3] = []
	for k in across * across:
		out.append(Vector3((k % across + 0.5) / across * 2.0 - 1.0, words.decode_u32(k * 8), words.decode_u32(k * 8 + 4)))
	return out


## One step over the limit of a dish whose left half starves and whose right half lives on its reserve.
static func _starving_bups_count_no_growth() -> void:
	var s := Scenario.small(BUPS, RADIUS).with_flags({"stationary_phase": true}).seed(SEEDS[0])
	s.bup_limit = BUPS
	s.nutrient_density = 0.0
	var h := SimHarness.make([s])
	_spread_founders(h.core, 0, SEEDS[0], true)
	var spec: DishSpec = h.core.spec_of(0).copy()
	spec.bup_limit = BUPS * 9 / 10
	h.core.set_params(0, spec)
	h.step(1)
	var starving := Vector2.ZERO  # (bups, growth)
	var fed := Vector2.ZERO
	for block in _neighbourhoods(h.core, 0):
		if block.x < -CLEAR_OF_MIDDLE:
			starving += Vector2(block.y, block.z)
		elif block.x > CLEAR_OF_MIDDLE:
			fed += Vector2(block.y, block.z)
	TestUtil.show(starving.x > 0 and starving.y == 0.0, "the %d bups of the starving neighbourhoods count %d growth, expected 0" % [starving.x, starving.y])
	TestUtil.show(fed.x > 0 and fed.y > 0.0, "the %d bups of the fed neighbourhoods count %d growth, more than 0" % [fed.x, fed.y])
	h.core.release()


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
## line's metabolism and hue and the others the slower line's hue (`starve`: and no reserve).
static func _spread_founders(core: SimCore, row: int, seed_value: int, starve := false) -> void:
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
			if starve:
				recs.encode_float(o + GpuLayout.R_ENERGY * 4, 0.0)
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
