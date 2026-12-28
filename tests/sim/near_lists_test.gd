extends SceneTree
## The cloud lookup lists hold only the squares near bups, and a bup that reads a square that is not listed gets the same clouds from the
## cloud slots: the dishes after a run are byte for byte the same whatever is listed, and the probes the same to rounding.
##
## Expected:
## - four runs of the same three dishes (radius 8 mm with two sources; radius 2 mm with conjugation, acetate and the acetate key; radius 20 mm
##   with three sources; 20 s steps, 600 steps) differ only in what is listed: every square of every dish
##   (`list_margin_override` 1e8), only the square of each bup (0), and the squares a bup can swim to in a step (the default, -1), and with no marks at all (-2: every square listed and the reads that have no code for an unlisted one). A read of
##   an unlisted square scans the cloud slots in index order with the same test and the same values as an entry has, so it sums what the
##   list would have, in the same order [derived]: the dumps of every row (records, field, clouds, husks, births, deaths, stats) are equal
##   in the four runs. A bup whose read took a different value would change its steering or its intake and with it every later step.
## - the probes (the field and the steering at points of each dish) after step 592, a multiple of the cloud slots' compaction
##   cadence, and after step 600: at 48 points over the dish, most of them far from every bup, and at 48 round its clouds, where bups have just
##   eaten. A probe on an unlisted square adds the same clouds in another order (`pool_probe_slots`) and puts back what the step took of each, so
##   it is equal to rounding: each cloud adds a rounding of 6e-8 of the sum, so under 160 clouds at a point stay within 1e-5 [derived;
##   up to 2e-7 on the software GPU]. A probe that puts back what was taken of another cloud is off by 1e-4 to 1e-2 there [measured]. Where
##   every square is listed in both runs the probes are equal bit for bit.
## - the slots closed up without a step (`SimCore._close_gaps`, after a dish left) leave nothing to put back: clearing what the last step took
##   changes no probe [derived].
## - with every square listed no bup finds its square unlisted: WD_FALLBACKS stays 0 [derived]. With only the bups' own squares, a bup that
##   swam into the next square finds it unlisted: the count is above 0 (a swimming bup crosses a square of about 80 to 450 um in a few steps;
##   the three dishes hold hundreds of bups) [derived]; the figure is printed.
## - with the default margin the count is reported and need not be 0: the margin is the drift of a step plus four spreads of it at the
##   fastest speed a gene can reach, so a bup finds its square listed at any speed the genes allow [derived]; it is 0 when no bup was made
##   or moved further than that in a step.
## Windowed only.

const PROBE_STEPS := [592, 600]  ## the steps probed after, the last the run's length: a multiple of SimCore.CLOUD_COMPACT_EVERY, and one that is not
const POINTS := 48
const PROBE_ROUNDING := 1e-5  ## the share of the concentration, and of the steepest slope it can have, that the order of the sum may change
const CHANCE_ROUNDING := 1e-4  ## and the most the chance of steering up the gradient may change by
const LEAST_SIGMA := 10.0  ## µm, of a new cloud (variance 100): a cloud's slope is about its concentration over its sigma


func _scenarios() -> Array:
	var a := Scenario.small(200, 8000.0)
	a.nutrient_density = 32.0
	a.bloom_density = 1.0
	a.with_flags({"stationary_phase": true, "death_husks": true, "plankton_husks": true})
	a.sources = [[Vector2(1000, 500), 4.0], [Vector2(-3000, 2000), 2.0]]
	var b := Scenario.small(100, 2000.0)
	b.nutrient_density = 32.0
	b.bloom_density = 0.5
	b.seed_value = 2
	b.with_flags({"nutrient_resolution": 200, "conjugation": true, "acetate": true, "key": true})
	var c := Scenario.small(300, 20000.0)
	c.nutrient_density = 32.0
	c.bloom_density = 1.0
	c.seed_value = 3
	c.with_flags({"plankton_husks": true, "stationary_phase": true})
	c.sources = [[Vector2(5000, 5000), 3.0], [Vector2(-9000, 2000), 6.0], [Vector2(0, -12000), 1.0]]
	return [a, b, c]


## The points of a dish to probe (x, y, speed, sense range): POINTS over the dish and POINTS round its clouds, if it has any.
func _points(h: SimHarness, row: int) -> PackedFloat32Array:
	var pts := PackedFloat32Array()
	var r: float = (h.scenarios[row] as Scenario).radius
	for i in POINTS:
		var t := float(i) * 0.6180339887 * TAU
		var rr := r * 0.9 * sqrt(float(i) / POINTS)
		pts.append_array(PackedFloat32Array([cos(t) * rr, sin(t) * rr, 30.0, 40.0]))
	var clouds: PackedFloat32Array = h.core._slots_of(row)[0]  # (x, y, mass, variance, ... of each)
	var n := clouds.size() / 8
	for i in (POINTS if n > 0 else 0):
		var o := (i * maxi(1, n / POINTS) % n) * 8
		var away := Vector2.from_angle(i * 2.4) * 0.7 * sqrt(clouds[o + 3])
		pts.append_array(PackedFloat32Array([clouds[o] + away.x, clouds[o + 1] + away.y, 30.0, 40.0]))
	return pts


## The answers at `pts`, asked in as many questions as they need.
func _probe(core: SimCore, row: int, pts: PackedFloat32Array) -> PackedFloat32Array:
	var out := PackedFloat32Array()
	for at in range(0, pts.size(), POINTS * 4):
		out.append_array(core.probe(row, pts.slice(at, at + POINTS * 4)))
	return out


