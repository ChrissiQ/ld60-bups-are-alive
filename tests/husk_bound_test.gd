extends SceneTree
## Run: godot --headless --path . -s tests/husk_bound_test.gd
## The bound on the cloud slots an iteration's husks make (SimCore.husk_pieces_due), which SimCore.room_needed sizes the clouds by:
##  - a husk lets a piece go when its age reaches (pieces let go + 1/2) x HUSK_SECONDS / 4 and ages by the step, so in a span it lets at most
##    one more than the quarters in it go (`husk_pieces_in`): 1 in any span under 2,700 s, and never more than the 12 pieces it holds;
##  - `pool_husk_due` counts each husk's next piece by the seconds until it falls due, in buckets of MAX_STEP x 2^b: a model of that kernel and
##    of `pool_husk_age` here, run on random husks over random iterations (1 to 32 steps of 0.5 to 20 s), never lets go more pieces than
##    the bound gives, with husks put in by the host counted by `GpuKernelsHusks.due_buckets` (the host's twin of the kernel, which is
##    checked to give what this model's count does) and husks made during the iteration (age 0);
##  - the bound is far under one slot a husk, the old bound, where the husks' pieces are not due soon: 335,000 husks of which 1,000 fall
##    due within a step ask for 1,000 slots, and 50,000 behind (all their pieces due in the next step) for the 12 each they have left;
##  - past the iteration length where a husk made in it could let a piece go (HUSK_SECONDS / 8) and past the buckets, every husk the
##    iteration can hold is taken to let go the most a husk can;
##  - the guards: the kernels' text holds the expressions the model copies, so a change to the thresholds or the aging fails here and the
##    bound has to be derived again.


func _init() -> void:
	_quarters()
	_ask()
	_model()
	_kernel_text()
	TestUtil.finish(self, "husk_bound_test OK")


func _quarters() -> void:
	var q := Biology.HUSK_SECONDS / 4.0
	TestUtil.check(SimCore.husk_pieces_in(0.0) == 1 and SimCore.husk_pieces_in(q - 1.0) == 1, "a span under a quarter of a husk's life holds at most one piece")
	TestUtil.check(SimCore.husk_pieces_in(q) == 2 and SimCore.husk_pieces_in(2.5 * q) == 3, "a span of a quarter holds two thresholds, of two and a half three")
	TestUtil.check(SimCore.husk_pieces_in(1.0e9) == GpuKernelsHusks.HUSK_PIECES, "never more than the pieces a husk holds")
	TestUtil.check(Biology.HUSK_SECONDS / 8.0 == 0.5 * q, "the first threshold is half a quarter old")
	TestUtil.check(Governor.MAX_STEP * pow(2.0, GpuLayout.HUSK_DUE_BUCKETS - 1) >= (SimCore.CLOUD_COMPACT_EVERY + 1) * Governor.MAX_STEP, "the buckets reach the window a compaction cycle makes")