## The md5 of every section of every row after the last step with `margin` as the override, the probes on the way and the fallbacks counted.
func _run(margin: float) -> Dictionary:
	var h := SimHarness.make(_scenarios(), {"delta": 20.0})
	h.core.list_margin_override = margin
	var probes := {}
	var done := 0
	for upto: int in PROBE_STEPS:
		h.step(upto - done, 20.0)
		done = upto
		for row in h.scenarios:
			probes["step %d, dish %d" % [upto, row]] = _probe(h.core, row, _points(h, row))
	var sums := {}
	for row in h.scenarios:
		var d: Dictionary = h.dump(row)
		for k in d:
			var v = d[k]
			var bytes: PackedByteArray = v if v is PackedByteArray else var_to_bytes(v)
			sums["%d %s" % [row, k]] = bytes.hex_encode().md5_text()
	h.core._read_back()
	var out := {"sums": sums, "probes": probes, "misses": h.core._wd(GpuLayout.WD_FALLBACKS)}
	h.core.release()
	return out


## How far the probes of two runs are apart, in units of what rounding may change (over 1.0: another answer), at worst; the worst is printed.
func _probe_gap(a: Dictionary, b: Dictionary) -> float:
	var worst := 0.0
	var off := 0
	var points := 0
	var where := "none differ"
	for key: String in a:
		var p: PackedFloat32Array = a[key]
		var q: PackedFloat32Array = b[key]
		if p.size() != q.size():
			return INF
		for o in range(0, p.size(), GpuLayout.PROBE_FLOATS):
			points += 1
			if p.slice(o, o + GpuLayout.PROBE_FLOATS) == q.slice(o, o + GpuLayout.PROBE_FLOATS):
				continue
			off += 1
			var c := maxf(p[o + 3], 1e-30)
			var slope := Vector2(p[o], p[o + 1]) * p[o + 4]
			var change := absf(p[o + 3] - q[o + 3]) / c
			var slope_change := (slope - Vector2(q[o], q[o + 1]) * q[o + 4]).length() / maxf(slope.length(), c / LEAST_SIGMA)
			var gap := maxf(maxf(change, slope_change) / PROBE_ROUNDING, absf(p[o + 2] - q[o + 2]) / CHANCE_ROUNDING)
			if is_nan(gap):
				return INF
			if gap > worst:
				worst = gap
				where = "worst at %s: concentration by %s, slope by %s of theirs" % [key, String.num_scientific(change), String.num_scientific(slope_change)]
	print("  probes: %d of %d points differ, %s" % [off, points, where])
	return worst


## The probes of a dish whose clouds have moved to the slots of a dish that left, against the same with what the last step took cleared.
func _gaps_closed() -> void:
	var dishes := _scenarios()
	var h := SimHarness.make([dishes[0], dishes[2]], {"delta": 20.0})
	h.core.list_margin_override = 0.0
	h.step(SimCore.CLOUD_COMPACT_EVERY * 20, 20.0)
	var rows: Array = h.scenarios.keys()
	h.core.remove_dish(rows[0])
	var closed: bool = h.core._close_gaps()
	var pts := _points(h, rows[1])
	var after := _probe(h.core, rows[1], pts)
	h.core._run_list(func(cl: int) -> void: h.core._disp(cl, "pool_puff_clear", h.core._groups(h.core.arena.cloud_cap)))
	TestUtil.show(closed and after == _probe(h.core, rows[1], pts), "slots closed up without a step: the probes put nothing back")
	h.core.release()


func _same(a: Dictionary, b: Dictionary) -> int:
	var off := 0
	for k in a:
		if a[k] != b.get(k, ""):
			off += 1
			print("  differs: ", k)
	return off


func _init() -> void:
	if not SimHarness.begin(self, "near_lists_test", "the pooled core (SimCore)"):
		return
	SimConstants.apply()
	var every := _run(1e8)
	var own := _run(0.0)
	var rule := _run(-1.0)
	var all := _run(-2.0)
	var n: int = (every["sums"] as Dictionary).size()
	TestUtil.show(every["misses"] == 0, "with every square listed no bup reads an unlisted one (%d)" % every["misses"])
	TestUtil.show(own["misses"] > 0, "with only the bups' own squares listed, bups read unlisted ones (%d, so the scan of the cloud slots ran)" % own["misses"])
	print("default margin: %d bups read an unlisted square" % rule["misses"])
	var cases := [
		[own, "own squares only", 1.0],
		[rule, "the default margin", 1.0],
		[all, "no marks (every square listed, the reads without the unlisted-square code)", 0.0],
	]
	for case: Array in cases:
		var off := _same(every["sums"], case[0]["sums"])
		TestUtil.show(off == 0, "%s: all %d sections equal to every-square-listed (%d differ)" % [case[1], n, off])
		var gap := _probe_gap(every["probes"], case[0]["probes"])
		TestUtil.show(gap <= case[2], "%s: the probes are those of every-square-listed %s (%.4f of what rounding may change)" % [case[1], "to rounding" if case[2] > 0.0 else "bit for bit", gap])
	TestUtil.show(all["misses"] == 0, "no marks: no bup reads an unlisted square (%d)" % all["misses"])
	_gaps_closed()
	TestUtil.finish(self, "OK near_lists_test")