func _ask() -> void:
	var due := PackedInt64Array([1000, 0, 5000, 0, 0, 0])
	var delta := Governor.MAX_STEP
	var husks := 335000
	TestUtil.check(SimCore.husk_pieces_due(due, 1, delta, husks) == 1000, "a step asks for the pieces due within it (1,000), not a slot a husk (%d)" % SimCore.husk_pieces_due(due, 1, delta, husks))
	TestUtil.check(SimCore.husk_pieces_due(due, 2, delta, husks) == 1000, "two steps, 40 s: the second bucket is empty (1,000)")
	TestUtil.check(SimCore.husk_pieces_due(due, 3, delta, husks) == 6000, "three steps, 60 s: the 80 s bucket counts (6,000)")
	TestUtil.check(SimCore.husk_pieces_due(due, 3, 10.0, husks) == 1000, "three steps of 10 s, 30 s: within the 40 s bucket (1,000)")
	var behind := PackedInt64Array([50000 * GpuKernelsHusks.HUSK_PIECES, 0, 0, 0, 0, 0])
	TestUtil.check(SimCore.husk_pieces_due(behind, 1, delta, husks) == 600000, "50,000 husks behind with all 12 pieces left count 12 each (600,000)")
	TestUtil.check(SimCore.husk_pieces_due(due, 68, delta, husks) == husks, "an iteration of 1,360 s (a husk made in it could let a piece go) takes every husk, not the count")
	TestUtil.check(SimCore.husk_pieces_due(due, 33, delta, husks) == husks, "past the buckets (660 s) every husk is taken to let one go")
	TestUtil.check(SimCore.husk_pieces_due(due, 200, 20.0, husks) == husks * 2, "4,000 s: a husk may let two go")
	# the host's twin of the kernel's count, on husks as HUSK holds them: x, y, energy, age, pieces let go, row word, alive, 0
	var held := PackedFloat32Array()
	for h: Array in [[1320.0, 0, 1.0], [1250.0, 0, 1.0], [1250.0, 0, 0.0], [8000.0, 3, 1.0], [30000.0, 12, 1.0], [1400.0, 0, 1.0], [0.0, 0, 1.0]]:
		held.append_array(PackedFloat32Array([0.0, 0.0, 10.0, h[0], float(h[1]), 1.0, h[2], 0.0]))
	var counted := GpuKernelsHusks.due_buckets(held)
	TestUtil.check(counted == PackedInt64Array([12, 1, 0, 1, 0, 0]), "the twin counts a husk 30 s from falling due in the 40 s bucket, one 100 s away in the 160 s, one behind with its 12 pieces in the first, and not a dead husk, one with all its pieces let go, or one far off (%s)" % counted)


## The model of `pool_husk_age` and `pool_husk_due` on random husks.
func _model() -> void:
	var rng := RandomNumberGenerator.new()
	rng.seed = 41
	var q := Biology.HUSK_SECONDS / 4.0
	var worst := 0.0
	var trials := 0
	for trial in 300:
		var husks: Array = []  # [age, pieces let go]
		for k in rng.randi_range(200, 2000):
			var n := rng.randi_range(0, GpuKernelsHusks.HUSK_PIECES)
			if rng.randf() < 0.5:
				n = 0
			var low := 0.0 if n == 0 else (n - 0.5) * q
			var high := 0.5 * q if n == 0 else (n + 0.5) * q
			if n == GpuKernelsHusks.HUSK_PIECES:
				high = low + q
			husks.append([rng.randf_range(low, high - 0.001), n])
		var due := _buckets(husks)
		var held := PackedFloat32Array()
		for h: Array in husks:
			held.append_array(PackedFloat32Array([0.0, 0.0, 10.0, h[0], float(h[1]), 1.0, 1.0, 0.0]))
		var twin := GpuKernelsHusks.due_buckets(held)
		var gap := 0
		for b in GpuLayout.HUSK_DUE_BUCKETS:
			gap += absi(twin[b] - due[b])
		TestUtil.check(gap <= husks.size() / 100 + 1, "trial %d: the twin's count is the model's but for float rounding at a bucket's edge (%d husks apart)" % [trial, gap])
		var asked := husks.size()
		for iteration in 4:
			var steps := rng.randi_range(1, 32)
			var delta := rng.randf_range(0.5, Governor.MAX_STEP)
			var born_at := rng.randi_range(0, steps - 1)
			var born := rng.randi_range(0, 400)
			var all: Array = husks.duplicate(true)
			var mine := 0
			for j in steps:
				if j == born_at:
					for k in born:
						all.append([0.0, 0])
				mine += _age(all, delta)
			var bound := SimCore.husk_pieces_due(due, steps, delta, asked + born)
			trials += 1
			TestUtil.check(mine <= bound, "trial %d iteration %d: %d pieces let go in %d steps of %.2f s, the bound is %d" % [trial, iteration, mine, steps, delta, bound])
			if bound > 0:
				worst = maxf(worst, float(mine) / float(bound))
			# the next iteration starts from what this one ended with
			husks = all
			due = _buckets(husks)
			asked = husks.size()
	TestUtil.check(trials == 1200 and worst > 0.05, "the model ran %d iterations; the most any used of its bound was %.2f" % [trials, worst])


## `pool_husk_age` for one step on every husk: the pieces let go.
func _age(husks: Array, delta: float) -> int:
	var q := Biology.HUSK_SECONDS / 4.0
	var out := 0
	for h: Array in husks:
		h[0] += delta
		var n: int = h[1]
		var was := n
		while n < GpuKernelsHusks.HUSK_PIECES and h[0] >= (n + 0.5) * q:
			n += 1
		h[1] = n
		out += n - was
	return out


## `pool_husk_due` on every husk.
func _buckets(husks: Array) -> PackedInt64Array:
	var out := PackedInt64Array()
	out.resize(GpuLayout.HUSK_DUE_BUCKETS)
	var q := Biology.HUSK_SECONDS / 4.0
	for h: Array in husks:
		var n: int = h[1]
		if n >= GpuKernelsHusks.HUSK_PIECES:
			continue
		var t: float = (n + 0.5) * q - h[0]
		if t <= 0.0:
			out[0] += GpuKernelsHusks.HUSK_PIECES - n
			continue
		var edge := Governor.MAX_STEP
		for b in GpuLayout.HUSK_DUE_BUCKETS:
			if t <= edge + 1.0:
				out[b] += 1
				break
			edge *= 2.0
	return out


func _kernel_text() -> void:
	var all: Dictionary = GpuKernels.all()
	var age := _flat(all, "pool_husk_age")
	var due := _flat(all, "pool_husk_due")
	TestUtil.check(age.contains("float age = HUSK[o + 3u] + P[P_DELTA];") and age.contains("while (n < int(HUSK_PIECES) && age >= (float(n) + 0.5) * quarter) n++;"), "a husk ages by the step and lets a piece go at (pieces + 1/2) quarters")
	TestUtil.check(age.contains("float quarter = HUSK_SECONDS / 4.0;"), "the quarter is a quarter of HUSK_SECONDS")
	TestUtil.check(due.contains("float t = (float(n) + 0.5) * (HUSK_SECONDS / 4.0) - HUSK[o + 3u];"), "the count takes the seconds to the next threshold from the same expression")
	TestUtil.check(due.contains("if (t <= edge + 1.0) { atomicAdd(WORLD[WD_HUSK_DUE + b], 1u); return; }") and due.contains("edge *= 2.0;"), "the count's buckets double from MAX_STEP with a second of slack")
	TestUtil.check(due.contains("float edge = MAX_STEP;") and GpuKernels.layout_names()["MAX_STEP"] == "const float MAX_STEP = %s;" % str(Governor.MAX_STEP), "the first bucket's edge is MAX_STEP")
	TestUtil.check(due.contains("uint(int(HUSK_PIECES) - n)"), "a husk behind puts every piece it has left in the first bucket")
	var spawn := _flat(all, "pool_husk_spawn")
	TestUtil.check(spawn.contains("HUSK[o + 3u] = 0.0; HUSK[o + 4u] = 0.0;"), "a death's husk starts with age 0 and no piece let go")
	var writers := 0
	for name: String in all:
		for line in (all[name]["source"] as String).split("\n"):
			if line.contains("HUSK[o + 3u] =") and not line.contains("HUSK[o + 3u] = age;") and not line.contains("HUSK[o + 3u] = 0.0;"):
				writers += 1
			if line.contains("HUSK[o + 3] =") and not line.contains("HUSK[o + 3] = 0.0;"):
				writers += 1
	TestUtil.check(writers == 0, "no kernel writes a husk's age but the aging and a start at 0 (%d other writers)" % writers)


func _flat(all: Dictionary, name: String) -> String:
	return (all[name]["source"] as String).replace("\n", " ").replace("\t", " ")
